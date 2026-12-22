// ~/.config/quickshell/IslandLyrics.qml
// Compact Now-Playing + live time-synced lyrics bar for the horizontal Dynamic Island.
// Zero idle CPU when the island is closed (sync timer only runs while active && playing).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "icons"

Rectangle {
    id: box

    property real ui: 1.0
    property real tx: 1.0
    property color accent: Theme.accent
    property bool active: false
    property bool expanded: false
    property bool onlineEnabled: true
    signal onlineToggled(bool nextVal)

    function px(n) { return Math.round(n * ui) }
    function fs(n) { return Math.round(n * ui * Math.min(tx, 1.15)) }

    // ── Active MPRIS player ──────────────────────────────────────────────────
    readonly property var player: {
        const ps = Mpris.players.values
        return ps.find(p => p && p.isPlaying && (p.trackTitle ?? "") !== "")
            ?? ps.find(p => p && (p.trackTitle ?? "") !== "")
            ?? null
    }
    readonly property string trackTitle: player ? String(player.trackTitle ?? "").trim() : ""
    readonly property string trackArtist: player ? String(player.trackArtist ?? "").trim() : ""
    readonly property string trackArt: player ? String(player.trackArtUrl ?? "") : ""
    readonly property bool isPlaying: player !== null && player.isPlaying === true
    readonly property real trackLen: (player && player.lengthSupported && player.length > 0) ? Number(player.length) : 0
    readonly property bool hasMedia: player !== null && trackTitle !== ""

    readonly property string trackKey: hasMedia
        ? (trackArtist + "|||" + trackTitle + "|||" + Math.round(trackLen / 5))
        : ""

    // ── Lyrics state ─────────────────────────────────────────────────────────
    property bool loading: false
    property bool found: false
    property bool synced: false
    property bool instrumental: false
    property var lines: []
    property string fetchedKey: ""
    property real posSec: 0
    property real anchorPos: 0
    property double anchorMs: 0
    property int syncTick: 0
    property bool userScrolling: false

    readonly property int currentIdx: {
        if (!synced || !lines || lines.length === 0) return -1
        // 220ms look-ahead so the line glides into center right as the vocal hits
        const t = posSec + 0.22
        let idx = -1
        for (let i = 0; i < lines.length; i++) {
            if (lines[i].t <= t) idx = i
            else break
        }
        return idx
    }

    function fmtTime(sec) {
        const s = Math.max(0, Math.floor(sec || 0))
        const m = Math.floor(s / 60)
        const r = s % 60
        return m + ":" + (r < 10 ? "0" + r : String(r))
    }

    function refreshPosition() {
        if (!hasMedia) return
        if (!pPos.running) {
            const dbus = player && player.dbusName ? String(player.dbusName).replace(/^org\.mpris\.MediaPlayer2\./, "") : ""
            pPos.command = dbus !== "" ? ["playerctl", "-p", dbus, "position"] : ["playerctl", "position"]
            pPos.running = true
        }
    }

    function seekTo(sec) {
        if (!hasMedia) return
        const target = Math.max(0, trackLen > 0 ? Math.min(trackLen, sec) : sec)
        anchorPos = target
        anchorMs = Date.now()
        posSec = target
        const dbus = player && player.dbusName ? String(player.dbusName).replace(/^org\.mpris\.MediaPlayer2\./, "") : ""
        const cmd = dbus !== ""
            ? ["playerctl", "-p", dbus, "position", target.toFixed(2)]
            : ["playerctl", "position", target.toFixed(2)]
        Quickshell.execDetached(cmd)
    }

    function requestLyrics(force) {
        if (!hasMedia || !onlineEnabled) {
            fetchProc.running = false
            loading = false
            found = false
            synced = false
            instrumental = false
            lines = []
            fetchedKey = ""
            return
        }
        if (!force && fetchedKey === trackKey) return
        fetchedKey = trackKey
        loading = true
        found = false
        synced = false
        instrumental = false
        lines = []
        fetchProc.running = false
        fetchProc.command = [
            "python3",
            Quickshell.env("HOME") + "/.config/quickshell/scripts/lyrics.py",
            trackArtist,
            trackTitle,
            String(Math.round(trackLen))
        ]
        fetchProc.running = true
    }

    onTrackKeyChanged: {
        posSec = 0
        anchorPos = 0
        anchorMs = Date.now()
        userScrolling = false
        fetchDebounce.restart()
        if (active && hasMedia) refreshPosition()
    }

    onIsPlayingChanged: {
        if (active && hasMedia) refreshPosition()
    }

    onOnlineEnabledChanged: {
        if (!onlineEnabled) {
            fetchProc.running = false
            loading = false
            found = false
            synced = false
            instrumental = false
            lines = []
            fetchedKey = ""
            expanded = false
        } else if (active && hasMedia) {
            requestLyrics(true)
        }
    }

    onActiveChanged: {
        if (active && hasMedia) {
            refreshPosition()
            if (onlineEnabled && fetchedKey !== trackKey) requestLyrics(false)
            Qt.callLater(() => scrollToLine(currentIdx >= 0 ? currentIdx : 0, false))
        } else {
            userScrolling = false
        }
    }

    onCurrentIdxChanged: {
        if (synced && !userScrolling && fullList.count > 0) {
            scrollToLine(currentIdx >= 0 ? currentIdx : 0, true)
        }
    }

    onExpandedChanged: {
        userScrolling = false
        recenterTimer.restart()
    }

    function scrollToLine(idx, animate) {
        if (!synced || fullList.count <= 0) return
        const targetIdx = Math.max(0, Math.min(fullList.count - 1, idx))
        const item = fullList.itemAtIndex(targetIdx)
        if (!animate || !item || fullList.height <= 0) {
            scrollAnim.stop()
            fullList.positionViewAtIndex(targetIdx, ListView.Center)
            return
        }
        const minY = fullList.originY - fullList.topMargin
        const maxY = Math.max(minY, fullList.originY + fullList.contentHeight + fullList.bottomMargin - fullList.height)
        const desiredY = item.y + item.height * 0.5 - fullList.height * 0.5
        const clampedY = Math.max(minY, Math.min(maxY, desiredY))
        if (Math.abs(fullList.contentY - clampedY) < 1) return
        scrollAnim.stop()
        scrollAnim.from = fullList.contentY
        scrollAnim.to = clampedY
        scrollAnim.start()
    }

    Timer {
        id: recenterTimer
        interval: 210
        onTriggered: {
            if (box.synced && !box.userScrolling && fullList.count > 0)
                box.scrollToLine(box.currentIdx >= 0 ? box.currentIdx : 0, true)
        }
    }

    Timer {
        id: fetchDebounce
        interval: 260
        onTriggered: box.requestLyrics(false)
    }

    Timer {
        id: posTimer
        interval: 80
        repeat: true
        running: box.active && box.hasMedia && box.isPlaying
        onTriggered: {
            box.syncTick = (box.syncTick + 1) % 25
            if (box.syncTick === 0 || box.anchorMs <= 0) {
                box.refreshPosition()
            }
            if (box.anchorMs > 0) {
                const elapsed = Math.max(0, (Date.now() - box.anchorMs) / 1000.0)
                const next = box.anchorPos + elapsed
                box.posSec = box.trackLen > 0 ? Math.min(box.trackLen, next) : next
            }
        }
    }

    Process {
        id: pPos
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const v = parseFloat(text.trim())
                if (!isNaN(v) && v >= 0) {
                    const drift = Math.abs(v - box.posSec)
                    box.anchorPos = v
                    box.anchorMs = Date.now()
                    if (drift >= 0.35 || !box.isPlaying) box.posSec = v
                }
            }
        }
    }

    Timer {
        id: scrollResumeTimer
        interval: 4000
        onTriggered: box.userScrolling = false
    }

    Process {
        id: fetchProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                box.loading = false
                try {
                    const d = JSON.parse(text)
                    box.found = d.found === true
                    box.synced = d.synced === true
                    box.instrumental = d.instrumental === true
                    box.lines = Array.isArray(d.lines) ? d.lines : []
                } catch (e) {
                    box.found = false
                    box.synced = false
                    box.instrumental = false
                    box.lines = []
                }
                if (box.active) {
                    box.refreshPosition()
                    Qt.callLater(() => box.scrollToLine(box.currentIdx >= 0 ? box.currentIdx : 0, false))
                }
            }
        }
    }

    // ── Visual container ─────────────────────────────────────────────────────
    readonly property int targetH: expanded ? px(208) : px(88)
    implicitHeight: hasMedia ? targetH : 0
    height: implicitHeight
    radius: px(12)
    color: Theme.alpha(Theme.text, 0.045)
    border.width: 1
    border.color: Theme.alpha(accent, 0.20)
    clip: true

    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    Row {
        id: bodyRow
        anchors.fill: parent
        anchors.margins: px(10)
        spacing: px(12)

        readonly property int leftW: Math.round((width - 1 - 2 * spacing) * 0.36)
        readonly property int rightW: width - leftW - 1 - 2 * spacing

        // ── Left: Album Art + Track Info + Mini Controls + Progress ──────────
        Item {
            width: bodyRow.leftW
            height: parent.height

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: px(7)

                Row {
                    width: parent.width
                    spacing: px(10)

                    // Album art thumbnail
                    Rectangle {
                        width: px(46)
                        height: px(46)
                        radius: px(9)
                        color: Theme.alpha(box.accent, 0.16)
                        border.width: 1
                        border.color: Theme.alpha(box.accent, 0.30)
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: box.trackArt
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            visible: status === Image.Ready
                        }
                        LucidIcon {
                            anchors.centerIn: parent
                            name: "music_note"
                            size: box.px(22)
                            color: box.accent
                            visible: box.trackArt === ""
                        }
                    }

                    // Title + artist + mini transport controls
                    Column {
                        width: parent.width - box.px(56)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: px(2)

                        Text {
                            width: parent.width
                            text: box.trackTitle
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: box.fs(12)
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: box.trackArtist !== "" ? box.trackArtist : "Now Playing"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: box.fs(10)
                            elide: Text.ElideRight
                        }

                        Row {
                            spacing: px(4)
                            topPadding: px(2)

                            // Previous
                            Rectangle {
                                width: box.px(22); height: box.px(20); radius: box.px(6)
                                color: prevMa.containsMouse ? Theme.alpha(Theme.text, 0.14) : "transparent"
                                LucidIcon {
                                    anchors.centerIn: parent; name: "skip_previous"; size: box.px(14)
                                    color: prevMa.containsMouse ? Theme.text : Theme.textDim
                                }
                                MouseArea {
                                    id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (box.player && box.player.canGoPrevious) box.player.previous()
                                }
                            }
                            // Play / Pause
                            Rectangle {
                                width: box.px(24); height: box.px(20); radius: box.px(6)
                                color: Theme.alpha(box.accent, playMa.containsMouse ? 0.34 : 0.22)
                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: box.isPlaying ? "pause" : "play_arrow"
                                    size: box.px(14)
                                    color: box.accent
                                }
                                MouseArea {
                                    id: playMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (box.player) box.player.togglePlaying()
                                }
                            }
                            // Next
                            Rectangle {
                                width: box.px(22); height: box.px(20); radius: box.px(6)
                                color: nextMa.containsMouse ? Theme.alpha(Theme.text, 0.14) : "transparent"
                                LucidIcon {
                                    anchors.centerIn: parent; name: "skip_next"; size: box.px(14)
                                    color: nextMa.containsMouse ? Theme.text : Theme.textDim
                                }
                                MouseArea {
                                    id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (box.player && box.player.canGoNext) box.player.next()
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: box.px(6)
                                visible: box.trackLen > 0
                                text: box.fmtTime(box.posSec) + " / " + box.fmtTime(box.trackLen)
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: box.fs(9)
                            }
                        }
                    }
                }

                // Thin clickable progress bar
                Item {
                    width: parent.width
                    height: box.px(8)
                    visible: box.trackLen > 0

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: box.px(3)
                        radius: box.px(2)
                        color: Theme.alpha(Theme.text, 0.12)

                        Rectangle {
                            width: box.trackLen > 0 ? Math.max(0, Math.min(parent.width, parent.width * (box.posSec / box.trackLen))) : 0
                            height: parent.height
                            radius: parent.radius
                            color: box.accent
                            Behavior on width { NumberAnimation { duration: 85; easing.type: Easing.Linear } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (!box.hasMedia || box.trackLen <= 0) return
                            const target = Math.max(0, Math.min(box.trackLen, (mouse.x / width) * box.trackLen))
                            box.seekTo(target)
                        }
                    }
                }
            }
        }

        // ── Vertical divider ─────────────────────────────────────────────────
        Rectangle {
            width: 1
            height: parent.height
            color: Theme.alpha(Theme.text, 0.12)
        }

        // ── Right: Synced Lyrics (compact 3-line or expanded full list) ──────
        Item {
            id: lyricsArea
            width: bodyRow.rightW
            height: parent.height
            clip: true

            // Top-right online toggle + expand/collapse + refresh controls
            Row {
                anchors.top: parent.top
                anchors.right: parent.right
                spacing: box.px(4)
                z: 10

                Rectangle {
                    width: box.px(22); height: box.px(22); radius: box.px(6)
                    color: onlineMa.containsMouse
                        ? Theme.alpha(box.accent, 0.20)
                        : (box.onlineEnabled ? "transparent" : Theme.alpha(Theme.text, 0.08))
                    LucidIcon {
                        anchors.centerIn: parent
                        name: box.onlineEnabled ? "lyrics" : "visibility_off"
                        size: box.px(13)
                        color: box.onlineEnabled
                            ? (onlineMa.containsMouse ? box.accent : Theme.textDim)
                            : Theme.textFaint
                    }
                    MouseArea {
                        id: onlineMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: box.onlineToggled(!box.onlineEnabled)
                    }
                }

                Rectangle {
                    visible: box.onlineEnabled && !box.found && !box.loading
                    width: box.px(22); height: box.px(22); radius: box.px(6)
                    color: refMa.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                    LucidIcon {
                        anchors.centerIn: parent; name: "refresh"; size: box.px(13)
                        color: refMa.containsMouse ? Theme.text : Theme.textDim
                    }
                    MouseArea {
                        id: refMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: box.requestLyrics(true)
                    }
                }

                Rectangle {
                    visible: box.onlineEnabled && box.found && box.lines.length > 0
                    width: box.px(22); height: box.px(22); radius: box.px(6)
                    color: expMa.containsMouse ? Theme.alpha(box.accent, 0.20) : Theme.alpha(Theme.text, 0.06)
                    LucidIcon {
                        anchors.centerIn: parent
                        name: box.expanded ? "expand_less" : "expand_more"
                        size: box.px(14)
                        color: expMa.containsMouse ? box.accent : Theme.textDim
                    }
                    MouseArea {
                        id: expMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            box.expanded = !box.expanded
                            box.userScrolling = false
                        }
                    }
                }
            }

            // Status placeholders (disabled / loading / instrumental / not found)
            Text {
                anchors.centerIn: parent
                visible: !box.onlineEnabled || box.loading || !box.found || box.instrumental || box.lines.length === 0
                text: !box.onlineEnabled
                    ? "Online lyrics đã tắt (bấm biểu tượng góc phải để bật)"
                    : (box.loading
                        ? "Đang tìm lyrics..."
                        : (box.instrumental ? "♫ Nhạc không lời" : "Chưa có lyrics cho bài này"))
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: box.fs(11)
                font.italic: true
            }

            // Unified Apple-Music-style smooth-scrolling lyrics list (compact 3-line & expanded full list)
            NumberAnimation {
                id: scrollAnim
                target: fullList
                property: "contentY"
                duration: 480
                easing.type: Easing.OutQuart
            }

            ListView {
                id: fullList
                visible: box.found && box.lines.length > 0
                anchors.fill: parent
                anchors.rightMargin: box.px(26)
                spacing: box.px(4)
                cacheBuffer: 420
                topMargin: box.synced ? Math.max(8, Math.round(height * 0.36)) : 4
                bottomMargin: box.synced ? Math.max(8, Math.round(height * 0.36)) : 4
                clip: true
                interactive: box.expanded || !box.synced
                boundsBehavior: Flickable.StopAtBounds
                model: box.lines

                onMovementStarted: {
                    scrollAnim.stop()
                    box.userScrolling = true
                    scrollResumeTimer.restart()
                }
                WheelHandler {
                    enabled: box.expanded || !box.synced
                    onWheel: {
                        scrollAnim.stop()
                        box.userScrolling = true
                        scrollResumeTimer.restart()
                    }
                }

                delegate: Item {
                    required property var modelData
                    required property int index
                    readonly property int activeIdx: box.currentIdx >= 0 ? box.currentIdx : 0
                    readonly property int dist: Math.abs(index - activeIdx)
                    readonly property bool isCurrent: box.synced && index === activeIdx
                    readonly property bool isPast: box.synced && index < activeIdx

                    width: fullList.width
                    height: lineTxt.implicitHeight + box.px(4)

                    Text {
                        id: lineTxt
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        anchors.verticalCenter: parent.verticalCenter
                        transformOrigin: Item.Center
                        text: modelData.text
                        wrapMode: box.expanded || !box.synced ? Text.WordWrap : Text.NoWrap
                        elide: box.expanded || !box.synced ? Text.ElideNone : Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: box.fs(12.5)
                        font.bold: isCurrent

                        color: isCurrent
                            ? (box.currentIdx >= 0 ? box.accent : Theme.text)
                            : (lineMa.containsMouse ? Theme.text : Theme.textDim)
                        opacity: !box.synced
                            ? 0.88
                            : (isCurrent ? 1.0
                                : (dist === 1
                                    ? (isPast ? 0.36 : 0.54)
                                    : (!box.expanded ? 0.0 : (isPast ? 0.28 : 0.52))))
                        scale: !box.synced
                            ? 0.90
                            : (isCurrent ? 1.0 : (dist === 1 ? 0.88 : 0.84))

                        Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutQuart } }
                        Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutQuart } }
                        Behavior on color { ColorAnimation { duration: 320; easing.type: Easing.OutQuart } }
                    }
                    MouseArea {
                        id: lineMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!box.expanded && box.synced) {
                                box.expanded = true
                                box.userScrolling = false
                                return
                            }
                            if (!box.synced || modelData.t < 0) return
                            box.seekTo(modelData.t)
                            box.userScrolling = false
                            box.scrollToLine(index, true)
                        }
                    }
                }
            }
        }
    }
}
