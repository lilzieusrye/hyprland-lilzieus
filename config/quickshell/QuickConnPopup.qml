// ~/.config/quickshell/QuickConnPopup.qml
// Hover-triggered dropdown popup for Wi-Fi and Bluetooth connections anchored under Bar icons.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import "icons"

Scope {
    id: root

    // ── Anchor & visibility state ────────────────────────────────────────────
    property bool panelOpen: false
    property string mode: "wifi"          // "wifi" | "bt"
    property bool triggerHovered: false
    property bool panelHovered: false
    property string anchorPos: "top"
    property real anchorAlong: -1
    property int anchorEdge: 38
    property var targetScreen: Quickshell.screens[0]

    // ── Wi-Fi state ──────────────────────────────────────────────────────────
    property bool wifiEnabled: true
    property var networks: []
    property var savedProfiles: []
    property string ethName: ""
    property string pendingSsid: ""
    property string statusMsg: ""
    property bool scanningWifi: false
    property double lastRescanMs: 0

    // ── Bluetooth state (reactive via Quickshell.Bluetooth + BluetoothState) ─
    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter
    readonly property bool btPowered: btAdapter ? btAdapter.enabled : false
    readonly property bool btScanning: btAdapter ? btAdapter.discovering : false
    readonly property var btDevices: {
        const raw = BluetoothState.deviceList()
        if (!raw || raw.length === 0) return []
        const list = raw.slice()
        list.sort((a, b) => {
            const rank = d => {
                if (!d) return 9
                if (d.state === BluetoothDeviceState.Connected) return 0
                if (d.state === BluetoothDeviceState.Connecting) return 1
                if (d.paired) return 2
                return 3
            }
            const ra = rank(a), rb = rank(b)
            if (ra !== rb) return ra - rb
            const na = String(a.name || a.deviceName || a.address || "").toLowerCase()
            const nb = String(b.name || b.deviceName || b.address || "").toLowerCase()
            return na < nb ? -1 : (na > nb ? 1 : 0)
        })
        return list
    }

    // ── Lifecycle ────────────────────────────────────────────────────────────
    PopupLifecycle {
        id: life
        showing: root.panelOpen
        keepAliveMs: 45000
    }
    readonly property bool mounted: life.mounted

    function hoverEnter(which, screenName, pos, along, edge) {
        const scr = Quickshell.screens.find(s => s.name === screenName)
        if (scr) targetScreen = scr
        anchorPos = pos || "top"
        anchorAlong = along
        anchorEdge = edge >= 0 ? edge : 38
        triggerHovered = true
        closeTimer.stop()
        if (mode !== which) {
            pendingSsid = ""
            statusMsg = ""
            mode = which
        }
        if (!panelOpen) panelOpen = true
        if (mode === "wifi") {
            refreshWifi(false)
        } else if (mode === "bt" && btAdapter && btPowered && btDevices.length === 0 && !btAdapter.discovering) {
            btAdapter.discovering = true
            btAutoStopScan.restart()
        }
    }

    function hoverLeave() {
        triggerHovered = false
        scheduleClose()
    }

    function closePanel() {
        panelOpen = false
        pendingSsid = ""
        statusMsg = ""
        if (btAdapter && btAdapter.discovering) btAdapter.discovering = false
    }

    function scheduleClose() {
        if (panelOpen && pendingSsid === "" && !triggerHovered && !panelHovered)
            closeTimer.restart()
        else
            closeTimer.stop()
    }

    onPanelHoveredChanged: scheduleClose()
    onPendingSsidChanged: scheduleClose()
    onPanelOpenChanged: {
        if (!panelOpen) {
            closeTimer.stop()
            pendingSsid = ""
            if (btAdapter && btAdapter.discovering) btAdapter.discovering = false
        }
    }

    Timer {
        id: closeTimer
        interval: 260
        onTriggered: {
            if (root.panelOpen && root.pendingSsid === "" && !root.triggerHovered && !root.panelHovered)
                root.closePanel()
        }
    }

    Timer {
        id: statusClear
        interval: 4500
        onTriggered: root.statusMsg = ""
    }

    function setStatus(msg) {
        statusMsg = msg
        if (msg !== "") statusClear.restart()
    }

    // ── Wi-Fi helpers & processes ────────────────────────────────────────────
    function splitTerse(line) {
        const fields = []
        let cur = "", esc = false
        for (let i = 0; i < line.length; i++) {
            const ch = line[i]
            if (esc) { cur += ch; esc = false }
            else if (ch === "\\") { esc = true }
            else if (ch === ":") { fields.push(cur); cur = "" }
            else { cur += ch }
        }
        fields.push(cur)
        return fields
    }

    function signalIcon(sig) {
        if (sig >= 75) return "wifi"
        if (sig >= 50) return "network_wifi_3_bar"
        if (sig >= 25) return "network_wifi_2_bar"
        return "network_wifi_1_bar"
    }

    function btDeviceIcon(dev) {
        const hint = ((dev && dev.icon ? dev.icon : "") + " " + (dev && dev.name ? dev.name : "")).toLowerCase()
        if (/headphone|headset|earbud|airpod|buds|audio-head/.test(hint)) return "headphones"
        if (/speaker|soundbar|audio-card/.test(hint)) return "speaker"
        if (/keyboard/.test(hint)) return "keyboard"
        if (/mouse|trackpad/.test(hint)) return "mouse"
        if (/gamepad|joystick|controller|dualsense|xbox/.test(hint)) return "gamepad"
        if (/phone|iphone|pixel|galaxy|android/.test(hint)) return "smartphone"
        return (dev && dev.state === BluetoothDeviceState.Connected) ? "bluetooth_connected" : "bluetooth"
    }

    function isSaved(ssid) {
        return savedProfiles.indexOf(ssid) !== -1
    }

    function refreshWifi(rescan) {
        if (!pRadio.running) pRadio.running = true
        if (!pSaved.running) pSaved.running = true
        if (!pEth.running) pEth.running = true
        if (rescan) {
            if (!pRescan.running) {
                scanningWifi = true
                pRescan.running = true
            }
        } else {
            if (!pWifiList.running) pWifiList.running = true
        }
    }

    function toggleWifi() {
        const next = !wifiEnabled
        wifiEnabled = next
        pRadioSet.command = ["nmcli", "radio", "wifi", next ? "on" : "off"]
        pRadioSet.running = true
    }

    function connectWifi(net, pwd) {
        if (pWifiAct.running) return
        pendingSsid = ""
        if (net.connected) {
            setStatus("Đang ngắt " + net.ssid + "...")
            pWifiAct.ssid = net.ssid
            pWifiAct.action = "disconnect"
            pWifiAct.command = [
                "sh", "-c",
                "dev=$(nmcli -t -f DEVICE,TYPE,STATE device | awk -F: '$2==\"wifi\" && $3==\"connected\"{print $1; exit}'); [ -n \"$dev\" ] && nmcli device disconnect \"$dev\""
            ]
            pWifiAct.running = true
            return
        }
        if (pwd !== undefined && pwd !== null) {
            setStatus("Đang kết nối " + net.ssid + "...")
            pWifiAct.ssid = net.ssid
            pWifiAct.action = "password"
            pWifiAct.command = ["nmcli", "--wait", "20", "device", "wifi", "connect", net.ssid, "password", pwd]
            pWifiAct.running = true
            return
        }
        if (!net.secured) {
            setStatus("Đang kết nối " + net.ssid + "...")
            pWifiAct.ssid = net.ssid
            pWifiAct.action = "open"
            pWifiAct.command = ["nmcli", "--wait", "20", "device", "wifi", "connect", net.ssid]
            pWifiAct.running = true
            return
        }
        if (isSaved(net.ssid)) {
            setStatus("Đang kết nối " + net.ssid + "...")
            pWifiAct.ssid = net.ssid
            pWifiAct.action = "saved"
            pWifiAct.command = ["nmcli", "--wait", "20", "device", "wifi", "connect", net.ssid]
            pWifiAct.running = true
            return
        }
        // New secured network -> prompt password inline
        pendingSsid = net.ssid
        statusMsg = ""
    }

    function toggleBtDevice(dev) {
        if (!dev) return
        BluetoothState.connectDevice(dev)
    }

    Connections {
        target: BluetoothState
        function onDeviceStatusChanged(address, kind, message) {
            if (root.panelOpen && root.mode === "bt")
                root.setStatus(message)
        }
    }

    Timer {
        id: btAutoStopScan
        interval: 15000
        onTriggered: {
            if (root.btAdapter && root.btAdapter.discovering)
                root.btAdapter.discovering = false
        }
    }

    Process {
        id: pRadio
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled"
                if (!root.wifiEnabled) root.networks = []
            }
        }
    }

    Process {
        id: pRadioSet
        onExited: {
            pRadio.running = true
            if (root.wifiEnabled) refreshTimer.restart()
            else root.networks = []
        }
    }

    Timer {
        id: refreshTimer
        interval: 900
        onTriggered: if (root.panelOpen && root.mode === "wifi") root.refreshWifi(false)
    }

    Process {
        id: pEth
        command: ["nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "device"]
        stdout: StdioCollector {
            onStreamFinished: {
                let eth = ""
                const lines = text.trim().split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const f = root.splitTerse(lines[i].trim())
                    if (f.length >= 3 && f[0] === "ethernet" && f[1] === "connected") {
                        eth = f[2] || "Ethernet"
                        break
                    }
                }
                root.ethName = eth
            }
        }
    }

    Process {
        id: pSaved
        command: [
            "sh", "-c",
            "nmcli -t -f UUID,TYPE connection show | grep ':802-11-wireless$' | cut -d: -f1 | "
            + "while read -r u; do nmcli -g 802-11-wireless.ssid connection show uuid \"$u\"; done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                const lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const s = lines[i].trim().replace(/\\:/g, ":")
                    if (s) out.push(s)
                }
                root.savedProfiles = out
            }
        }
    }

    Process {
        id: pWifiList
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "no"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                const seen = {}
                const lines = text.trim().split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim()
                    if (!line) continue
                    const f = root.splitTerse(line)
                    if (f.length < 4 || !f[1]) continue
                    const sig = parseInt(f[2]) || 0
                    const entry = {
                        ssid: f[1],
                        signal: sig,
                        secured: f[3] !== "" && f[3] !== "--",
                        connected: f[0] === "*"
                    }
                    if (seen[entry.ssid] !== undefined) {
                        const prev = out[seen[entry.ssid]]
                        if (entry.connected || (!prev.connected && entry.signal > prev.signal))
                            out[seen[entry.ssid]] = entry
                        continue
                    }
                    seen[entry.ssid] = out.length
                    out.push(entry)
                }
                out.sort((a, b) => {
                    if (a.connected !== b.connected) return a.connected ? -1 : 1
                    const sa = root.isSaved(a.ssid), sb = root.isSaved(b.ssid)
                    if (sa !== sb) return sa ? -1 : 1
                    return b.signal - a.signal
                })
                root.networks = out
                // If NM cache only has 0-1 APs, trigger one background rescan (20s cooldown)
                if (root.panelOpen && root.mode === "wifi" && root.wifiEnabled
                    && out.length <= 1 && !pRescan.running && (Date.now() - root.lastRescanMs) > 20000) {
                    root.lastRescanMs = Date.now()
                    root.scanningWifi = true
                    pRescan.running = true
                }
            }
        }
    }

    Process {
        id: pRescan
        command: ["nmcli", "device", "wifi", "rescan"]
        onExited: {
            root.scanningWifi = false
            if (!pWifiList.running) pWifiList.running = true
        }
    }

    Process {
        id: pWifiAct
        property string ssid: ""
        property string action: ""
        onExited: code => {
            if (code !== 0 && (action === "saved" || action === "password")) {
                root.pendingSsid = ssid
            } else if (code === 0) {
                root.setStatus(action === "disconnect" ? "Đã ngắt kết nối" : ("Đã kết nối " + ssid))
            }
            if (root.wifiEnabled) root.refreshWifi(false)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const m = text.trim().replace(/^Error:\s*/, "")
                if (m) root.setStatus(m)
            }
        }
    }

    // ── IPC for quick manual testing ─────────────────────────────────────────
    IpcHandler {
        target: "conn"
        function open(which: string): void {
            const mon = Hyprland.focusedMonitor
            const scr = mon ? Quickshell.screens.find(s => s.name === mon.name) : Quickshell.screens[0]
            if (scr) root.targetScreen = scr
            root.mode = (which === "bt" || which === "bluetooth") ? "bt" : "wifi"
            root.anchorPos = "top"
            root.anchorAlong = (root.targetScreen ? root.targetScreen.width : 1920) - 210
            root.anchorEdge = 38
            root.triggerHovered = true
            root.panelOpen = true
            if (root.mode === "wifi") root.refreshWifi(false)
        }
        function close(): void { root.closePanel() }
    }

    // ── Layer-shell dropdown window ──────────────────────────────────────────
    LazyLoader {
        active: root.mounted

        PanelWindow {
            id: win
            screen: root.targetScreen

            Binding { target: life; property: "sized"; value: win.width > 0 && win.height > 0 }
            Binding { target: life; property: "contentReady"; value: win.width > 0 && cardCol.implicitHeight > 0 }
            Binding { target: life; property: "frameWindow"; value: panelClip.Window.window }

            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "conn-popup"
            WlrLayershell.keyboardFocus: (root.panelOpen && root.pendingSsid !== "")
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            mask: Region {
                id: inputMask
                item: root.panelOpen ? inputRect : null
            }

            function refreshMask() { Qt.callLater(() => inputMask.changed()) }
            Connections {
                target: root
                function onPanelOpenChanged() { win.refreshMask() }
                function onModeChanged() { win.refreshMask() }
            }
            Component.onDestruction: root.panelHovered = false
            Binding { target: root; property: "panelHovered"; value: panelClip.hovered || bridgeHover.hovered }

            // Hover bridge between bar icon and popup card
            Item {
                id: inputRect
                readonly property int bridgeTop: root.anchorPos === "bottom" ? 0 : 14
                readonly property int bridgeBot: root.anchorPos === "bottom" ? 14 : 0
                x: Math.round(panelClip.x)
                y: Math.max(0, Math.round(panelClip.y) - bridgeTop)
                width: Math.round(panelClip.width)
                height: Math.round(panelClip.height) + bridgeTop + bridgeBot
                onXChanged: win.refreshMask()
                onYChanged: win.refreshMask()
                onWidthChanged: win.refreshMask()
                onHeightChanged: win.refreshMask()

                HoverHandler {
                    id: bridgeHover
                    enabled: root.panelOpen
                }
            }

            PerspectivePanel {
                id: panelClip
                tiltStrength: 2
                readonly property int popW: 320
                readonly property int maxH: Math.min(410, Math.max(220, (win.height > 0 ? win.height : 1080) - root.anchorEdge - 24))
                readonly property int fullH: Math.max(110, Math.min(cardCol.implicitHeight + 24, maxH))
                readonly property real along: root.anchorAlong >= 0 ? root.anchorAlong : ((win.width > 0 ? win.width : 1920) - 200)

                width: popW
                height: fullH
                x: Math.round(Math.max(10, Math.min((win.width > 0 ? win.width : 1920) - popW - 10, along - popW / 2)))
                y: Math.round(root.anchorPos === "bottom"
                    ? (win.height > 0 ? win.height : 1080) - root.anchorEdge - 4 - fullH
                    : root.anchorEdge + 4)

                open: life.opened && root.panelOpen
                cacheContent: false
                prewarm: win.width > 0 && win.height > 0 && !life.opened
                islandMode: true
                originYRatio: root.anchorPos === "bottom" ? 1.0 : 0.0
                closedScaleX: 0.72
                closedScaleY: 0.16
                closedOffsetY: root.anchorPos === "bottom" ? 10 : -10
                fadeDuration: 150
                popDuration: 220
                tiltDuration: 260
                popEasing: Easing.OutCubic

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.88)
                    border.width: 1
                    border.color: Theme.alpha(Theme.accentSolid, 0.55)
                    clip: true

                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

                    Column {
                        id: cardCol
                        x: 12
                        y: 12
                        width: parent.width - 24
                        spacing: 8

                        // ── Header ───────────────────────────────────────────
                        RowLayout {
                            width: parent.width
                            spacing: 8

                            LucidIcon {
                                name: root.mode === "wifi"
                                    ? (root.wifiEnabled ? "wifi" : "wifi_off")
                                    : (root.btPowered ? "bluetooth" : "bluetooth_disabled")
                                size: 18
                                color: (root.mode === "wifi" ? root.wifiEnabled : root.btPowered)
                                    ? Theme.accentSolid : Theme.textFaint
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.mode === "wifi" ? "Wi-Fi" : "Bluetooth"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                            }

                            // Scan / Refresh button
                            Rectangle {
                                width: 26; height: 26; radius: 7
                                visible: root.mode === "wifi" ? root.wifiEnabled : root.btPowered
                                color: scanMa.containsMouse
                                    ? Theme.alpha(Theme.accentSolid, 0.20)
                                    : ((root.mode === "bt" && root.btScanning) || (root.mode === "wifi" && root.scanningWifi)
                                        ? Theme.alpha(Theme.accentSolid, 0.14) : "transparent")
                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: root.mode === "bt" && root.btScanning ? "bluetooth_searching" : "refresh"
                                    size: 15
                                    color: ((root.mode === "bt" && root.btScanning) || (root.mode === "wifi" && root.scanningWifi) || scanMa.containsMouse)
                                        ? Theme.accentSolid : Theme.textDim
                                }
                                MouseArea {
                                    id: scanMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.mode === "wifi") {
                                            root.refreshWifi(true)
                                        } else if (root.btAdapter && root.btPowered) {
                                            root.btAdapter.discovering = !root.btAdapter.discovering
                                        }
                                    }
                                }
                            }

                            // Settings shortcut
                            Rectangle {
                                width: 26; height: 26; radius: 7
                                color: setMa.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                                LucidIcon {
                                    anchors.centerIn: parent; name: "settings"; size: 15
                                    color: setMa.containsMouse ? Theme.text : Theme.textDim
                                }
                                MouseArea {
                                    id: setMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const pg = root.mode === "wifi" ? "network" : "bluetooth"
                                        root.closePanel()
                                        Quickshell.execDetached(["qs", "ipc", "call", "settings", pg])
                                    }
                                }
                            }

                            // Power toggle pill
                            Rectangle {
                                readonly property bool isOn: root.mode === "wifi" ? root.wifiEnabled : root.btPowered
                                width: 38; height: 20; radius: 10
                                color: isOn ? Theme.alpha(Theme.accentSolid, 0.85) : Theme.alpha(Theme.text, 0.18)
                                Behavior on color { ColorAnimation { duration: 130 } }

                                Rectangle {
                                    width: 14; height: 14; radius: 7
                                    y: 3
                                    x: parent.isOn ? 21 : 3
                                    color: "#ffffff"
                                    Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.mode === "wifi") root.toggleWifi()
                                        else BluetoothState.togglePower()
                                    }
                                }
                            }
                        }

                        // Subtle divider
                        Rectangle { width: parent.width; height: 1; color: Theme.alpha(Theme.text, 0.10) }

                        // Inline status / error message
                        Text {
                            visible: root.statusMsg !== ""
                            width: parent.width
                            text: root.statusMsg
                            color: Theme.accentSolid
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }

                        // Inline Wi-Fi password input (when clicking a new secured SSID)
                        Rectangle {
                            visible: root.mode === "wifi" && root.pendingSsid !== ""
                            width: parent.width
                            height: pwdCol.implicitHeight + 14
                            radius: 10
                            color: Theme.alpha(Theme.accentSolid, 0.10)
                            border.width: 1
                            border.color: Theme.alpha(Theme.accentSolid, 0.45)

                            Column {
                                id: pwdCol
                                x: 8; y: 7
                                width: parent.width - 16
                                spacing: 6

                                Text {
                                    width: parent.width
                                    text: "Mật khẩu cho " + root.pendingSsid
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                RowLayout {
                                    width: parent.width
                                    spacing: 6
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 28
                                        radius: 7
                                        color: Theme.alpha(Theme.bg, 0.75)
                                        border.width: 1
                                        border.color: Theme.alpha(Theme.accentSolid, 0.45)
                                        TextInput {
                                            id: pwdInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 8; anchors.rightMargin: 8
                                            verticalAlignment: TextInput.AlignVCenter
                                            echoMode: TextInput.Password
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            clip: true
                                            onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                                            Keys.onEscapePressed: root.pendingSsid = ""
                                            Keys.onReturnPressed: {
                                                if (text.length > 0) root.connectWifi({ ssid: root.pendingSsid, secured: true, connected: false }, text)
                                            }
                                        }
                                    }
                                    Rectangle {
                                        width: 52; height: 28; radius: 7
                                        color: Theme.alpha(Theme.accentSolid, goMa.containsMouse ? 0.36 : 0.24)
                                        Text {
                                            anchors.centerIn: parent; text: "Vào"
                                            color: Theme.accentSolid; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                        }
                                        MouseArea {
                                            id: goMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: if (pwdInput.text.length > 0) root.connectWifi({ ssid: root.pendingSsid, secured: true, connected: false }, pwdInput.text)
                                        }
                                    }
                                    Rectangle {
                                        width: 26; height: 28; radius: 7
                                        color: Theme.alpha(Theme.text, cancelMa.containsMouse ? 0.14 : 0.06)
                                        LucidIcon { anchors.centerIn: parent; name: "close"; size: 13; color: Theme.textDim }
                                        MouseArea {
                                            id: cancelMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.pendingSsid = ""
                                        }
                                    }
                                }
                            }
                        }

                        // Ethernet badge (when plugged in, inside Wi-Fi popup)
                        Rectangle {
                            visible: root.mode === "wifi" && root.ethName !== ""
                            width: parent.width
                            height: 36
                            radius: 9
                            color: Theme.alpha(Theme.accentSolid, 0.12)
                            border.width: 1
                            border.color: Theme.alpha(Theme.accentSolid, 0.35)
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                LucidIcon { name: "lan"; size: 16; color: Theme.accentSolid }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Ethernet · " + root.ethName
                                    color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: "CONNECTED"; color: Theme.accentSolid; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                }
                            }
                        }

                        // ── WI-FI LIST ───────────────────────────────────────
                        Item {
                            visible: root.mode === "wifi"
                            width: parent.width
                            height: root.wifiEnabled
                                ? (root.networks.length > 0 ? Math.min(280, root.networks.length * 46) : 56)
                                : 56

                            Text {
                                anchors.centerIn: parent
                                visible: !root.wifiEnabled || root.networks.length === 0
                                text: !root.wifiEnabled
                                    ? "Wi-Fi đang tắt"
                                    : (root.scanningWifi ? "Đang quét mạng Wi-Fi..." : "Chưa thấy mạng Wi-Fi nào")
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }

                            ListView {
                                visible: root.wifiEnabled && root.networks.length > 0
                                anchors.fill: parent
                                spacing: 4
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: root.networks

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool saved: root.isSaved(modelData.ssid)
                                    width: ListView.view.width
                                    height: 42
                                    radius: 9
                                    color: modelData.connected
                                        ? Theme.alpha(Theme.accentSolid, 0.14)
                                        : (wMa.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.03))
                                    border.width: 1
                                    border.color: modelData.connected
                                        ? Theme.alpha(Theme.accentSolid, 0.45)
                                        : Theme.alpha(Theme.text, 0.06)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10; anchors.rightMargin: 8
                                        spacing: 8

                                        LucidIcon {
                                            name: root.signalIcon(modelData.signal)
                                            size: 16
                                            color: modelData.connected ? Theme.accentSolid : Theme.textDim
                                        }

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                width: parent.width
                                                text: modelData.ssid
                                                color: Theme.text
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.bold: modelData.connected
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: (modelData.connected ? "Đã kết nối" : (saved ? "Đã lưu" : (modelData.secured ? "Bảo mật" : "Mở")))
                                                    + " · " + modelData.signal + "%"
                                                color: modelData.connected ? Theme.accentSolid : Theme.textFaint
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        LucidIcon {
                                            visible: modelData.secured && !modelData.connected
                                            name: "lock"
                                            size: 12
                                            color: Theme.textFaint
                                        }

                                        Rectangle {
                                            height: 22
                                            width: actTxt.implicitWidth + 12
                                            radius: 6
                                            color: modelData.connected
                                                ? Theme.alpha(Theme.text, 0.10)
                                                : Theme.alpha(Theme.accentSolid, wMa.containsMouse ? 0.28 : 0.16)
                                            Text {
                                                id: actTxt
                                                anchors.centerIn: parent
                                                text: modelData.connected ? "Ngắt" : "Kết nối"
                                                color: modelData.connected ? Theme.textDim : Theme.accentSolid
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: wMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.connectWifi(modelData, null)
                                    }
                                }
                            }
                        }

                        // ── BLUETOOTH LIST ───────────────────────────────────
                        Item {
                            visible: root.mode === "bt"
                            width: parent.width
                            height: root.btPowered
                                ? (root.btDevices.length > 0 ? Math.min(280, root.btDevices.length * 46) : 56)
                                : 56

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 16
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                visible: !root.btAdapter || !root.btPowered || root.btDevices.length === 0
                                text: !root.btAdapter
                                    ? "Không tìm thấy Bluetooth adapter"
                                    : (!root.btPowered
                                        ? "Bluetooth đang tắt"
                                        : (root.btScanning ? "Đang tìm thiết bị..." : "Chưa có thiết bị nào (bấm nút quét ở trên)"))
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }

                            ListView {
                                visible: !!root.btAdapter && root.btPowered && root.btDevices.length > 0
                                anchors.fill: parent
                                spacing: 4
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: root.btDevices

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool isConn: modelData && modelData.state === BluetoothDeviceState.Connected
                                    readonly property bool isBusy: modelData && (modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting)
                                    readonly property string devName: modelData ? String(modelData.name || modelData.deviceName || modelData.address || "Device") : ""
                                    readonly property string subLine: {
                                        if (!modelData) return ""
                                        const parts = []
                                        if (modelData.pairing) parts.push("Đang ghép nối...")
                                        else if (isConn) parts.push("Đã kết nối")
                                        else if (modelData.state === BluetoothDeviceState.Connecting) parts.push("Đang kết nối...")
                                        else if (modelData.paired) parts.push("Đã ghép nối")
                                        else parts.push("Thiết bị mới")
                                        if (isConn && modelData.batteryAvailable)
                                            parts.push("Pin " + Math.round(modelData.battery * 100) + "%")
                                        return parts.join(" · ")
                                    }

                                    width: ListView.view.width
                                    height: 42
                                    radius: 9
                                    color: isConn
                                        ? Theme.alpha(Theme.accentSolid, 0.14)
                                        : (bMa.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.03))
                                    border.width: 1
                                    border.color: isConn
                                        ? Theme.alpha(Theme.accentSolid, 0.45)
                                        : Theme.alpha(Theme.text, 0.06)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10; anchors.rightMargin: 8
                                        spacing: 8

                                        LucidIcon {
                                            name: root.btDeviceIcon(modelData)
                                            size: 16
                                            color: isConn ? Theme.accentSolid : Theme.textDim
                                        }

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                width: parent.width
                                                text: devName
                                                color: Theme.text
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.bold: isConn
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: subLine
                                                color: isConn ? Theme.accentSolid : Theme.textFaint
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Rectangle {
                                            height: 22
                                            width: bActTxt.implicitWidth + 12
                                            radius: 6
                                            color: isConn
                                                ? Theme.alpha(Theme.text, 0.10)
                                                : Theme.alpha(Theme.accentSolid, bMa.containsMouse ? 0.28 : 0.16)
                                            Text {
                                                id: bActTxt
                                                anchors.centerIn: parent
                                                text: isBusy ? "..." : (isConn ? "Ngắt" : "Kết nối")
                                                color: isConn ? Theme.textDim : Theme.accentSolid
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: bMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleBtDevice(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
