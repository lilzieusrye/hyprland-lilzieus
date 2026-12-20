// ~/.config/quickshell/OpacitySwitcher.qml
// Minimal floating window opacity pill (SUPER + O): bottom-anchored so it never
// covers the window you are adjusting. Scroll anywhere, drag the capsule bar,
// or tap 1–5 / preset pills.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "icons"

Scope {
    id: root

    property bool open: false
    property bool mounted: false
    property int currentPct: 100
    property int pendingPct: -1
    property var targetScreen: Quickshell.screens[0]

    readonly property int minPct: 20
    readonly property int maxPct: 100
    readonly property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/opacity.sh"

    readonly property var presets: [100, 90, 80, 65, 40]
    readonly property color onAccent: (Theme.accentSolid.r * 0.299
                                      + Theme.accentSolid.g * 0.587
                                      + Theme.accentSolid.b * 0.114) > 0.55
                                      ? "#0d1117" : "#ffffff"

    function clampPct(v) {
        return Math.max(root.minPct, Math.min(root.maxPct, Math.round(v)))
    }

    function pickFocusedScreen() {
        const fm = Hyprland.focusedMonitor
        if (fm && fm.name) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === fm.name)
                    return Quickshell.screens[i]
            }
        }
        return Quickshell.screens[0]
    }

    function openOverlay() {
        unmountTimer.stop()
        root.targetScreen = root.pickFocusedScreen()
        root.currentPct = root.clampPct(Theme.bgAlpha * 100)
        root.mounted = true
        if (!getProc.running) getProc.running = true
        Qt.callLater(() => { root.open = true })
    }

    function closeOverlay() {
        root.open = false
        unmountTimer.restart()
    }

    function toggleOverlay() {
        if (root.open) root.closeOverlay()
        else root.openOverlay()
    }

    function setPct(v, immediate) {
        const p = root.clampPct(v)
        root.currentPct = p
        root.pendingPct = p
        if (immediate) {
            debounce.stop()
            root.flush()
        } else {
            debounce.restart()
        }
    }

    function flush() {
        if (root.pendingPct < 0) return
        if (applyProc.running) return
        const p = root.pendingPct
        root.pendingPct = -1
        applyProc.command = [root.scriptPath, "set", String(p)]
        applyProc.running = true
    }

    Timer { id: debounce; interval: 65; onTriggered: root.flush() }
    Timer {
        id: unmountTimer
        interval: 200
        onTriggered: { if (!root.open) root.mounted = false }
    }

    Process {
        id: getProc
        command: [root.scriptPath, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(text.trim())
                if (!isNaN(n) && root.pendingPct < 0) root.currentPct = root.clampPct(n)
            }
        }
    }

    Process {
        id: applyProc
        onExited: root.flush()
    }

    IpcHandler {
        target: "opacity"
        function toggle(): void { root.toggleOverlay() }
        function open(): void { root.openOverlay() }
        function close(): void { root.closeOverlay() }
        function set(pct: int): void { root.setPct(pct, true) }
    }

    LazyLoader {
        active: root.mounted

        PanelWindow {
            id: overlayWin

            screen: root.targetScreen
            WlrLayershell.namespace: "opacity-switcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Clear backdrop: scroll anywhere to adjust, click anywhere outside to dismiss
            MouseArea {
                anchors.fill: parent
                onClicked: root.closeOverlay()
                onWheel: wheel => {
                    const step = (wheel.modifiers & Qt.ShiftModifier) ? 1 : 5
                    root.setPct(root.currentPct + (wheel.angleDelta.y > 0 ? step : -step), false)
                    wheel.accepted = true
                }
            }

            Item {
                id: keyHandler
                anchors.fill: parent
                focus: true

                Component.onCompleted: forceActiveFocus()
                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) keyHandler.forceActiveFocus()
                    }
                }

                Keys.onPressed: event => {
                    const fine = (event.modifiers & Qt.ShiftModifier) ? 1 : 5
                    if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.closeOverlay()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Down
                               || event.key === Qt.Key_H || event.key === Qt.Key_J) {
                        root.setPct(root.currentPct - fine, false)
                        event.accepted = true
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up
                               || event.key === Qt.Key_L || event.key === Qt.Key_K) {
                        root.setPct(root.currentPct + fine, false)
                        event.accepted = true
                    } else if (event.key === Qt.Key_0 || event.key === Qt.Key_R) {
                        root.setPct(100, true)
                        event.accepted = true
                    } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
                        root.setPct(root.presets[event.key - Qt.Key_1], true)
                        event.accepted = true
                    }
                }
            }

            // Compact bottom-anchored pill
            Rectangle {
                id: pill
                width: Math.min(360, parent.width - 32)
                height: pillCol.implicitHeight + 24
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: root.open ? 48 : 30
                radius: 22
                color: Theme.alpha(Theme._bgBase, 0.92)
                border.width: 1
                border.color: Theme.alpha(Theme.accentSolid, 0.32)
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 0.94

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Absorb clicks inside the pill; wheel still adjusts smoothly
                MouseArea {
                    anchors.fill: parent
                    onWheel: wheel => {
                        const step = (wheel.modifiers & Qt.ShiftModifier) ? 1 : 5
                        root.setPct(root.currentPct + (wheel.angleDelta.y > 0 ? step : -step), false)
                        wheel.accepted = true
                    }
                }

                ColumnLayout {
                    id: pillCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 10

                    // Row 1: Reset icon + fat capsule scrubber + live %
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Clickable droplet icon (click = instant 100% reset)
                        Rectangle {
                            id: resetBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: 16
                            color: resetMouse.containsMouse
                                   ? Theme.alpha(Theme.accentSolid, 0.22)
                                   : Theme.alpha(Theme.accentSolid, 0.12)
                            Behavior on color { ColorAnimation { duration: 120 } }

                            LucidIcon {
                                anchors.centerIn: parent
                                name: "opacity"
                                fill: 1
                                size: 16
                                color: Theme.accentSolid
                            }

                            MouseArea {
                                id: resetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.setPct(100, true)
                            }
                        }

                        // Capsule scrubber bar
                        Item {
                            id: sliderBox
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32

                            readonly property real ratio: Math.max(0, Math.min(1,
                                (root.currentPct - root.minPct) / (root.maxPct - root.minPct)))

                            function xToPct(x) {
                                return root.minPct + Math.max(0, Math.min(1, x / Math.max(1, width))) * (root.maxPct - root.minPct)
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 16
                                color: Theme.alpha(Theme.text, 0.08)
                                clip: true

                                Rectangle {
                                    id: fillBar
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(20, parent.width * sliderBox.ratio)
                                    radius: 16
                                    color: Theme.accentSolid

                                    Behavior on width {
                                        enabled: !scrubMouse.pressed
                                        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                                    }

                                    // Subtle grab indicator pill near right edge of fill
                                    Rectangle {
                                        width: 3
                                        height: 12
                                        radius: 2
                                        anchors.right: parent.right
                                        anchors.rightMargin: 7
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Theme.alpha(root.onAccent, 0.55)
                                    }
                                }
                            }

                            MouseArea {
                                id: scrubMouse
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                function apply(mouse) {
                                    const step = (mouse.modifiers & Qt.ShiftModifier) ? 1 : 5
                                    const raw = sliderBox.xToPct(mouse.x)
                                    root.setPct(Math.round(raw / step) * step, false)
                                }
                                onPressed: mouse => apply(mouse)
                                onPositionChanged: mouse => { if (pressed) apply(mouse) }
                                onReleased: root.setPct(root.currentPct, true)
                            }
                        }

                        // Live numeric percentage
                        Text {
                            Layout.preferredWidth: 46
                            horizontalAlignment: Text.AlignRight
                            text: root.currentPct + "%"
                            color: Theme.text
                            font.family: Theme.monoFont
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }

                    // Row 2: 5 crisp preset pills
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: root.presets
                            delegate: Rectangle {
                                id: chip
                                required property int modelData
                                required property int index
                                readonly property bool active: root.currentPct === modelData

                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 14
                                color: active
                                       ? Theme.accentSolid
                                       : (chipMouse.containsMouse ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.05))
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: chip.modelData + "%"
                                    color: chip.active ? root.onAccent : Theme.textDim
                                    font.family: Theme.monoFont
                                    font.pixelSize: 12
                                    font.bold: chip.active
                                }

                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setPct(chip.modelData, true)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
