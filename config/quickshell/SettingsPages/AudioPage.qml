import QtQuick
import QtQuick.Controls
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../"
import "../icons"
import "../sounds"

Item {
    id: page

    property real marginLeft: 0
    property real marginRight: 10
    property real marginTop: 0
    property real marginBottom: 0
    property real labelWidth: 70

    // Settings.qml listens for these: give keyboard focus back to the window / close it (Esc)
    signal searchFocusReleased()
    signal closeRequested()

    PwObjectTracker { objects: Pipewire.nodes.values }

    property var sink: Pipewire.defaultAudioSink
    property real volume: sink?.audio?.volume ?? 0
    property bool muted: sink?.audio?.muted ?? false
    property var source: Pipewire.defaultAudioSource
    property real inputVolume: source?.audio?.volume ?? 0
    property bool inputMuted: source?.audio?.muted ?? false
    property var outputSinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    property var inputSources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio)
    property var appStreams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink)

    // ------------------------------------------------------------------
    // Port info (via pactl, since Quickshell doesn't expose device ports)
    //   sinkInfo / sourceInfo: { "<node name>": { ports: [...], active: "<port name>" } }
    // ------------------------------------------------------------------

    property var sinkInfo: ({})
    property var sourceInfo: ({})

    function parsePorts(text) {
        var out = ({})
        try {
            var arr = JSON.parse(text)
            for (var i = 0; i < arr.length; i++) {
                var d = arr[i]
                var ports = []
                var src = d.ports || []
                for (var j = 0; j < src.length; j++) {
                    var p = src[j]
                    ports.push({
                        name: p.name,
                        description: p.description || p.name,
                        available: p.availability !== "not available"
                    })
                }
                out[d.name] = { ports: ports, active: d.active_port || "" }
            }
        } catch (e) {}
        return out
    }

    function refreshPorts() {
        if (!sinkProc.running) sinkProc.running = true
        if (!sourceProc.running) sourceProc.running = true
    }

    function selectPort(isSink, node, port) {
        if (!node) return
        setPortProc.command = ["pactl", isSink ? "set-sink-port" : "set-source-port", node.name, port]
        setPortProc.running = true
        // make the device the default too, so picking a port "just works"
        if (isSink) Pipewire.preferredDefaultAudioSink = node
        else Pipewire.preferredDefaultAudioSource = node
    }

    Process {
        id: sinkProc
        command: ["pactl", "-f", "json", "list", "sinks"]
        stdout: StdioCollector { onStreamFinished: page.sinkInfo = page.parsePorts(text) }
    }

    Process {
        id: sourceProc
        command: ["pactl", "-f", "json", "list", "sources"]
        stdout: StdioCollector { onStreamFinished: page.sourceInfo = page.parsePorts(text) }
    }

    Process {
        id: setPortProc
        onExited: page.refreshPorts()
    }

    Timer {
        interval: 3000; repeat: true; running: page.visible
        onTriggered: page.refreshPorts()
    }

    Component.onCompleted: refreshPorts()

    // ------------------------------------------------------------------
    // Reusable inline components
    // ------------------------------------------------------------------

    component SectionTitle: Text {
        color: Theme.textFaint
        font.family: Theme.monoFont; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.2
    }

    component GroupLabel: Text {
        color: Theme.textDim
        font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; font.letterSpacing: 0.4
    }

    component Card: Rectangle {
        id: card
        default property alias contentData: cardColumn.data
        width: parent.width
        height: cardColumn.implicitHeight + 32
        radius: 4
        color: Theme.alpha(Theme.bgCard, 0.68); border.width: 1; border.color: Theme.alpha(Theme.accentSolid, 0.22)

        // Tactical corner bracket pip (top-left)
        Rectangle { x: 0; y: 0; width: 18; height: 2; color: Theme.accentSolid }
        Rectangle { x: 0; y: 0; width: 2; height: 12; color: Theme.accentSolid }

        Column {
            id: cardColumn
            x: 16; y: 16
            width: parent.width - 32
            spacing: 14
        }
    }

    // 30x30 mute toggle (speaker / mic icon), turns danger when muted
    component MuteButton: Rectangle {
        id: mb
        property bool muted: false
        property string iconOn: "volume_up"
        property string iconMuted: "volume_off"
        signal clicked()

        width: 30; height: 30; radius: 3
        color: muted ? Theme.alpha(Theme.danger, 0.18)
                     : (mbMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.18) : Theme.alpha(Theme.text, 0.06))
        border.width: 1
        border.color: muted ? Theme.danger : (mbMouse.containsMouse ? Theme.accentSolid : Theme.alpha(Theme.text, 0.08))

        LucidIcon {
            anchors.centerIn: parent
            name: mb.muted ? mb.iconMuted : mb.iconOn
            fill: mb.muted ? 0 : 1
            color: mb.muted ? Theme.danger : Theme.accentSolid
            size: 16
        }

        MouseArea {
            id: mbMouse
            anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mb.clicked()
        }
    }

    // Full-width selectable row used for device lists
    component ListButton: Rectangle {
        id: lb
        property string label: ""
        property bool current: false
        signal clicked()

        width: parent.width; height: 32; radius: 3
        color: current ? Theme.alpha(Theme.accentSolid, 0.16)
             : (lbMouse.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.04))
        border.width: 1
        border.color: current ? Theme.alpha(Theme.accentSolid, 0.6) : (lbMouse.containsMouse ? Theme.alpha(Theme.text, 0.18) : Theme.alpha(Theme.text, 0.08))

        Text {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: 12; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: lb.label
            elide: Text.ElideRight
            color: lb.current ? Theme.accentSolid : Theme.text
            font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; font.letterSpacing: 0.3
        }

        MouseArea {
            id: lbMouse
            anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: lb.clicked()
        }
    }

    // Smaller row used for a device's ports
    component PortButton: Rectangle {
        id: pb
        property string label: ""
        property bool current: false
        property bool unavailable: false
        signal clicked()

        height: 26; radius: 3
        color: current ? Theme.alpha(Theme.accentSolid, 0.16)
             : (pbMouse.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.03))
        border.width: 1
        border.color: current ? Theme.alpha(Theme.accentSolid, 0.6) : (pbMouse.containsMouse ? Theme.alpha(Theme.text, 0.18) : Theme.alpha(Theme.text, 0.08))

        Text {
            anchors.left: parent.left; anchors.right: tag.left
            anchors.leftMargin: 10; anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: pb.label
            elide: Text.ElideRight
            color: pb.current ? Theme.accentSolid : (pb.unavailable ? Theme.textDim : Theme.text)
            font.family: Theme.fontFamily; font.pixelSize: 10; font.letterSpacing: 0.3
        }

        Text {
            id: tag
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: pb.unavailable
            text: "UNPLUGGED"
            color: Theme.textFaint
            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
        }

        MouseArea {
            id: pbMouse
            anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pb.clicked()
        }
    }

    component EmptyText: Text {
        color: Theme.textDim
        font.family: Theme.fontFamily; font.pixelSize: 11
    }

    // Thin live level meter
    component LevelBar: Rectangle {
        id: lvl
        property var node: null
        property bool muted: false
        readonly property real level: muted ? 0 : Math.min(1, Math.sqrt(mon.peak))

        width: parent.width; height: 4; radius: 2
        color: Theme.trackBg

        PwNodePeakMonitor {
            id: mon
            node: lvl.node
            enabled: lvl.node !== null && !lvl.muted
        }

        Rectangle {
            height: parent.height; radius: parent.radius
            width: parent.width * lvl.level
            color: Theme.accentSolid
            opacity: lvl.level > 0.02 ? 1 : 0
            Behavior on width { NumberAnimation { duration: 60 } }
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
    }

    // ValueSlider preset for volume rows (value shown inside the row, click to type)
    component VolSlider: ValueSlider {
        inline: true
        valueFontSize: Theme.textSizeGroup
        valueColor: Theme.text
        onEditFinished: page.searchFocusReleased()
        onEscapePressed: page.closeRequested()
    }

    // dB slider + readout. Same volume as the % slider on PulseAudio's dB scale
    // (dB = 60 * log10(volume), so 100% = 0 dB and 15% = -49.4 dB).
    // Slider range is minDb..0 dB; far left = silence. Type a value like -12 to set it.
    // Total width = sliderWidth + 8 + 60.
    component DbControl: Item {
        id: dc
        property real volume: 0
        property bool muted: false
        property real sliderWidth: 80
        property real minDb: -60
        readonly property real db: volume > 0.0001 ? 60 * Math.log(volume) / Math.LN10 : -Infinity
        signal commit(real vol)

        width: sliderWidth + 68
        height: 28

        VolSlider {
            anchors.fill: parent
            valueWidth: 60
            from: dc.minDb; to: 0; step: 0.1; decimals: 1; unit: " dB"
            value: dc.muted || !isFinite(dc.db) ? dc.minDb : Math.max(dc.minDb, Math.min(0, dc.db))
            displayText: dc.muted ? "MUTED"
                : (isFinite(dc.db) ? (dc.db > 0 ? "+" : "") + dc.db.toFixed(1) + " dB" : "-\u221e dB")
            valueColor: dc.muted ? Theme.danger : Theme.text
            onMoved: v => dc.commit(v <= dc.minDb ? 0 : Math.pow(10, v / 60))
        }
    }

    // Device row: click the name to make it the default, click the chevron to
    // expand and list all of its ports (e.g. Internal Mic / Headset Mic).
    component DeviceItem: Column {
        id: di
        property string label: ""
        property bool current: false
        property var ports: []
        property string activePort: ""
        property bool expanded: false
        signal selected()
        signal portSelected(string port)

        width: parent.width
        spacing: 4

        Row {
            width: parent.width
            spacing: 4

            ListButton {
                width: parent.width - 36
                label: di.label
                current: di.current
                onClicked: di.selected()
            }

            Rectangle {
                width: 32; height: 32; radius: 3
                color: di.expanded ? Theme.alpha(Theme.accentSolid, 0.16)
                                   : (chevMouse.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.04))
                border.width: 1
                border.color: di.expanded ? Theme.accentSolid : (chevMouse.containsMouse ? Theme.alpha(Theme.text, 0.18) : Theme.alpha(Theme.text, 0.08))

                LucidIcon {
                    anchors.centerIn: parent
                    name: di.expanded ? "expand_less" : "expand_more"
                    color: di.expanded ? Theme.accentSolid : Theme.textDim
                    size: 16
                }

                MouseArea {
                    id: chevMouse
                    anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        di.expanded = !di.expanded
                        page.refreshPorts()
                    }
                }
            }
        }

        Column {
            visible: di.expanded
            width: parent.width
            leftPadding: 16
            spacing: 4

            Repeater {
                model: di.ports

                delegate: PortButton {
                    required property var modelData
                    width: parent.width - 16
                    label: (modelData.description || modelData.name).toUpperCase()
                    current: di.activePort === modelData.name
                    unavailable: !modelData.available
                    onClicked: di.portSelected(modelData.name)
                }
            }

            EmptyText {
                visible: di.ports.length === 0
                text: "NO PORTS"
            }
        }
    }

    // ------------------------------------------------------------------
    // UI
    // ------------------------------------------------------------------

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight + 20
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            id: scrollBar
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
            id: content
            width: flick.width - 10
            spacing: 12

            SHeader {
                title: "AUDIO"
                subtitle: "PipeWire output and input devices, hardware ports, and per-app volumes"
            }

            // ---------------- OUTPUT ----------------
            Column {
                width: parent.width; spacing: 10
                topPadding: 6

                SectionTitle { text: "OUTPUT" }

                Card {
                    Column {
                        width: parent.width; spacing: 8

                        Row {
                            width: parent.width; spacing: 8

                            MuteButton {
                                anchors.verticalCenter: parent.verticalCenter
                                muted: page.muted
                                onClicked: if (page.sink?.audio) page.sink.audio.muted = !page.sink.audio.muted
                            }

                            Text {
                                width: page.labelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text: "VOLUME"; color: Theme.text
                                font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeGroup
                            }

                            VolSlider {
                                width: Math.max(40, (parent.width - page.labelWidth - 180) / 2) + 60
                                anchors.verticalCenter: parent.verticalCenter
                                from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                                value: page.muted ? 0 : page.volume
                                displayText: page.muted ? "MUTED" : ""
                                valueColor: page.muted ? Theme.danger : Theme.text
                                onMoved: v => {
                                    if (page.sink?.audio) {
                                        page.sink.audio.muted = false
                                        page.sink.audio.volume = v
                                    }
                                }
                            }

                            DbControl {
                                anchors.verticalCenter: parent.verticalCenter
                                sliderWidth: Math.max(40, (parent.width - page.labelWidth - 180) / 2)
                                volume: page.volume
                                muted: page.muted
                                onCommit: v => {
                                    if (page.sink?.audio) {
                                        page.sink.audio.muted = false
                                        page.sink.audio.volume = v
                                    }
                                }
                            }
                        }

                        LevelBar { node: page.sink; muted: page.muted }
                    }

                    Column {
                        width: parent.width; spacing: 8

                        GroupLabel { text: "OUTPUT DEVICE" }

                        Repeater {
                            model: page.outputSinks

                            delegate: DeviceItem {
                                required property var modelData
                                label: (modelData?.description || modelData?.nickname || modelData?.name || "Unknown output").toUpperCase()
                                current: page.sink?.id === modelData?.id
                                ports: page.sinkInfo[modelData?.name]?.ports ?? []
                                activePort: page.sinkInfo[modelData?.name]?.active ?? ""
                                onSelected: if (modelData) Pipewire.preferredDefaultAudioSink = modelData
                                onPortSelected: port => page.selectPort(true, modelData, port)
                            }
                        }

                        EmptyText {
                            visible: page.outputSinks.length === 0
                            text: "NO AUDIO OUTPUTS"
                        }
                    }
                }
            }

            // ---------------- INPUT ----------------
            Column {
                width: parent.width; spacing: 10
                topPadding: 6

                SectionTitle { text: "INPUT" }

                Card {
                    Column {
                        width: parent.width; spacing: 8

                        Row {
                            width: parent.width; spacing: 8

                            MuteButton {
                                anchors.verticalCenter: parent.verticalCenter
                                muted: page.inputMuted
                                iconOn: "mic"
                                iconMuted: "mic_off"
                                onClicked: if (page.source?.audio) page.source.audio.muted = !page.source.audio.muted
                            }

                            Text {
                                width: page.labelWidth
                                anchors.verticalCenter: parent.verticalCenter
                                text: "VOLUME"; color: Theme.text
                                font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeGroup
                            }

                            VolSlider {
                                width: Math.max(40, (parent.width - page.labelWidth - 180) / 2) + 60
                                anchors.verticalCenter: parent.verticalCenter
                                from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                                value: page.inputMuted ? 0 : page.inputVolume
                                displayText: page.inputMuted ? "MUTED" : ""
                                valueColor: page.inputMuted ? Theme.danger : Theme.text
                                onMoved: v => {
                                    if (page.source?.audio) {
                                        page.source.audio.muted = false
                                        page.source.audio.volume = v
                                    }
                                }
                            }

                            DbControl {
                                anchors.verticalCenter: parent.verticalCenter
                                sliderWidth: Math.max(40, (parent.width - page.labelWidth - 180) / 2)
                                volume: page.inputVolume
                                muted: page.inputMuted
                                onCommit: v => {
                                    if (page.source?.audio) {
                                        page.source.audio.muted = false
                                        page.source.audio.volume = v
                                    }
                                }
                            }
                        }

                        LevelBar { node: page.source; muted: page.inputMuted }
                    }

                    Column {
                        width: parent.width; spacing: 8

                        GroupLabel { text: "INPUT DEVICE" }

                        Repeater {
                            model: page.inputSources

                            delegate: DeviceItem {
                                required property var modelData
                                label: (modelData?.description || modelData?.nickname || modelData?.name || "Unknown input").toUpperCase()
                                current: page.source?.id === modelData?.id
                                ports: page.sourceInfo[modelData?.name]?.ports ?? []
                                activePort: page.sourceInfo[modelData?.name]?.active ?? ""
                                onSelected: if (modelData) Pipewire.preferredDefaultAudioSource = modelData
                                onPortSelected: port => page.selectPort(false, modelData, port)
                            }
                        }

                        EmptyText {
                            visible: page.inputSources.length === 0
                            text: "NO AUDIO INPUTS"
                        }
                    }
                }
            }

            // ---------------- PER-APP VOLUME ----------------
            Column {
                width: parent.width; spacing: 10
                topPadding: 6
                bottomPadding: 6

                Row {
                    spacing: 10
                    SectionTitle { text: "PER-APP VOLUME" }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: page.appStreams.length
                        color: Theme.textDim
                        font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeSmall
                    }
                }

                Card {
                    Column {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: page.appStreams

                            delegate: Row {
                                id: streamRow
                                required property var modelData
                                property var stream: modelData
                                property bool streamMuted: stream?.audio?.muted ?? false
                                property real streamVolume: stream?.audio?.volume ?? 0

                                width: parent.width; spacing: 8

                                MuteButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    muted: streamRow.streamMuted
                                    onClicked: if (streamRow.stream?.audio) streamRow.stream.audio.muted = !streamRow.stream.audio.muted
                                }

                                Text {
                                    width: 110
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (streamRow.stream?.description || streamRow.stream?.name || "Unknown app").toUpperCase()
                                    elide: Text.ElideRight
                                    color: streamRow.streamMuted ? Theme.textDim : Theme.text
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody
                                }

                                VolSlider {
                                    width: parent.width - 28 - 110 - 16
                                    anchors.verticalCenter: parent.verticalCenter
                                    valueFontSize: Theme.textSizeBody
                                    from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                                    value: streamRow.streamMuted ? 0 : streamRow.streamVolume
                                    displayText: streamRow.streamMuted ? "MUTED" : ""
                                    valueColor: streamRow.streamMuted ? Theme.danger : Theme.text
                                    onMoved: v => {
                                        if (streamRow.stream?.audio) {
                                            streamRow.stream.audio.muted = false
                                            streamRow.stream.audio.volume = v
                                        }
                                    }
                                }
                            }
                        }

                        EmptyText {
                            visible: page.appStreams.length === 0
                            text: "NO ACTIVE AUDIO STREAMS"
                        }
                    }
                }
            }

            // ---------------- SYSTEM SOUNDS (LUCID) ----------------
            Column {
                width: parent.width; spacing: 10
                topPadding: 6

                SectionTitle { text: "SYSTEM SOUNDS" }

                Card {
                    Column {
                        width: parent.width; spacing: 14

                        // Master toggle
                        Item {
                            width: parent.width; height: 34

                            Column {
                                anchors.left: parent.left
                                anchors.right: masterSw.left; anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text: "Play System Sounds"
                                    color: Theme.text
                                    font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: "Lucid synthesized tones for USB, Bluetooth, charger, battery, camera, screenshots & keys"
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                }
                            }

                            SSwitch {
                                id: masterSw
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                interactive: true
                                checked: Sounds.enabled
                                onToggled: v => Sounds.setOpt("enabled", v)
                            }
                        }

                        // Sound volume slider
                        Row {
                            width: parent.width; spacing: 12
                            opacity: Sounds.enabled ? 1.0 : 0.45

                            Text {
                                width: page.labelWidth + 30
                                anchors.verticalCenter: parent.verticalCenter
                                text: "SOUND VOLUME"; color: Theme.text
                                font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeGroup
                            }

                            VolSlider {
                                width: parent.width - (page.labelWidth + 30) - 12
                                anchors.verticalCenter: parent.verticalCenter
                                from: 0.1; to: 1.0; step: 0.05; unit: "%"; displayScale: 100
                                value: Sounds.volume
                                onMoved: v => Sounds.setOpt("volume", Math.round(v * 20) / 20)
                            }
                        }

                        Rectangle { width: parent.width; height: 1; color: Theme.alpha(Theme.text, 0.07) }

                        // 2-column grid of all 10 system event sounds with Play preview + Switch
                        Grid {
                            id: sysSoundGrid
                            width: parent.width
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 10
                            opacity: Sounds.enabled ? 1.0 : 0.42
                            enabled: Sounds.enabled

                            readonly property var items: [
                                { key: "usb",            icon: "usb",               title: "USB Devices",     sub: "Plug in & unplug",       preview: ["usb-in", "usb-out"] },
                                { key: "bluetooth",      icon: "bluetooth",         title: "Bluetooth",       sub: "Connect & disconnect",   preview: ["bt-in", "bt-out"] },
                                { key: "charger",        icon: "bolt",              title: "Charger & Full",  sub: "Power in, out & 100%",   preview: ["power-in", "power-out", "charged"] },
                                { key: "battery",        icon: "battery_alert",     title: "Battery Alerts",  sub: "20%, 10% & 5% critical", preview: ["battery-low", "battery-critical"] },
                                { key: "camera",         icon: "videocam",          title: "Camera",          sub: "Webcam on & off",        preview: ["camera-on", "camera-off"] },
                                { key: "capture",        icon: "screenshot",        title: "Screenshots",     sub: "Capture shutter tone",   preview: ["capture"] },
                                { key: "volumeTick",     icon: "volume_up",         title: "Volume Tick",     sub: "Subtle step feedback",   preview: ["volume"] },
                                { key: "brightnessTick", icon: "brightness_high",   title: "Brightness Tick", sub: "Backlight step tone",    preview: ["brightness"] },
                                { key: "mic",            icon: "mic",               title: "Microphone",      sub: "Mute & unmute blip",     preview: ["mic-on", "mic-off"] },
                                { key: "caps",           icon: "keyboard_capslock", title: "Caps Lock",       sub: "Up on, down off",        preview: ["caps-on", "caps-off"] }
                            ]

                            Repeater {
                                model: sysSoundGrid.items
                                delegate: Rectangle {
                                    id: sCard
                                    required property var modelData
                                    readonly property bool isOn: Sounds[modelData.key] === true

                                    width: Math.floor((sysSoundGrid.width - sysSoundGrid.columnSpacing) / 2)
                                    height: 54
                                    radius: 3
                                    color: Theme.alpha(Theme._bgBase, 0.45)
                                    border.width: 1
                                    border.color: sCard.isOn ? Theme.alpha(Theme.accentSolid, 0.35) : Theme.alpha(Theme.text, 0.075)

                                    // Left icon badge
                                    Rectangle {
                                        id: sBadge
                                        x: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32; height: 32; radius: 3
                                        color: sCard.isOn ? Theme.alpha(Theme.accentSolid, 0.14) : Theme.alpha(Theme.text, 0.05)
                                        LucidIcon {
                                            anchors.centerIn: parent
                                            name: sCard.modelData.icon
                                            fill: sCard.isOn ? 1 : 0
                                            size: 16
                                            color: sCard.isOn ? Theme.accentSolid : Theme.textFaint
                                        }
                                    }

                                    // Title + sub
                                    Column {
                                        anchors.left: sBadge.right; anchors.leftMargin: 10
                                        anchors.right: sActions.left; anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: sCard.modelData.title
                                            color: Theme.text
                                            font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
                                        }
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: sCard.modelData.sub
                                            color: Theme.textDim
                                            font.family: Theme.fontFamily; font.pixelSize: 10
                                        }
                                    }

                                    // Right: preview play button + switch
                                    Row {
                                        id: sActions
                                        anchors.right: parent.right; anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Rectangle {
                                            width: 26; height: 26; radius: 3
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: playMa.containsMouse ? Theme.alpha(Theme.accentSolid, 0.22) : Theme.alpha(Theme.text, 0.06)
                                            border.width: 1
                                            border.color: playMa.containsMouse ? Theme.accentSolid : Theme.alpha(Theme.text, 0.08)

                                            LucidIcon {
                                                anchors.centerIn: parent
                                                name: "play_arrow"
                                                fill: 1
                                                size: 14
                                                color: playMa.containsMouse ? Theme.accentSolid : Theme.textDim
                                            }
                                            MouseArea {
                                                id: playMa
                                                anchors.fill: parent; hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Sounds.sequence(sCard.modelData.preview, Sounds.volume)
                                            }
                                        }

                                        SSwitch {
                                            anchors.verticalCenter: parent.verticalCenter
                                            interactive: true
                                            checked: sCard.isOn
                                            onToggled: v => Sounds.setOpt(sCard.modelData.key, v)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------------- NOTIFICATION & ALERT TONES ----------------
            Column {
                width: parent.width; spacing: 10
                topPadding: 6
                bottomPadding: 14

                SectionTitle { text: "NOTIFICATION & ALERT TONES" }

                Card {
                    Column {
                        width: parent.width; spacing: 12

                        Item {
                            width: parent.width; height: 32

                            Column {
                                anchors.left: parent.left
                                anchors.right: notifSw.left; anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text: "Notification Tone"
                                    color: Theme.text
                                    font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true
                                }
                                Text {
                                    text: "Click any tone below to select and preview it live"
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                }
                            }

                            SSwitch {
                                id: notifSw
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                interactive: true
                                checked: Sounds.notifEnabled
                                onToggled: v => Sounds.setOpt("notifEnabled", v)
                            }
                        }

                        Grid {
                            id: toneGrid
                            width: parent.width
                            columns: 4
                            columnSpacing: 8
                            rowSpacing: 8
                            opacity: Sounds.notifEnabled ? 1.0 : 0.42
                            enabled: Sounds.notifEnabled

                            Repeater {
                                model: Sounds.notifSounds
                                delegate: Rectangle {
                                    id: tChip
                                    required property var modelData
                                    readonly property bool active: Sounds.notifSound === modelData.key

                                    width: Math.floor((toneGrid.width - 3 * toneGrid.columnSpacing) / 4)
                                    height: 34
                                    radius: 3
                                    color: tChip.active
                                        ? Theme.alpha(Theme.accentSolid, 0.18)
                                        : (tMa.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme._bgBase, 0.5))
                                    border.width: 1
                                    border.color: tChip.active
                                        ? Theme.alpha(Theme.accentSolid, 0.6)
                                        : (tMa.containsMouse ? Theme.alpha(Theme.text, 0.18) : Theme.alpha(Theme.text, 0.08))

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        LucidIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: tChip.active ? "notifications_active" : "music_note"
                                            fill: tChip.active ? 1 : 0
                                            size: 13
                                            color: tChip.active ? Theme.accentSolid : Theme.textDim
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: tChip.modelData.label
                                            color: tChip.active ? Theme.accentSolid : Theme.text
                                            font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: tChip.active
                                        }
                                    }

                                    MouseArea {
                                        id: tMa
                                        anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Sounds.setOpt("notifSound", tChip.modelData.key)
                                            Sounds.play(tChip.modelData.key, Sounds.volume, 40)
                                        }
                                    }
                                }
                            }
                        }

                        // Quick preview pills for Reminder & Alarm
                        Row {
                            spacing: 8
                            opacity: Sounds.notifEnabled ? 1.0 : 0.42

                            Repeater {
                                model: [
                                    { key: "reminder", icon: "calendar_month", label: "Preview Reminder" },
                                    { key: "alarm",    icon: "alarm",          label: "Preview Alarm" }
                                ]
                                delegate: Rectangle {
                                    id: extraChip
                                    required property var modelData
                                    height: 30
                                    width: extraRow.implicitWidth + 20
                                    radius: 3
                                    color: exMa.containsMouse ? Theme.alpha(Theme.accentSolid, 0.16) : Theme.alpha(Theme.text, 0.05)
                                    border.width: 1
                                    border.color: exMa.containsMouse ? Theme.accentSolid : Theme.alpha(Theme.text, 0.08)

                                    Row {
                                        id: extraRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        LucidIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: extraChip.modelData.icon
                                            size: 13
                                            color: exMa.containsMouse ? Theme.accentSolid : Theme.textDim
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: extraChip.modelData.label
                                            color: exMa.containsMouse ? Theme.accentSolid : Theme.textDim
                                            font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                        }
                                    }
                                    MouseArea {
                                        id: exMa
                                        anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Sounds.play(extraChip.modelData.key, Sounds.volume, 40)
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