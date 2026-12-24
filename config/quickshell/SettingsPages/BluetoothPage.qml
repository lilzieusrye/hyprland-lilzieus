import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "../"
import "../icons"

Item {
    id: page

    // ── Config ────────────────────────────────────────────────
    readonly property string mono: Theme.monoFont
    readonly property int rightMargin: 10

    // ── State ─────────────────────────────────────────────────
    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter ? adapter.enabled : false
    readonly property bool scanning: adapter ? adapter.discovering : false
    property string statusText: ""

    // Material Symbols names (LucidIcon)
    readonly property string icRefresh: "refresh"
    readonly property string icBluetooth: "bluetooth"
    readonly property string icBluetoothOff: "bluetooth_disabled"
    readonly property string icScan: "bluetooth_searching"

    function deviceIcon(dev) {
        const hint = ((dev && dev.icon ? dev.icon : "") + " " + (dev && dev.name ? dev.name : "")).toLowerCase()
        if (/headphone|headset|earbud|airpod|buds|audio-head/.test(hint)) return "headphones"
        if (/speaker|soundbar|audio-card/.test(hint)) return "speaker"
        if (/keyboard/.test(hint)) return "keyboard"
        if (/mouse|trackpad/.test(hint)) return "mouse"
        if (/gamepad|joystick|controller|dualsense|xbox/.test(hint)) return "gamepad"
        if (/phone|iphone|pixel|galaxy|android/.test(hint)) return "smartphone"
        return (dev && dev.state === BluetoothDeviceState.Connected) ? "bluetooth_connected" : "bluetooth"
    }

    // Power state (saved/restored/toggled) lives in BluetoothState so the
    // quick actions menu and this page share one code path.

    // ── Helpers ───────────────────────────────────────────────
    function setStatus(text) {
        page.statusText = text
        statusTimer.restart()
    }

    property bool _wantDiscover: false

    function setDiscovering(on) {
        if (!page.adapter)
            return
        if (on && !page.powered)
            return
        if (on && (page._wantDiscover || page.adapter.discovering))
            return
        if (!on && !page._wantDiscover && !page.adapter.discovering)
            return
        page._wantDiscover = on
        page.adapter.discovering = on
    }

    // Restart discovery: stop, then start again after a short pause.
    function rescan() {
        if (!page.adapter || !page.powered || rescanTimer.running)
            return
        page._wantDiscover = false
        page.adapter.discovering = false
        setStatus("Refreshing devices...")
        rescanTimer.restart()
    }

    function togglePower() {
        BluetoothState.togglePower()
    }

    function deviceAction(dev) {
        if (!dev) return
        var res = BluetoothState.connectDevice(dev)
        if (res === "busy") {
            var name = dev.name || dev.address || "device"
            setStatus(dev.pairing ? ("Pairing " + name + "...") : ("Connecting to " + name + "..."))
        }
    }

    Connections {
        target: BluetoothState
        function onDeviceStatusChanged(address, kind, message) {
            if (page.visible) page.setStatus(message)
        }
    }

    function removeDevice(dev) {
        if (!dev) return

        BluetoothState.markRemoved(dev)

        if (dev.state === BluetoothDeviceState.Connected ||
            dev.state === BluetoothDeviceState.Connecting ||
            dev.state === BluetoothDeviceState.Disconnecting) {
            dev.disconnect()
        }

        dev.forget()
    }

    function actionLabel(dev) {
        if (!dev) return ""
        if (dev.pairing) return "PAIRING..."

        switch (dev.state) {
        case BluetoothDeviceState.Connected:
            return "DISCONNECT"
        case BluetoothDeviceState.Connecting:
            return "CONNECTING..."
        case BluetoothDeviceState.Disconnecting:
            return "DISCONNECTING..."
        default:
            return "CONNECT"
        }
    }

    function deviceSubtitle(dev) {
        var parts = [dev.address]
        if (dev.state === BluetoothDeviceState.Connected) parts.push("connected")
        else if (dev.paired) parts.push("paired")
        return parts.join("  •  ")
    }

    // Hairline frame with accent corner brackets (same look as SystemPage)
    function drawFrame(ctx, active) {
        var w = ctx.canvas.width
        var h = ctx.canvas.height
        var L = 12
        ctx.clearRect(0, 0, w, h)

        ctx.globalAlpha = 0.35
        ctx.strokeStyle = Theme.border
        ctx.lineWidth = 1
        ctx.strokeRect(0.5, 0.5, w - 1, h - 1)

        ctx.globalAlpha = active ? 0.9 : 0.5
        ctx.strokeStyle = active ? Theme.accent : Theme.textFaint
        ctx.lineWidth = 1.5
        ctx.beginPath()
        ctx.moveTo(0.75, L); ctx.lineTo(0.75, 0.75); ctx.lineTo(L, 0.75)
        ctx.moveTo(w - L, 0.75); ctx.lineTo(w - 0.75, 0.75); ctx.lineTo(w - 0.75, L)
        ctx.moveTo(w - 0.75, h - L); ctx.lineTo(w - 0.75, h - 0.75); ctx.lineTo(w - L, h - 0.75)
        ctx.moveTo(L, h - 0.75); ctx.lineTo(0.75, h - 0.75); ctx.lineTo(0.75, h - L)
        ctx.stroke()
        ctx.globalAlpha = 1
    }

    // ── Components ────────────────────────────────────────────
    component Frame: Rectangle {
        property bool active: false
        anchors.fill: parent
        radius: 15
        color: active ? Theme.alpha(Theme.accentSolid, 0.09) : Theme.alpha(Theme.bgCard, 0.72)
        border.width: 1
        border.color: active ? Theme.alpha(Theme.accentSolid, 0.45) : Theme.alpha(Theme.text, 0.08)
    }

    component TextButton: Rectangle {
        id: btn
        property string text: ""
        property color baseColor: Theme.textDim
        property color hoverColor: Theme.accentSolid
        property bool clickable: true
        signal clicked()

        implicitWidth: label.implicitWidth + 20
        implicitHeight: 28
        radius: 10
        opacity: clickable ? 1.0 : 0.45
        color: area.containsMouse && clickable
            ? Theme.alpha(btn.hoverColor, 0.22)
            : Theme.alpha(btn.baseColor, 0.12)
        border.width: 1
        border.color: area.containsMouse && clickable ? btn.hoverColor : Theme.alpha(btn.baseColor, 0.35)
        Behavior on color { ColorAnimation { duration: 110 } }

        Text {
            id: label
            anchors.centerIn: parent
            text: btn.text
            color: area.containsMouse && btn.clickable ? btn.hoverColor : btn.baseColor
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.5
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.clickable
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component SectionHeader: Item {
        id: head
        property string label: ""
        property string info: ""
        property var badges: []
        width: parent.width
        height: 24

        Text {
            id: labelText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: head.label
            color: Theme.textFaint
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.8
        }

        Text {
            anchors.left: labelText.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.min(implicitWidth,
                head.width - labelText.implicitWidth - badgeRow.implicitWidth - 28))
            text: head.info
            color: Theme.textDim
            font.family: Theme.fontFamily
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        Row {
            id: badgeRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: head.badges
                Rectangle {
                    height: 20
                    width: bTxt.implicitWidth + 12
                    radius: 10
                    color: Theme.alpha(Theme.text, 0.06)
                    Text {
                        id: bTxt
                        anchors.centerIn: parent
                        text: modelData
                        color: Theme.textDim
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }
    }

    // Centered placeholder (no adapter / off / scanning)
    component EmptyState: Item {
        id: empty
        property string icon: ""
        property string title: ""
        property string hint: ""
        width: parent.width
        height: 110

        Column {
            anchors.centerIn: parent
            spacing: 8

            LucidIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: empty.icon
                color: Theme.textDim
                size: 26
                visible: empty.icon !== ""
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: empty.title
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textSizeGroup
                font.bold: true
                font.letterSpacing: 1
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: empty.hint
                color: Theme.textFaint
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textSizeSmall
                visible: empty.hint !== ""
            }
        }
    }

    // ── Timers ────────────────────────────────────────────────
    Timer {
        id: statusTimer
        interval: 3000
        onTriggered: page.statusText = ""
    }

    Timer {
        id: rescanTimer
        interval: 400
        onTriggered: page.setDiscovering(true)
    }

    // Keeps discovery alive only while the page is visible, powered, and not actively connecting/pairing.
    Timer {
        id: discoveryRetryTimer
        interval: 4000
        repeat: true
        running: page.visible && page.powered && BluetoothState.wantPower !== "off"
            && Object.keys(BluetoothState.pendingConnect).length === 0
        onTriggered: {
            if (page.adapter && page.powered && !page.adapter.discovering && !rescanTimer.running
                && Object.keys(BluetoothState.pendingConnect).length === 0)
                page.adapter.discovering = true
        }
    }

    // ── Discovery lifecycle ───────────────────────────────────
    onVisibleChanged: setDiscovering(page.visible && page.powered)
    onPoweredChanged: setDiscovering(page.visible && page.powered)
    Component.onCompleted: {
        if (page.visible && page.powered) setDiscovering(true)
    }
    Component.onDestruction: setDiscovering(false)

    Connections {
        target: page.adapter
        function onEnabledChanged() {
            page.setDiscovering(page.visible && page.powered)
        }
    }

    // ── UI ────────────────────────────────────────────────────
    Flickable {
        id: scrollArea
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: contentColumn.implicitHeight + 20
        boundsBehavior: Flickable.StopAtBounds

        SmoothWheel {}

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
                title: "BLUETOOTH"
                subtitle: page.statusText !== "" ? page.statusText : "Adapter power, nearby device discovery, pairing, and battery info"

                Rectangle {
                    id: rescanBtn
                    width: 82; height: 30; radius: 10
                    color: rescanMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.16) : Theme.alpha(Theme.text, 0.05)
                    border.width: 1
                    border.color: (rescanMouse.containsMouse || rescanTimer.running || page.scanning) ? Theme.alpha(Theme.accentSolid, 0.6) : Theme.alpha(Theme.text, 0.08)
                    opacity: page.powered ? 1.0 : 0.35

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        LucidIcon {
                            name: page.icRefresh
                            color: (rescanTimer.running || page.scanning) ? Theme.accentSolid : Theme.textDim
                            size: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "RESCAN"
                            color: (rescanMouse.containsMouse || page.scanning) ? Theme.accentSolid : Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: rescanMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: page.powered
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.rescan()
                    }
                }
            }

            // ── Adapter toggle card ──────────────────────────
            Rectangle {
                id: powerBtn
                width: parent.width
                height: 60
                radius: 15
                color: Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: powerMouse.containsMouse ? Theme.alpha(Theme.text, 0.16) : Theme.alpha(Theme.text, 0.08)
                opacity: page.adapter ? 1.0 : 0.4

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    LucidIcon {
                        name: page.powered ? (page.scanning ? page.icScan : page.icBluetooth) : page.icBluetoothOff
                        color: page.powered ? Theme.accentSolid : Theme.textFaint
                        size: 20
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Column {
                        spacing: 2
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: "Bluetooth Adapter"
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                        }
                        Text {
                            text: !page.adapter ? "No adapter detected"
                                : (page.powered ? (page.scanning ? "Powered on · Discovering nearby devices" : "Powered on") : "Powered off")
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }
                }

                SSwitch {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    checked: page.powered
                }

                MouseArea {
                    id: powerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !!page.adapter
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.togglePower()
                }
            }

            // ── Devices block ────────────────────────────────
            SectionHeader {
                label: "DEVICES"
                badges: page.powered ? [repeater.count + ""] : []
            }

            EmptyState {
                visible: !page.adapter
                icon: page.icBluetooth
                title: "NO BLUETOOTH ADAPTER"
                hint: "Adapter not detected by kernel (check rfkill or power off & cold boot if Intel BT firmware locked up)."
            }

            EmptyState {
                visible: !!page.adapter && !page.powered
                icon: page.icBluetoothOff
                title: "BLUETOOTH IS OFF"
            }

            EmptyState {
                visible: page.powered && repeater.count === 0
                icon: page.icScan
                title: "SCANNING FOR DEVICES..."
                hint: "Devices will appear here."
            }

            Column {
                id: deviceList
                width: parent.width
                spacing: 10

                Repeater {
                    id: repeater
                    model: (page.adapter && page.powered) ? page.adapter.devices : null

                    delegate: Item {
                        id: card

                        required property BluetoothDevice modelData

                        readonly property bool isConnected:
                            modelData.state === BluetoothDeviceState.Connected

                        readonly property string deviceKey:
                            modelData.address || modelData.name || ""

                        readonly property bool busy:
                            modelData.pairing
                            || modelData.state === BluetoothDeviceState.Connecting
                            || modelData.state === BluetoothDeviceState.Disconnecting

                        visible: !BluetoothState.removingDevices[deviceKey]
                        width: deviceList.width
                        height: visible ? 64 : 0

                        Frame { active: card.isConnected }

                        // right side: battery + actions
                        Row {
                            id: actions
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 20

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: card.modelData.batteryAvailable
                                text: Math.round(card.modelData.battery * 100) + "%"
                                color: Theme.text
                                font.family: page.mono
                                font.pixelSize: Theme.textSizeGroup
                            }

                            TextButton {
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.actionLabel(card.modelData)
                                baseColor: card.isConnected ? Theme.danger : Theme.accent
                                hoverColor: baseColor
                                clickable: !card.busy
                                onClicked: page.deviceAction(card.modelData)
                            }

                            TextButton {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "UNPAIR"
                                onClicked: page.removeDevice(card.modelData)
                            }
                        }

                        // left side: icon + name + address
                        LucidIcon {
                            id: deviceIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            name: page.deviceIcon(card.modelData)
                            fill: card.isConnected ? 1 : 0
                            color: card.isConnected ? Theme.accentSolid : Theme.textDim
                            size: 18
                        }

                        Column {
                            anchors.left: deviceIcon.right
                            anchors.leftMargin: 14
                            anchors.right: actions.left
                            anchors.rightMargin: 20
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                width: parent.width
                                text: card.modelData.name || card.modelData.address
                                elide: Text.ElideRight
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.textSizeGroup
                            }

                            Text {
                                width: parent.width
                                text: page.deviceSubtitle(card.modelData)
                                elide: Text.ElideRight
                                color: card.isConnected ? Theme.accent : Theme.textDim
                                font.family: page.mono
                                font.pixelSize: Theme.textSizeSmall
                                font.letterSpacing: 1
                            }
                        }
                    }
                }
            }
        }
    }
}