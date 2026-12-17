// ~/.config/quickshell/OpacitySwitcher.qml
// Window opacity switcher (SUPER + O): big live percentage, draggable slider,
// 6 one-key presets. The backdrop is almost clear so you can watch your windows
// change while you adjust.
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

    readonly property var presets: [
        { pct: 100, key: "1", label: "Đặc" },
        { pct: 90,  key: "2", label: "Nhẹ" },
        { pct: 80,  key: "3", label: "Vừa" },
        { pct: 70,  key: "4", label: "Mờ" },
        { pct: 55,  key: "5", label: "Kính" },
        { pct: 35,  key: "6", label: "Trong" }
    ]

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

    // value changed by the user: update the UI right away, apply after a short pause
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
        if (applyProc.running) return   // onExited will flush the newest value
        const p = root.pendingPct
        root.pendingPct = -1
        applyProc.command = [root.scriptPath, "set", String(p)]
        applyProc.running = true
    }

    Timer { id: debounce; interval: 140; onTriggered: root.flush() }
    Timer {
        id: unmountTimer
        interval: 210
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

            // almost clear backdrop: windows behind stay visible while you tweak
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.08 : 0.0)
                Behavior on color { ColorAnimation { duration: 160 } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closeOverlay()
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
                    } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
                        root.setPct(root.presets[event.key - Qt.Key_1].pct, true)
                        event.accepted = true
                    }
                }
            }

            Rectangle {
                id: card
                width: Math.min(500, parent.width - 48)
                height: cardCol.implicitHeight + 40
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.open ? 0 : 12
                radius: 16
                color: Theme.alpha(Theme._bgBase, 0.96)
                border.width: 1
                border.color: Theme.alpha(Theme.accentSolid, 0.5)
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 0.94

                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // clicks inside the card never reach the backdrop; wheel = +/-5%
                MouseArea {
                    anchors.fill: parent
                    onWheel: wheel => {
                        root.setPct(root.currentPct + (wheel.angleDelta.y > 0 ? 5 : -5), false)
                        wheel.accepted = true
                    }
                }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 18

                    // ---- header ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Theme.alpha(Theme.accentSolid, 0.14)
                            border.width: 1
                            border.color: Theme.alpha(Theme.accentSolid, 0.35)

                            LucidIcon {
                                anchors.centerIn: parent
                                name: "opacity"
                                fill: 1
                                size: 19
                                color: Theme.accentSolid
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: "ĐỘ TRONG SUỐT CỬA SỔ"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                                font.letterSpacing: 0.4
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: "Kéo thanh trượt, cuộn chuột hoặc bấm 1–6"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 78
                            Layout.preferredHeight: 38
                            radius: 10
                            color: Theme.alpha(Theme.accentSolid, 0.16)
                            border.width: 1
                            border.color: Theme.alpha(Theme.accentSolid, 0.55)

                            Text {
                                anchors.centerIn: parent
                                text: root.currentPct + "%"
                                color: Theme.accentSolid
                                font.family: Theme.monoFont
                                font.pixelSize: 19
                                font.bold: true
                            }
                        }
                    }

                    // ---- slider ----
                    Item {
                        id: sliderBox
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46

                        readonly property real trackW: width - 20   // 10px inset so the thumb never clips
                        function pctToX(p) {
                            return 10 + (p - root.minPct) / (root.maxPct - root.minPct) * trackW
                        }
                        function xToPct(x) {
                            return root.minPct + Math.max(0, Math.min(1, (x - 10) / trackW)) * (root.maxPct - root.minPct)
                        }

                        Rectangle {
                            id: track
                            x: 10
                            y: 10
                            width: sliderBox.trackW
                            height: 10
                            radius: 5
                            color: Theme.trackBg

                            Rectangle {
                                width: sliderBox.pctToX(root.currentPct) - 10
                                height: parent.height
                                radius: 5
                                color: Theme.accentSolid
                            }
                        }

                        Rectangle {
                            id: thumb
                            width: 20
                            height: 20
                            radius: 10
                            x: sliderBox.pctToX(root.currentPct) - 10
                            y: 5
                            color: Theme.text
                            border.width: 3
                            border.color: Theme.accentSolid
                        }

                        // tick labels
                        Repeater {
                            model: [20, 40, 60, 80, 100]
                            delegate: Text {
                                required property int modelData
                                x: sliderBox.pctToX(modelData) - width / 2
                                y: 30
                                text: modelData + "%"
                                color: Theme.textDim
                                font.family: Theme.monoFont
                                font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.bottomMargin: 14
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

                    // ---- presets ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: root.presets
                            delegate: Rectangle {
                                id: pc
                                required property var modelData
                                readonly property bool active: root.currentPct === modelData.pct

                                Layout.fillWidth: true
                                Layout.preferredHeight: 78
                                radius: 12
                                color: active ? Theme.alpha(Theme.accentSolid, 0.20)
                                              : (pcMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.09) : Theme.bgCard)
                                border.width: active ? 2 : 1
                                border.color: active ? Theme.accentSolid : Theme.alpha(Theme.accentSolid, 0.22)
                                Behavior on color { ColorAnimation { duration: 110 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: pc.modelData.key
                                        color: Theme.textDim
                                        font.family: Theme.monoFont
                                        font.pixelSize: 10
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: pc.modelData.pct + "%"
                                        color: pc.active ? Theme.accentSolid : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: pc.modelData.label
                                        color: Theme.textDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                    }
                                }

                                // mini bar showing how solid the preset is
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 8
                                    height: 3
                                    radius: 2
                                    color: Theme.trackBg
                                    Rectangle {
                                        width: parent.width * pc.modelData.pct / 100
                                        height: parent.height
                                        radius: 2
                                        color: pc.active ? Theme.accentSolid : Theme.alpha(Theme.accentSolid, 0.5)
                                    }
                                }

                                MouseArea {
                                    id: pcMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setPct(pc.modelData.pct, true)
                                }
                            }
                        }
                    }

                    // ---- hint bar ----
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "←/→ hoặc cuộn: ±5%   ·   Shift: ±1%   ·   1–6: chọn nhanh   ·   R: 100%   ·   Esc: đóng"
                        color: Theme.textDim
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
