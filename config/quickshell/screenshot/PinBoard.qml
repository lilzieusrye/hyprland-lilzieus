// ~/.config/quickshell/screenshot/PinBoard.qml
// Floating pinned captures hovering above all windows, click-through everywhere else.
// Drag to move, Wheel to zoom, Ctrl+Wheel to adjust opacity, Double-click copies, Right-click unpins.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

Scope {
    id: board

    property int serial: 0
    property int rev: 0
    readonly property int count: pins.count

    signal copyRequested(string path)

    function fileUrl(path) {
        if (!path) return "";
        if (path.indexOf("file://") === 0) return path;
        return "file://" + encodeURI(path).replace(/#/g, "%23");
    }

    function add(file, screenName, x, y, w, h) {
        if (!file || w < 10 || h < 10) return;
        if (pins.count >= 8) pins.remove(0);

        let scr = screenName;
        if (!scr) {
            const fm = Hyprland.focusedMonitor;
            scr = fm ? fm.name : (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "");
        }
        // Clamp initial size reasonably so huge captures remain manageable
        const maxInitW = 640;
        const maxInitH = 440;
        let pw = w, ph = h;
        if (pw > maxInitW || ph > maxInitH) {
            const s = Math.min(maxInitW / pw, maxInitH / ph);
            pw = Math.round(pw * s);
            ph = Math.round(ph * s);
        }

        board.serial++;
        pins.append({
            pid: board.serial,
            file: file,
            screen: scr,
            px: Math.max(16, Math.round(x)),
            py: Math.max(16, Math.round(y)),
            pw: Math.max(60, Math.round(pw)),
            ph: Math.max(40, Math.round(ph)),
            baseW: Math.max(60, Math.round(pw)),
            baseH: Math.max(40, Math.round(ph)),
            pinOpacity: 1.0
        });
        board.rev++;
    }

    function remove(pid) {
        for (let i = 0; i < pins.count; i++) {
            if (pins.get(i).pid === pid) {
                pins.remove(i);
                break;
            }
        }
        board.rev++;
    }

    function clear() {
        pins.clear();
        board.rev++;
    }

    ListModel { id: pins }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: pinWin
            required property var modelData
            readonly property string screenName: pinWin.modelData ? String(pinWin.modelData.name || "") : ""

            readonly property int mine: {
                void board.rev;
                if (pinWin.screenName === "") return 0;
                let n = 0;
                for (let i = 0; i < pins.count; i++) {
                    if (pins.get(i).screen === pinWin.screenName) n++;
                }
                return n;
            }

            function slot(i) {
                void board.rev;
                void rep.count;
                const it = rep.itemAt(i);
                return it && it.shown ? it : null;
            }

            screen: pinWin.modelData
            visible: pinWin.mine > 0
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "screenshot-pin"
            anchors { top: true; bottom: true; left: true; right: true }

            Repeater {
                id: rep
                model: pins

                delegate: Rectangle {
                    id: pinCard
                    required property int pid
                    required property string file
                    required property string screen
                    required property real px
                    required property real py
                    required property real pw
                    required property real ph
                    required property real baseW
                    required property real baseH
                    required property real pinOpacity
                    required property int index

                    readonly property bool shown: pinWin.screenName !== "" && screen === pinWin.screenName
                    property real curX: px
                    property real curY: py
                    property real curW: pw
                    property real curH: ph
                    property real curOpacity: pinOpacity
                    property real dragStartX: 0
                    property real dragStartY: 0

                    visible: shown
                    x: Math.max(0, Math.min(pinWin.width - width, curX))
                    y: Math.max(0, Math.min(pinWin.height - height, curY))
                    width: curW
                    height: curH
                    radius: Math.max(4, Theme.radius - 3)
                    color: Theme.bgPanel
                    opacity: curOpacity
                    border.width: pinHover.hovered ? 2 : 1
                    border.color: pinHover.hovered ? Theme.accentSolid : Theme.accent
                    clip: true

                    Image {
                        anchors.fill: parent
                        anchors.margins: 1
                        source: board.fileUrl(pinCard.file)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        cache: false
                    }

                    // Hover toolbar overlay
                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 34
                        color: Theme.alpha(Theme.bgPanel, 0.9)
                        visible: pinHover.hovered
                        z: 5

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Text {
                                text: "PIN"
                                color: Theme.accentSolid
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: Math.round(pinCard.curW) + "×" + Math.round(pinCard.curH)
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                width: 48; height: 24; radius: 4
                                color: cpHov.hovered ? Theme.accentSolid : Theme.bgCard
                                border.width: 1; border.color: Theme.borderAccent
                                Text {
                                    anchors.centerIn: parent
                                    text: "COPY"
                                    color: cpHov.hovered ? Theme.bgPanel : Theme.text
                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                }
                                HoverHandler { id: cpHov }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: board.copyRequested(pinCard.file)
                                }
                            }

                            Rectangle {
                                width: 24; height: 24; radius: 4
                                color: clHov.hovered ? Theme.danger : Theme.bgCard
                                border.width: 1; border.color: clHov.hovered ? Theme.danger : Theme.borderAccent
                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: clHov.hovered ? Theme.bgPanel : Theme.text
                                    font.family: Theme.fontFamily; font.pixelSize: 14; font.bold: true
                                }
                                HoverHandler { id: clHov }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: board.remove(pinCard.pid)
                                }
                            }
                        }
                    }

                    // Bottom tiny hint on hover
                    Rectangle {
                        visible: pinHover.hovered && pinCard.width >= 160
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 18
                        color: Theme.alpha(Theme.bgPanel, 0.78)
                        Text {
                            anchors.centerIn: parent
                            text: "DRAG MOVE · SCROLL SIZE · CTRL+SCROLL OPACITY · RMB UNPIN"
                            color: Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 8
                            elide: Text.ElideRight
                            width: parent.width - 8
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }

                    HoverHandler { id: pinHover }

                    DragHandler {
                        target: null
                        acceptedButtons: Qt.LeftButton
                        onActiveChanged: {
                            if (active) {
                                pinCard.dragStartX = pinCard.curX;
                                pinCard.dragStartY = pinCard.curY;
                            } else {
                                board.rev++;
                            }
                        }
                        onTranslationChanged: {
                            if (!active) return;
                            pinCard.curX = Math.max(0, Math.min(pinWin.width - pinCard.width, pinCard.dragStartX + translation.x));
                            pinCard.curY = Math.max(0, Math.min(pinWin.height - pinCard.height, pinCard.dragStartY + translation.y));
                            board.rev++;
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton | Qt.LeftButton
                        propagateComposedEvents: true
                        onPressed: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                board.remove(pinCard.pid);
                                mouse.accepted = true;
                            } else {
                                mouse.accepted = false;
                            }
                        }
                        onDoubleClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) {
                                board.copyRequested(pinCard.file);
                            }
                        }
                        onWheel: wheel => {
                            const dir = wheel.angleDelta.y > 0 ? 1 : -1;
                            if ((wheel.modifiers & Qt.ControlModifier) !== 0) {
                                pinCard.curOpacity = Math.max(0.25, Math.min(1.0, pinCard.curOpacity + dir * 0.08));
                            } else {
                                const factor = dir > 0 ? 1.09 : (1.0 / 1.09);
                                const aspect = pinCard.baseW / Math.max(1, pinCard.baseH);
                                const nw = Math.max(80, Math.min(pinWin.width * 0.85, pinCard.curW * factor));
                                const nh = nw / aspect;
                                if (nh >= 48 && nh <= pinWin.height * 0.85) {
                                    pinCard.curW = Math.round(nw);
                                    pinCard.curH = Math.round(nh);
                                    board.rev++;
                                }
                            }
                            wheel.accepted = true;
                        }
                    }
                }
            }

            mask: Region {
                Region { item: pinWin.slot(0) }
                Region { item: pinWin.slot(1) }
                Region { item: pinWin.slot(2) }
                Region { item: pinWin.slot(3) }
                Region { item: pinWin.slot(4) }
                Region { item: pinWin.slot(5) }
                Region { item: pinWin.slot(6) }
                Region { item: pinWin.slot(7) }
            }
        }
    }
}
