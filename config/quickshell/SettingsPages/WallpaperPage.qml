// ~/.config/quickshell/SettingsPages/WallpaperPage.qml
// Wallpaper control module for HYPR//DECK: active preview, auto-rotation timer,
// awww transition/scaling (synced with hyprquickpaper), and live MP4 power policy.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../icons"

Item {
    id: page
    signal closeRequested()
    signal searchFocusReleased()

    readonly property string home: Quickshell.env("HOME")
    readonly property string statePath: home + "/.config/quickshell/state/wallpaper.json"
    readonly property string pickerSettingsPath: home + "/.config/quickshell/hyprquickpaper/settings.json"
    readonly property string pickerConfigPath: home + "/.config/quickshell/hyprquickpaper/config.json"
    readonly property string lastWallPath: home + "/.cache/lilzieus/last-wallpaper"
    readonly property string stillPath: home + "/.cache/lilzieus/current-still.png"
    readonly property string timerPath: home + "/.config/systemd/user/wallpaper-random.timer"
    readonly property string commandsScript: home + "/.config/quickshell/hyprquickpaper/commands.sh"
    readonly property string randomScript: home + "/.config/hypr/scripts/wallpaper-random.sh"
    readonly property string pauseScript: home + "/.config/hypr/scripts/live-wallpaper-pause.sh"

    // ---- Active wallpaper & library telemetry ----
    property string wallpaperDir: home + "/Pictures/Wallpapers"
    property string currentWallpaper: ""
    property int previewRev: 0
    property int staticCount: 0
    property int liveCount: 0
    property bool randomBusy: false

    readonly property string currentName: {
        if (!currentWallpaper) return "No wallpaper selected"
        const parts = currentWallpaper.split("/")
        return parts[parts.length - 1] || currentWallpaper
    }
    readonly property string currentKind: {
        const low = currentWallpaper.toLowerCase()
        if (/\.(mp4|mkv|webm|mov)$/.test(low)) return "LIVE MP4"
        if (/\.gif$/.test(low)) return "GIF"
        return "STATIC"
    }
    readonly property bool isLiveCurrent: currentKind === "LIVE MP4"

    // ---- Auto-rotation timer state ----
    property bool timerEnabled: false
    property string timerInterval: "5min"
    readonly property var intervalOptions: [
        { id: "2min",  label: "2M" },
        { id: "5min",  label: "5M" },
        { id: "10min", label: "10M" },
        { id: "15min", label: "15M" },
        { id: "30min", label: "30M" },
        { id: "1h",    label: "1H" }
    ]

    // ---- Transition & scaling (synced with hyprquickpaper/settings.json) ----
    property var pickerObj: ({})
    property string transition: "outer"
    property real transitionDuration: 1.0
    property string resizeMode: "fill"

    readonly property var transitionOptions: [
        { id: "fade",   label: "FADE" },
        { id: "outer",  label: "OUTER" },
        { id: "wipe",   label: "WIPE" },
        { id: "grow",   label: "GROW" },
        { id: "wave",   label: "WAVE" },
        { id: "center", label: "CENTER" },
        { id: "simple", label: "SIMPLE" },
        { id: "random", label: "RANDOM" },
        { id: "none",   label: "NONE" }
    ]
    readonly property var resizeOptions: [
        { id: "fill",    label: "FILL (CROP)" },
        { id: "fit",     label: "FIT (CONTAIN)" },
        { id: "stretch", label: "STRETCH" },
        { id: "center",  label: "CENTER" }
    ]

    // ---- Live wallpaper & power policy (state/wallpaper.json) ----
    property bool includeLiveInRandom: true
    property bool pauseOnWindow: true
    property bool pauseOnBattery: true

    // ---- Persistence helpers ----
    function savePolicy() {
        policyFile.setText(JSON.stringify({
            includeLiveInRandom: page.includeLiveInRandom,
            pauseOnWindow: page.pauseOnWindow,
            pauseOnBattery: page.pauseOnBattery
        }, null, 2) + "\n")
        Quickshell.execDetached(["bash", page.pauseScript, "--once"])
    }

    function savePickerSettings(reapplyResize) {
        const obj = Object.assign({}, page.pickerObj)
        obj.transition = page.transition
        obj.transitionDuration = Math.round(page.transitionDuration * 10) / 10
        obj.resize = page.resizeMode
        page.pickerObj = obj
        pickerSettingsFile.setText(JSON.stringify(obj, null, 2) + "\n")
        if (reapplyResize && page.currentWallpaper !== "") {
            Quickshell.execDetached([
                "bash", page.commandsScript,
                page.currentWallpaper, "none", "0", "notheme", page.resizeMode
            ])
        }
    }

    function setTimerEnabled(on) {
        page.timerEnabled = on
        timerToggleProc.running = false
        timerToggleProc.command = on
            ? ["systemctl", "--user", "enable", "--now", "wallpaper-random.timer"]
            : ["systemctl", "--user", "disable", "--now", "wallpaper-random.timer"]
        timerToggleProc.running = true
    }

    function setTimerInterval(iv) {
        if (page.timerInterval === iv) return
        page.timerInterval = iv
        const unitText = "[Unit]\n"
            + "Description=Rotate Hyprland wallpaper every " + iv + "\n\n"
            + "[Timer]\n"
            + "OnActiveSec=" + iv + "\n"
            + "OnUnitActiveSec=" + iv + "\n"
            + "AccuracySec=15s\n\n"
            + "[Install]\n"
            + "WantedBy=timers.target\n"
        timerUnitWriter.unitBody = unitText
        timerUnitWriter.running = false
        timerUnitWriter.running = true
    }

    function triggerRandom() {
        if (page.randomBusy) return
        page.randomBusy = true
        randomProc.running = false
        randomProc.running = true
    }

    function openPicker() {
        Quickshell.execDetached(["qs", "-n", "-p", page.home + "/.config/quickshell/hyprquickpaper"])
    }

    function openFolder() {
        Quickshell.execDetached(["xdg-open", page.wallpaperDir])
    }

    function refreshTelemetry() {
        timerStatusProc.running = false
        timerStatusProc.running = true
        countProc.running = false
        countProc.running = true
    }

    onVisibleChanged: if (visible) refreshTelemetry()
    Component.onCompleted: refreshTelemetry()

    // ---- FileViews ----
    FileView {
        id: policyFile
        path: page.statePath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                if (typeof s.includeLiveInRandom === "boolean") page.includeLiveInRandom = s.includeLiveInRandom
                if (typeof s.pauseOnWindow === "boolean") page.pauseOnWindow = s.pauseOnWindow
                if (typeof s.pauseOnBattery === "boolean") page.pauseOnBattery = s.pauseOnBattery
            } catch (e) {}
        }
    }

    FileView {
        id: pickerConfigFile
        path: page.pickerConfigPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const c = JSON.parse(text())
                if (typeof c.wallpaper_path === "string" && c.wallpaper_path.trim() !== "") {
                    page.wallpaperDir = c.wallpaper_path.replace("$HOME", page.home).replace(/\/+$/, "")
                    countProc.running = false
                    countProc.running = true
                }
            } catch (e) {}
        }
    }

    FileView {
        id: pickerSettingsFile
        path: page.pickerSettingsPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                if (s && typeof s === "object") {
                    page.pickerObj = s
                    if (typeof s.transition === "string") page.transition = s.transition
                    if (typeof s.transitionDuration === "number")
                        page.transitionDuration = Math.max(0.2, Math.min(3.0, s.transitionDuration))
                    if (typeof s.resize === "string") page.resizeMode = s.resize
                }
            } catch (e) {}
        }
    }

    FileView {
        id: lastWallFile
        path: page.lastWallPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            page.currentWallpaper = text().trim()
            previewBumpTimer.restart()
        }
    }

    FileView {
        id: timerUnitFile
        path: page.timerPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().match(/^\s*OnUnitActiveSec\s*=\s*(\S+)/m)
            if (m && m[1]) page.timerInterval = m[1]
        }
    }

    // Small delay so current-still.png symlink updates before Image reloads
    Timer {
        id: previewBumpTimer
        interval: 260
        onTriggered: page.previewRev++
    }

    // ---- Processes ----
    Process {
        id: timerStatusProc
        command: ["systemctl", "--user", "is-enabled", "wallpaper-random.timer"]
        stdout: StdioCollector {
            onStreamFinished: page.timerEnabled = text.trim() === "enabled"
        }
    }

    Process {
        id: timerToggleProc
        onExited: {
            timerStatusProc.running = false
            timerStatusProc.running = true
        }
    }

    Process {
        id: timerUnitWriter
        property string unitBody: ""
        command: [
            "sh", "-c",
            "mkdir -p -- \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\" && systemctl --user daemon-reload && if systemctl --user is-active --quiet wallpaper-random.timer; then systemctl --user restart wallpaper-random.timer; fi",
            "timerwrite",
            page.timerPath,
            unitBody
        ]
    }

    Process {
        id: randomProc
        command: ["bash", page.randomScript]
        onExited: {
            page.randomBusy = false
            lastWallFile.reload()
            previewBumpTimer.restart()
        }
    }

    Process {
        id: countProc
        command: [
            "sh", "-c",
            "d=\"$1\"; [ -d \"$d\" ] || { echo '0 0'; exit 0; }; "
            + "s=$(find \"$d\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.avif' \\) | wc -l); "
            + "l=$(find \"$d\" -maxdepth 1 -type f \\( -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \\) | wc -l); "
            + "echo \"$s $l\"",
            "wpcount",
            page.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/)
                if (parts.length >= 2) {
                    page.staticCount = parseInt(parts[0], 10) || 0
                    page.liveCount = parseInt(parts[1], 10) || 0
                }
            }
        }
    }

    // ---- Shared sci-fi subcomponents ----
    component SectionLabel: Text {
        color: Theme.textFaint
        font.family: Theme.monoFont
        font.pixelSize: 10
        font.bold: true
        font.letterSpacing: 1.0
        topPadding: 4
    }

    component ActionChip: Rectangle {
        id: ac
        property string icon: ""
        property string label: ""
        property bool accentStyle: false
        property bool busy: false
        signal clicked()

        height: 30
        width: acRow.implicitWidth + 20
        radius: 3
        opacity: busy ? 0.65 : 1.0
        color: accentStyle
            ? Theme.alpha(Theme.accentSolid, acMa.containsMouse ? 0.28 : 0.16)
            : (acMa.containsMouse ? Theme.alpha(Theme.text, 0.11) : Theme.alpha(Theme.text, 0.05))
        border.width: 1
        border.color: accentStyle
            ? Theme.alpha(Theme.accentSolid, acMa.containsMouse ? 0.9 : 0.55)
            : (acMa.containsMouse ? Theme.alpha(Theme.text, 0.24) : Theme.alpha(Theme.text, 0.10))

        Row {
            id: acRow
            anchors.centerIn: parent
            spacing: 6
            LucidIcon {
                visible: ac.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: ac.icon
                size: 14
                color: ac.accentStyle ? Theme.accentSolid : (acMa.containsMouse ? Theme.text : Theme.textDim)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ac.label
                color: ac.accentStyle ? Theme.accentSolid : Theme.text
                font.family: Theme.monoFont
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.6
            }
        }

        MouseArea {
            id: acMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: !ac.busy
            cursorShape: Qt.PointingHandCursor
            onClicked: ac.clicked()
        }
    }

    component ToggleRow: Rectangle {
        id: tr
        property string title: ""
        property string desc: ""
        property bool checked: false
        signal toggled(bool nextVal)

        width: contentCol.width
        height: 60
        radius: 4
        color: Theme.alpha(Theme.bgCard, 0.72)
        border.width: 1
        border.color: trMa.containsMouse ? Theme.alpha(Theme.accentSolid, 0.35) : Theme.alpha(Theme.text, 0.08)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: tr.title
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                }
                Text {
                    text: tr.desc
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            SSwitch {
                checked: tr.checked
            }
        }

        MouseArea {
            id: trMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tr.toggled(!tr.checked)
        }
    }

    // ---- Main scrollable layout ----
    Flickable {
        id: scrollArea
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentCol
            width: parent.width - 8
            spacing: 10

            SHeader {
                title: "WALLPAPER"
                subtitle: "Active backdrop, auto-rotation timer, transition physics, and live MP4 power policy"
            }

            // ---- Active Wallpaper Hero Card ----
            Rectangle {
                width: contentCol.width
                height: 142
                radius: 4
                color: Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: Theme.alpha(Theme.accentSolid, 0.24)

                // Top-left tactical bracket accent
                Rectangle { x: 0; y: 0; width: 20; height: 2; color: Theme.accentSolid }
                Rectangle { x: 0; y: 0; width: 2; height: 14; color: Theme.accentSolid }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 16

                    // 16:9 Live Preview Thumbnail
                    Rectangle {
                        Layout.preferredWidth: 202
                        Layout.preferredHeight: 114
                        radius: 4
                        color: Theme.alpha(Theme._bgBase, 0.85)
                        border.width: 1
                        border.color: Theme.alpha(Theme.accentSolid, 0.35)
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: "file://" + page.stillPath + "?r=" + page.previewRev
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            asynchronous: true
                            cache: false
                        }

                        // Corner media-type pill
                        Rectangle {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.margins: 6
                            height: 18
                            width: kindTxt.implicitWidth + 10
                            radius: 2
                            color: Theme.alpha(Theme._bgBase, 0.84)
                            border.width: 1
                            border.color: page.isLiveCurrent ? Theme.accentSolid : Theme.alpha(Theme.text, 0.2)

                            Text {
                                id: kindTxt
                                anchors.centerIn: parent
                                text: page.currentKind
                                color: page.isLiveCurrent ? Theme.accentSolid : Theme.text
                                font.family: Theme.monoFont
                                font.pixelSize: 8
                                font.bold: true
                                font.letterSpacing: 0.7
                            }
                        }
                    }

                    // Active Metadata + Quick Actions
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: page.currentName
                                color: Theme.text
                                font.family: Theme.monoFont
                                font.pixelSize: 14
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                Layout.preferredHeight: 20
                                Layout.preferredWidth: engTxt.implicitWidth + 14
                                radius: 2
                                color: Theme.alpha(Theme.accentSolid, 0.14)
                                border.width: 1
                                border.color: Theme.alpha(Theme.accentSolid, 0.35)
                                Text {
                                    id: engTxt
                                    anchors.centerIn: parent
                                    text: page.isLiveCurrent ? "MPVPAPER · 30FPS VA-API" : "AWWW ENGINE"
                                    color: Theme.accentSolid
                                    font.family: Theme.monoFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }

                        Text {
                            text: page.wallpaperDir + "   ·   " + page.staticCount + " static  /  " + page.liveCount + " live MP4"
                            color: Theme.textDim
                            font.family: Theme.monoFont
                            font.pixelSize: 10
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }

                        Item { Layout.fillHeight: true }

                        Row {
                            spacing: 8
                            ActionChip {
                                icon: "open_in_new"
                                label: "OPEN PICKER (SUPER+W)"
                                accentStyle: true
                                onClicked: page.openPicker()
                            }
                            ActionChip {
                                icon: "shuffle"
                                label: "RANDOM (SUPER+ALT+W)"
                                busy: page.randomBusy
                                onClicked: page.triggerRandom()
                            }
                            ActionChip {
                                icon: "folder_open"
                                label: "OPEN FOLDER"
                                onClicked: page.openFolder()
                            }
                        }
                    }
                }
            }

            // ---- Auto-Rotation Schedule ----
            SectionLabel { text: "AUTO-ROTATION SCHEDULE" }

            ToggleRow {
                title: "Auto-Rotate Wallpaper"
                desc: "Rotate wallpaper automatically via systemd wallpaper-random.timer (pauses in fullscreen games/videos)"
                checked: page.timerEnabled
                onToggled: v => page.setTimerEnabled(v)
            }

            Rectangle {
                width: contentCol.width
                height: 62
                radius: 4
                color: Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.08)
                opacity: page.timerEnabled ? 1.0 : 0.55

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 14

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: "Rotation Interval"
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                        }
                        Text {
                            text: "Updates ~/.config/systemd/user/wallpaper-random.timer and reloads live"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Row {
                        spacing: 6
                        Repeater {
                            model: page.intervalOptions
                            delegate: Rectangle {
                                id: ivChip
                                required property var modelData
                                readonly property bool active: page.timerInterval === modelData.id
                                width: 46
                                height: 28
                                radius: 3
                                color: active
                                    ? Theme.alpha(Theme.accentSolid, 0.22)
                                    : (ivMa.containsMouse ? Theme.alpha(Theme.text, 0.1) : Theme.alpha(Theme.text, 0.05))
                                border.width: 1
                                border.color: active
                                    ? Theme.accentSolid
                                    : (ivMa.containsMouse ? Theme.alpha(Theme.text, 0.22) : Theme.alpha(Theme.text, 0.09))

                                Text {
                                    anchors.centerIn: parent
                                    text: ivChip.modelData.label
                                    color: ivChip.active ? Theme.accentSolid : Theme.textDim
                                    font.family: Theme.monoFont
                                    font.pixelSize: 10
                                    font.bold: ivChip.active
                                }
                                MouseArea {
                                    id: ivMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.setTimerInterval(ivChip.modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            // ---- Transition & Scaling ----
            SectionLabel { text: "TRANSITION & SCALING (SHARED WITH PICKER)" }

            Rectangle {
                width: contentCol.width
                height: transCol.implicitHeight + 28
                radius: 4
                color: Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.08)

                Column {
                    id: transCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 14

                    // Transition effect chips
                    Column {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: "TRANSITION EFFECT"
                            color: Theme.textDim
                            font.family: Theme.monoFont
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.7
                        }

                        Flow {
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: page.transitionOptions
                                delegate: Rectangle {
                                    id: trChip
                                    required property var modelData
                                    readonly property bool active: page.transition === modelData.id
                                    height: 28
                                    width: Math.max(72, trTxt.implicitWidth + 22)
                                    radius: 3
                                    color: active
                                        ? Theme.alpha(Theme.accentSolid, 0.22)
                                        : (trChipMa.containsMouse ? Theme.alpha(Theme.text, 0.1) : Theme.alpha(Theme.text, 0.04))
                                    border.width: 1
                                    border.color: active
                                        ? Theme.accentSolid
                                        : (trChipMa.containsMouse ? Theme.alpha(Theme.text, 0.22) : Theme.alpha(Theme.text, 0.09))

                                    Text {
                                        id: trTxt
                                        anchors.centerIn: parent
                                        text: trChip.modelData.label
                                        color: trChip.active ? Theme.accentSolid : Theme.text
                                        font.family: Theme.monoFont
                                        font.pixelSize: 10
                                        font.bold: trChip.active
                                    }
                                    MouseArea {
                                        id: trChipMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            page.transition = trChip.modelData.id
                                            page.savePickerSettings(false)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Transition duration slider
                    ValueSlider {
                        width: parent.width
                        label: "TRANSITION DURATION"
                        from: 0.2
                        to: 3.0
                        step: 0.1
                        decimals: 1
                        unit: " s"
                        value: page.transitionDuration
                        onMoved: v => page.transitionDuration = v
                        onCommitted: v => {
                            page.transitionDuration = v
                            page.savePickerSettings(false)
                        }
                    }

                    // Scaling mode selector
                    Column {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: "SCALING MODE (APPLIES IMMEDIATELY)"
                            color: Theme.textDim
                            font.family: Theme.monoFont
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.7
                        }

                        Row {
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: page.resizeOptions
                                delegate: Rectangle {
                                    id: rzBtn
                                    required property var modelData
                                    readonly property bool active: page.resizeMode === modelData.id
                                    width: Math.floor((parent.width - 24) / 4)
                                    height: 32
                                    radius: 3
                                    color: active
                                        ? Theme.alpha(Theme.accentSolid, 0.22)
                                        : (rzMa.containsMouse ? Theme.alpha(Theme.text, 0.1) : Theme.alpha(Theme.text, 0.04))
                                    border.width: 1
                                    border.color: active
                                        ? Theme.accentSolid
                                        : (rzMa.containsMouse ? Theme.alpha(Theme.text, 0.22) : Theme.alpha(Theme.text, 0.09))

                                    Text {
                                        anchors.centerIn: parent
                                        text: rzBtn.modelData.label
                                        color: rzBtn.active ? Theme.accentSolid : Theme.text
                                        font.family: Theme.monoFont
                                        font.pixelSize: 10
                                        font.bold: rzBtn.active
                                    }
                                    MouseArea {
                                        id: rzMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            page.resizeMode = rzBtn.modelData.id
                                            page.savePickerSettings(true)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- Live Wallpaper & Power Policy ----
            SectionLabel { text: "LIVE MP4 & POWER POLICY" }

            ToggleRow {
                title: "Include Live MP4 in Auto-Rotate"
                desc: "Allow random wallpaper rotation to choose animated MP4/WebM wallpapers when plugged into AC"
                checked: page.includeLiveInRandom
                onToggled: v => { page.includeLiveInRandom = v; page.savePolicy() }
            }

            ToggleRow {
                title: "Pause Live Wallpaper When Windows Open"
                desc: "Freeze mpvpaper (0% GPU/CPU) whenever any visible monitor has an open or fullscreen window"
                checked: page.pauseOnWindow
                onToggled: v => { page.pauseOnWindow = v; page.savePolicy() }
            }

            ToggleRow {
                title: "Battery Saver for Live Wallpapers"
                desc: "Automatically freeze mpvpaper and restrict auto-rotation to static images while on battery"
                checked: page.pauseOnBattery
                onToggled: v => { page.pauseOnBattery = v; page.savePolicy() }
            }
        }
    }
}
