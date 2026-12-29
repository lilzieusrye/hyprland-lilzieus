import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../"
import "../icons"

Item {
    id: page
    signal searchFocusReleased()

    // ── Config ────────────────────────────────────────────────
    readonly property string mono: Theme.monoFont
    readonly property int hardwareLabelSize: Theme.textSizeGroup
    readonly property int hardwareTextSize: Theme.textSizeGroup
    readonly property int rightMargin: 10

    // ── Paths ─────────────────────────────────────────────────
    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string imgDir: homeDir + "/.config/quickshell/imgs"
    readonly property string customAvatar: imgDir + "/pfp_custom"
    readonly property string fastfetchLogo: imgDir + "/pfp_anim.gif"

    // ── Avatar opacity (scroll over the picture to change, saved to disk) ──
    readonly property string stateDir: homeDir + "/.config/quickshell/state"
    property real avatarOpacity: 0.7

    function setAvatarOpacity(v) {
        const n = Math.round(Math.max(0.1, Math.min(1, v)) * 100) / 100
        if (n === avatarOpacity) return
        avatarOpacity = n
        pfpSaveTimer.restart()
    }

    FileView {
        id: pfpState
        path: page.stateDir + "/pfp.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text())
                if (typeof j.opacity === "number")
                    page.avatarOpacity = Math.max(0.1, Math.min(1, j.opacity))
            } catch (e) {}
        }
    }
    Timer {
        id: pfpSaveTimer
        interval: 400
        onTriggered: pfpState.setText(JSON.stringify({ opacity: page.avatarOpacity }))
    }

    // ── Online & Privacy preferences (synced with sidepanel-state.json & bar-state.json) ──
    property var sidepanelObj: ({})
    property bool onlineLyrics: true
    property var barObj: ({})
    property bool onlineWeather: true
    property string weatherCity: ""
    property bool citySavedFlash: false

    function setOnlineLyrics(on) {
        page.onlineLyrics = on
        const obj = Object.assign({}, page.sidepanelObj)
        obj.onlineLyrics = on
        page.sidepanelObj = obj
        sidepanelStateFile.setText(JSON.stringify(obj))
    }

    function setOnlineWeather(on) {
        page.onlineWeather = on
        const obj = Object.assign({}, page.barObj)
        obj.weatherEnabled = on
        page.barObj = obj
        barStateFile.setText(JSON.stringify(obj, null, 2))
    }

    function saveWeatherCity(city) {
        const trimmed = String(city || "").trim()
        page.weatherCity = trimmed
        const obj = Object.assign({}, page.barObj)
        obj.weatherCity = trimmed
        page.barObj = obj
        barStateFile.setText(JSON.stringify(obj, null, 2))
        page.citySavedFlash = true
        citySavedTimer.restart()
        page.searchFocusReleased()
    }

    Timer {
        id: citySavedTimer
        interval: 1400
        onTriggered: page.citySavedFlash = false
    }

    FileView {
        id: sidepanelStateFile
        path: page.stateDir + "/sidepanel-state.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                if (s && typeof s === "object") {
                    page.sidepanelObj = s
                    page.onlineLyrics = s.onlineLyrics !== false
                }
            } catch (e) {}
        }
    }

    FileView {
        id: barStateFile
        path: page.stateDir + "/bar-state.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                if (s && typeof s === "object") {
                    page.barObj = s
                    page.onlineWeather = s.weatherEnabled !== false
                    if (typeof s.weatherCity === "string") {
                        page.weatherCity = s.weatherCity
                        if (!cityInput.activeFocus) cityInput.text = s.weatherCity
                    }
                }
            } catch (e) {}
        }
    }

    // ── State ─────────────────────────────────────────────────
    // CPU / GPU / memory / network / temperatures come from the shared
    // SystemStats singleton. The bar reads the same one, so both always agree.
    property string os: "..."
    property string wm: "Hyprland"
    property string uptime: "..."
    property string currentTime: ""

    readonly property string memoryText: SystemStats.memTotalKb > 0
        ? formatMemory(SystemStats.memUsedKb) + " / " + formatMemory(SystemStats.memTotalKb)
        : "Loading..."

    // Network graph scale: peak of the visible history (at least 100 KB/s)
    function netScaleOf(down, up) {
        var peak = 0
        for (var i = 0; i < down.length; i++) if (down[i] > peak) peak = down[i]
        for (var j = 0; j < up.length; j++) if (up[j] > peak) peak = up[j]
        return Math.max(100 * 1024, peak * 1.15)
    }
    readonly property real netScale: netScaleOf(SystemStats.netDownHistory, SystemStats.netUpHistory)

    // ── Helpers ───────────────────────────────────────────────
    function formatMemory(kb) {
        var gb = kb / 1024 / 1024
        return gb >= 1 ? gb.toFixed(1) + " GiB" : Math.round(kb / 1024) + " MiB"
    }

    function formatRate(b) {
        if (b >= 1073741824) return (b / 1073741824).toFixed(2) + " GB/s"
        if (b >= 1048576)    return (b / 1048576).toFixed(1) + " MB/s"
        if (b >= 1024)       return Math.round(b / 1024) + " KB/s"
        return Math.round(b) + " B/s"
    }

    function formatBytes(b) {
        if (b >= 1099511627776) return (b / 1099511627776).toFixed(2) + " TiB"
        if (b >= 1073741824)    return (b / 1073741824).toFixed(1) + " GiB"
        if (b >= 1048576)       return (b / 1048576).toFixed(0) + " MiB"
        return Math.round(b / 1024) + " KiB"
    }

    function formatUptime(text) {
        var s = Math.floor(parseFloat(text))
        if (isNaN(s)) return "—"
        var d = Math.floor(s / 86400)
        var h = Math.floor(s % 86400 / 3600)
        var m = Math.floor(s % 3600 / 60)
        return (d ? d + "d " : "") + (h || d ? h + "h " : "") + m + "m"
    }

    function tempText(t) { return t >= 0 ? t + "°C" : "—" }

    function updateClock() {
        currentTime = Qt.formatTime(new Date(), "HH:mm:ss")
    }

    // Thin line with a soft fade toward the baseline and a live point.
    // The graph scrolls in from the right edge.
    function drawGraph(ctx, hist) {
        var w = ctx.canvas.width
        var h = ctx.canvas.height
        ctx.clearRect(0, 0, w, h)

        // baseline hairline
        ctx.globalAlpha = 0.5
        ctx.strokeStyle = Theme.border
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.moveTo(0, h - 0.5)
        ctx.lineTo(w, h - 0.5)
        ctx.stroke()
        ctx.globalAlpha = 1

        // No samples yet -> flat line at 0, so the graph is never empty
        var n = hist.length
        if (n === 0) { hist = [0]; n = 1 }

        var a = Theme.accent
        var baseY = h - 1
        var span = h - 6
        // Horizontal zoom: the samples always stretch across the full width,
        // so the graph is complete from the first seconds instead of
        // slowly scrolling in from the right.
        var step = n > 1 ? w / (n - 1) : 0

        // Zoom: fit the vertical range to the visible data (min..max) instead
        // of a fixed 0..100, with a minimum window of 10 points and 15% padding
        var lo = hist[0], hi = hist[0]
        for (var q = 1; q < n; q++) {
            if (hist[q] < lo) lo = hist[q]
            if (hist[q] > hi) hi = hist[q]
        }
        if (hi - lo < 10) {
            var mid = (hi + lo) / 2
            lo = mid - 5
            hi = mid + 5
        }
        var pad = (hi - lo) * 0.15
        lo = Math.max(0, lo - pad)
        hi = Math.min(100, hi + pad)
        var range = Math.max(1, hi - lo)

        var xs = [], ys = []
        for (var i = 0; i < n; i++) {
            xs.push(i * step)
            ys.push(baseY - Math.max(0, Math.min(1, (hist[i] - lo) / range)) * span)
        }

        // Single sample -> flat line across the full width
        if (n === 1) {
            xs = [0, w]
            ys = [ys[0], ys[0]]
            n = 2
        }

        // soft fill
        var g = ctx.createLinearGradient(0, baseY, 0, baseY - span)
        g.addColorStop(0, Qt.rgba(a.r, a.g, a.b, 0.0))
        g.addColorStop(1, Qt.rgba(a.r, a.g, a.b, 0.20))
        ctx.beginPath()
        ctx.moveTo(xs[0], baseY)
        for (var j = 0; j < n; j++) ctx.lineTo(xs[j], ys[j])
        ctx.lineTo(xs[n - 1], baseY)
        ctx.closePath()
        ctx.fillStyle = g
        ctx.fill()

        // line
        ctx.beginPath()
        for (var k = 0; k < n; k++) {
            if (k) ctx.lineTo(xs[k], ys[k])
            else ctx.moveTo(xs[k], ys[k])
        }
        ctx.strokeStyle = a
        ctx.lineWidth = 1.5
        ctx.lineJoin = "round"
        ctx.lineCap = "round"
        ctx.stroke()

        // live point
        ctx.beginPath()
        ctx.arc(xs[n - 1], ys[n - 1], 2.5, 0, Math.PI * 2)
        ctx.fillStyle = a
        ctx.fill()
    }

    // One series for the mirrored network graph.
    // dir = -1 grows upward from baseY, +1 grows downward.
    function drawSeries(ctx, hist, maxV, baseY, span, dir, alpha) {
        var w = ctx.canvas.width
        var n = hist.length
        if (n === 0) { hist = [0]; n = 1 }

        var a = Theme.accent
        var step = n > 1 ? w / (n - 1) : 0
        var xs = [], ys = []
        for (var i = 0; i < n; i++) {
            xs.push(i * step)
            ys.push(baseY + dir * Math.min(1, hist[i] / maxV) * span)
        }
        if (n === 1) {
            xs = [0, w]
            ys = [ys[0], ys[0]]
            n = 2
        }

        var g = ctx.createLinearGradient(0, baseY, 0, baseY + dir * span)
        g.addColorStop(0, Qt.rgba(a.r, a.g, a.b, 0.0))
        g.addColorStop(1, Qt.rgba(a.r, a.g, a.b, 0.20 * alpha))
        ctx.beginPath()
        ctx.moveTo(xs[0], baseY)
        for (var j = 0; j < n; j++) ctx.lineTo(xs[j], ys[j])
        ctx.lineTo(xs[n - 1], baseY)
        ctx.closePath()
        ctx.fillStyle = g
        ctx.fill()

        ctx.beginPath()
        for (var k = 0; k < n; k++) {
            if (k) ctx.lineTo(xs[k], ys[k])
            else ctx.moveTo(xs[k], ys[k])
        }
        // same color handling as drawGraph (accent used as-is, alpha via globalAlpha)
        ctx.globalAlpha = alpha
        ctx.strokeStyle = a
        ctx.lineWidth = 1.5
        ctx.lineJoin = "round"
        ctx.lineCap = "round"
        ctx.stroke()

        ctx.beginPath()
        ctx.arc(xs[n - 1], ys[n - 1], 2.5, 0, Math.PI * 2)
        ctx.fillStyle = a
        ctx.fill()
        ctx.globalAlpha = 1
    }

    // Mirrored graph: download above the center line, upload below it.
    function drawMirror(ctx, down, up, maxV) {
        var w = ctx.canvas.width
        var h = ctx.canvas.height
        ctx.clearRect(0, 0, w, h)

        var mid = Math.round(h / 2)
        ctx.globalAlpha = 0.5
        ctx.strokeStyle = Theme.border
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.moveTo(0, mid + 0.5)
        ctx.lineTo(w, mid + 0.5)
        ctx.stroke()
        ctx.globalAlpha = 1

        var span = h / 2 - 4
        drawSeries(ctx, down, maxV, mid, span, -1, 1.0)
        drawSeries(ctx, up, maxV, mid, span, 1, 1.0)
    }

    // Hairline frame with accent corner brackets
    function drawFrame(ctx) {
        var w = ctx.canvas.width
        var h = ctx.canvas.height
        var L = 12
        ctx.clearRect(0, 0, w, h)

        ctx.globalAlpha = 0.35
        ctx.strokeStyle = Theme.border
        ctx.lineWidth = 1
        ctx.strokeRect(0.5, 0.5, w - 1, h - 1)

        ctx.globalAlpha = 0.9
        ctx.strokeStyle = Theme.accent
        ctx.lineWidth = 1.5
        ctx.beginPath()
        ctx.moveTo(0.75, L); ctx.lineTo(0.75, 0.75); ctx.lineTo(L, 0.75)
        ctx.moveTo(w - L, 0.75); ctx.lineTo(w - 0.75, 0.75); ctx.lineTo(w - 0.75, L)
        ctx.moveTo(w - 0.75, h - L); ctx.lineTo(w - 0.75, h - 0.75); ctx.lineTo(w - L, h - 0.75)
        ctx.moveTo(L, h - 0.75); ctx.lineTo(0.75, h - 0.75); ctx.lineTo(0.75, h - L)
        ctx.stroke()
        ctx.globalAlpha = 1
    }

    // ── Avatar handling ───────────────────────────────────────
    property int avatarRev: 0

    function reloadAvatar() {
        avatarRev++
        avatar.source = "file://" + customAvatar + "?v=" + avatarRev
    }

    function pickAvatar() {
        if (!pPicker.running) pPicker.running = true
    }

    function resetAvatar() {
        pReset.running = true
    }
    function syncFastfetchLogo(force) {
        if (pSync.running) return
        pSync.mode = force ? "force" : "auto"
        pSync.running = true
    }
    // ── Components ────────────────────────────────────────────
    component InfoRow: Column {
        property string icon: ""
        property string sym: ""
        property string label: ""
        property string value: ""
        spacing: 2

        Row {
            spacing: 5
            LucidIcon {
                visible: sym !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: sym
                size: 12
                color: Theme.accentSolid
            }
            Text {
                visible: sym === "" && icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: icon
                color: Theme.accentSolid
                font.family: Theme.iconFont
                font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: label
                color: Theme.textFaint
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.7
            }
        }
        Text {
            text: value
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.bold: true
            elide: Text.ElideRight
            width: 480
        }
    }

    // Card-wrapped live telemetry sparkline
    component HardwareGraph: Rectangle {
        id: block
        property string label: ""
        property string valueText: ""
        property var badges: []
        property var history: []
        property var history2: []
        property real maxValue: 100
        property bool dual: false

        width: parent.width
        height: 118
        radius: 16
        color: Theme.alpha(Theme.bgCard, 0.72)
        border.width: 1
        border.color: Theme.alpha(Theme.text, 0.08)

        onHistoryChanged: if (page.visible) graphCanvas.requestPaint()
        onHistory2Changed: if (page.visible) graphCanvas.requestPaint()

        Connections {
            target: page
            function onVisibleChanged() {
                if (page.visible) graphCanvas.requestPaint()
            }
        }

        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Item {
                id: header
                width: parent.width
                height: 22

                Text {
                    id: labelText
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: block.label
                    color: Theme.textFaint
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                Text {
                    id: infoText
                    anchors.left: labelText.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, Math.min(implicitWidth,
                        header.width - labelText.implicitWidth - badgeRow.implicitWidth - 24))
                    horizontalAlignment: Text.AlignLeft
                    text: block.valueText
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Row {
                    id: badgeRow
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Repeater {
                        model: block.badges
                        Rectangle {
                            height: 22
                            width: bdgTxt.implicitWidth + 14
                            radius: 11
                            color: Theme.alpha(Theme.accentSolid, 0.14)
                            Text {
                                id: bdgTxt
                                anchors.centerIn: parent
                                text: modelData
                                color: Theme.accentSolid
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 58
                radius: 3
                color: Theme.alpha(Theme._bgBase, 0.55)
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.07)

                Canvas {
                    id: graphCanvas
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    anchors.topMargin: 6
                    anchors.bottomMargin: 6
                    onPaint: {
                        if (block.dual) page.drawMirror(getContext("2d"), block.history, block.history2, block.maxValue)
                        else page.drawGraph(getContext("2d"), block.history)
                    }
                    onWidthChanged: requestPaint()
                }
            }
        }
    }

    // ── Data sources ──────────────────────────────────────────
    // What this page shows is polled by SystemStats, only while the page is visible.
    StatsSubscription {
        active: page.visible
        fast: true      // live graphs: CPU / network every second
        keys: ["cpu", "mem", "gpu", "temp", "net", "info"]
    }

    FileView {
        path: "/etc/os-release"
        onLoaded: {
            var m = text().match(/^PRETTY_NAME="?([^"\n]*)"?/m)
            page.os = m ? m[1] : "Linux"
        }
    }
    FileView {
        id: upInfo
        path: "/proc/uptime"
        onLoaded: page.uptime = page.formatUptime(text())
    }

    // ── Avatar processes ──────────────────────────────────────
    Process {
        id: pPicker
        command: ["sh", "-c",
            "if command -v zenity >/dev/null; then " +
            "  zenity --file-selection --title='Choose a picture' " +
            "    --file-filter='Images | *.png *.jpg *.jpeg *.webp *.gif *.bmp *.svg' 2>/dev/null; " +
            "elif command -v kdialog >/dev/null; then " +
            "  kdialog --getopenfilename \"$HOME\" 'image/*' 2>/dev/null; " +
            "elif command -v yad >/dev/null; then " +
            "  yad --file --title='Choose a picture' 2>/dev/null; " +
            "fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                var src = text.trim()
                if (!src) return
                pCopy.command = ["sh", "-c",
                    "mkdir -p \"$(dirname \"$2\")\" && cp -f -- \"$1\" \"$2\"",
                    "sh", src, page.customAvatar]
                pCopy.running = true
            }
        }
    }
Process {
    id: pCopy
    onExited: { page.reloadAvatar(); page.syncFastfetchLogo(true) }
}
Process {
    id: pReset
    command: ["rm", "-f", "--", page.customAvatar]
    onExited: { page.reloadAvatar(); page.syncFastfetchLogo(true) }
}
Component.onCompleted: { reloadAvatar(); syncFastfetchLogo(false) }
Process {
    id: pSync
    property string mode: "auto"
    command: ["sh", "-c",
        "mkdir -p \"$(dirname \"$2\")\"; " +
        "if [ ! -f \"$1\" ]; then rm -f -- \"$2\"; exit 0; fi; " +
        "src=\"$1\"; " +
        "if [ \"$3\" != force ] && [ -f \"$2\" ] && [ \"$2\" -nt \"$src\" ]; then exit 0; fi; " +
        "if command -v magick >/dev/null; then IM=magick; " +
        "elif command -v convert >/dev/null; then IM=convert; " +
        "else cp -f -- \"$src\" \"$2\"; exit 0; fi; " +
        "mask=$(mktemp --suffix=.png); " +
        "nice -n 19 $IM -limit thread 1 -size 400x400 xc:none -fill white -draw 'circle 200,200 200,0' \"$mask\"; " +
        "nice -n 19 $IM -limit thread 1 \"$src\" -coalesce -resize 400x400^ -gravity center -extent 400x400 " +
        "null: \"$mask\" -gravity center -compose DstIn -layers composite " +
        "\"$2.tmp.gif\" && mv -f \"$2.tmp.gif\" \"$2\"; " +
        "rm -f \"$mask\" \"$2.tmp.gif\"",
        "sh", page.customAvatar, page.fastfetchLogo, mode]
}
    // ── Timers (paused while the page is hidden) ──────────────
    Timer {
        interval: 1000
        running: page.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: page.updateClock()
    }
    Timer {
        interval: 10000
        running: page.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: upInfo.reload()
    }

    // ── UI ────────────────────────────────────────────────────
    Flickable {
        id: scrollArea
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: contentColumn.implicitHeight + 20
        boundsBehavior: Flickable.StopAtBounds

        SmoothWheel {
            enabled: !avatarHover.hovered
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            implicitWidth: 5
            background: Rectangle { color: "transparent" }
            contentItem: Rectangle {
                implicitWidth: 3
                radius: 2
                color: Theme.alpha(Theme.text, 0.18)
            }
        }

        Column {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: 10
            spacing: 12

            SHeader {
                title: "SYSTEM"
                subtitle: "Host session info, avatar, and live CPU / GPU / RAM / Network telemetry"

                Rectangle {
                    height: 30
                    width: clkTxt.implicitWidth + 22
                    radius: 15
                    color: Theme.alpha(Theme.text, 0.06)
                    border.width: 1
                    border.color: Theme.alpha(Theme.text, 0.09)
                    Text {
                        id: clkTxt
                        anchors.centerIn: parent
                        text: page.currentTime
                        color: Theme.accentSolid
                        font.family: Theme.monoFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 160
                radius: 16
                color: Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.08)

                Row {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 22

                    Item {
                        id: avatarBox
                        width: 128
                        height: 128
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.centerIn: parent
                            width: 126
                            height: 126
                            radius: 63
                            color: "transparent"
                            border.width: 2
                            border.color: Theme.alpha(Theme.accentSolid, 0.55)
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: 120
                            height: 120
                            radius: 60
                            color: Theme.bgCard
                            visible: avatar.status !== Image.Ready

                            Text {
                                anchors.centerIn: parent
                                text: (Quickshell.env("USER") || "U").slice(0, 1).toUpperCase()
                                font.family: Theme.fontFamily
                                font.pixelSize: 44
                                font.weight: Font.Bold
                                color: Theme.accentSolid
                                opacity: page.avatarOpacity
                            }
                        }

                        AnimatedImage {
                            id: avatar
                            playing: page.visible
                            anchors.centerIn: parent
                            width: 120
                            height: 120
                            sourceSize: Qt.size(240, 240)
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            mipmap: true
                            asynchronous: true
                            cache: true
                            visible: false
                        }

                        Item {
                            id: avatarMask
                            anchors.fill: avatar
                            layer.enabled: true
                            visible: false
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                            }
                        }

                        MultiEffect {
                            anchors.fill: avatar
                            visible: avatar.status === Image.Ready
                            source: avatar
                            maskEnabled: true
                            maskSource: avatarMask
                            opacity: page.avatarOpacity
                        }

                        Rectangle {
                            id: changeBtn
                            anchors { right: parent.right; bottom: parent.bottom; margins: 2 }
                            width: 24; height: 24; radius: 12
                            color: Theme._bgBase
                            border.width: 1
                            border.color: btnArea.containsMouse ? Theme.accentSolid : Theme.borderAccent
                            opacity: btnArea.containsMouse ? 1.0 : (hoverArea.containsMouse ? 0.9 : 0.25)
                            Behavior on opacity { NumberAnimation { duration: 140 } }

                            LucidIcon {
                                anchors.centerIn: parent
                                name: "edit"
                                color: btnArea.containsMouse ? Theme.accentSolid : Theme.textDim
                                size: 13
                            }

                            MouseArea {
                                id: btnArea
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: function(mouse) {
                                    if (mouse.button === Qt.RightButton) page.resetAvatar()
                                    else page.pickAvatar()
                                }
                            }
                        }
                        MouseArea {
                            id: hoverArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            z: -1
                        }
                        HoverHandler { id: avatarHover }
                        WheelHandler {
                            enabled: avatarHover.hovered
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: function(event) {
                                page.setAvatarOpacity(page.avatarOpacity + event.angleDelta.y / 120 * 0.05)
                                event.accepted = true
                            }
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        InfoRow { sym: "computer"; label: "OS"; value: page.os }
                        InfoRow { sym: "window"; label: "WM"; value: page.wm }
                        InfoRow { sym: "schedule"; label: "UPTIME"; value: page.uptime }
                    }
                }
            }

            // ── Online & Privacy Controls ──
            Rectangle {
                width: parent.width
                height: privCol.implicitHeight + 34
                radius: 16
                color: Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.08)

                Column {
                    id: privCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 17
                    spacing: 13

                    Row {
                        spacing: 7
                        LucidIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "shield"
                            size: 15
                            color: Theme.accentSolid
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Online & Privacy"
                            color: Theme.accentSolid
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }

                    // Toggle: Online Lyrics (lrclib.net / YouTube / SponsorBlock)
                    RowLayout {
                        width: parent.width
                        spacing: 14

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Online Lyrics Lookup"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: "Sends current track title/artist to lrclib.net (and YouTube / sponsor.ajay.app for MV intro offset)"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        SSwitch {
                            checked: page.onlineLyrics
                            interactive: true
                            onToggled: v => page.setOnlineLyrics(v)
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.alpha(Theme.text, 0.08)
                    }

                    // Toggle: Online Weather Lookup (Open-Meteo + optional HTTPS ipwho.is)
                    RowLayout {
                        width: parent.width
                        spacing: 14

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Online Weather Lookup"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: "Fetches forecast over HTTPS from api.open-meteo.com (disable for 100% offline weather)"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        SSwitch {
                            checked: page.onlineWeather
                            interactive: true
                            onToggled: v => page.setOnlineWeather(v)
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.alpha(Theme.text, 0.08)
                    }

                    // Weather City (manual city disables HTTPS ipwho.is IP lookup)
                    RowLayout {
                        width: parent.width
                        spacing: 10
                        enabled: page.onlineWeather
                        opacity: page.onlineWeather ? 1.0 : 0.45

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Weather City (Disables IP Lookup)"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: page.weatherCity === ""
                                    ? "Blank = auto-detect location over HTTPS via ipwho.is · Set a city (e.g. Hanoi) to query Open-Meteo directly"
                                    : ("Manual city active (" + page.weatherCity + ") · IP geolocation disabled")
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 192
                            Layout.preferredHeight: 34
                            radius: 12
                            color: Theme.alpha(Theme._bgBase, 0.78)
                            border.width: 1
                            border.color: cityInput.activeFocus ? Theme.alpha(Theme.accentSolid, 0.75) : Theme.alpha(Theme.text, 0.11)

                            TextInput {
                                id: cityInput
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 9
                                verticalAlignment: Text.AlignVCenter
                                clip: true
                                color: Theme.text
                                selectionColor: Theme.alpha(Theme.accentSolid, 0.32)
                                selectedTextColor: Theme.text
                                font.family: page.mono
                                font.pixelSize: 11
                                selectByMouse: true
                                text: page.weatherCity
                                onAccepted: page.saveWeatherCity(text)
                                Keys.onEscapePressed: {
                                    text = page.weatherCity
                                    focus = false
                                    page.searchFocusReleased()
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Auto (IP) / e.g. Hanoi"
                                    font: parent.font
                                    color: Theme.textFaint
                                    visible: parent.text === "" && !parent.activeFocus
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 72
                            Layout.preferredHeight: 34
                            radius: 12
                            color: page.citySavedFlash
                                ? Theme.alpha(Theme.ok, 0.20)
                                : Theme.alpha(Theme.accentSolid, saveCityMa.containsMouse ? 0.24 : 0.14)
                            border.width: 1
                            border.color: page.citySavedFlash ? Theme.ok : Theme.alpha(Theme.accentSolid, 0.40)

                            Text {
                                anchors.centerIn: parent
                                text: page.citySavedFlash ? "Saved" : "Apply"
                                color: page.citySavedFlash ? Theme.ok : Theme.accentSolid
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: saveCityMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.saveWeatherCity(cityInput.text)
                            }
                        }
                    }
                }
            }
            HardwareGraph {
                label: "CPU"
                valueText: SystemStats.cpuName
                badges: [page.tempText(SystemStats.cpuTemp), Math.round(SystemStats.cpuUsage) + "%"]
                history: SystemStats.cpuHistory
            }
            HardwareGraph {
                label: "GPU"
                valueText: SystemStats.gpuName
                badges: {
                    var t = page.tempText(SystemStats.gpuTemp)
                    var out = []
                    if (t && t !== "—" && t !== "-") out.push(t)
                    out.push(SystemStats.gpuHasUsage ? Math.round(SystemStats.gpuUsage) + "%" : "N/A")
                    return out
                }
                history: SystemStats.gpuHistory
            }
            HardwareGraph {
                label: "MEMORY"
                valueText: page.memoryText
                badges: (SystemStats.ramSpeed && SystemStats.ramSpeed !== "Unknown")
                    ? [SystemStats.ramSpeed, Math.round(SystemStats.memPercent) + "%"]
                    : [Math.round(SystemStats.memPercent) + "%"]
                history: SystemStats.memHistory
            }
            HardwareGraph {
                label: "NETWORK"
                valueText: "↓ " + page.formatBytes(SystemStats.netTotalDown) + "   ↑ " + page.formatBytes(SystemStats.netTotalUp)
                badges: ["↓ " + page.formatRate(SystemStats.netDown), "↑ " + page.formatRate(SystemStats.netUp)]
                dual: true
                history: SystemStats.netDownHistory
                history2: SystemStats.netUpHistory
                maxValue: page.netScale
            }
        }
    }
}