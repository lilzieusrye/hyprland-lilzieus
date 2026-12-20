// ~/.config/quickshell/screenshot/ShotCards.qml
// Enlarged floating result cards (bottom-right) for Screenshot (Pin/Copy/Open) & Video Recording (Open/Export GIF).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

Scope {
    id: root

    property int serial: 0
    property int rev: 0
    property var targetScreen: Quickshell.screens[0]

    signal pinRequested(string file, int w, int h)
    signal copyImageRequested(string file)
    signal openPathRequested(string file)
    signal makeGifRequested(string videoPath)

    function fileUrl(path) {
        if (!path) return "";
        if (path.indexOf("file://") === 0) return path;
        return "file://" + encodeURI(path).replace(/#/g, "%23");
    }

    function pickScreen() {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (const s of Quickshell.screens) {
                if (s.name === fm.name) return s;
            }
        }
        return Quickshell.screens[0];
    }

    function pushCard(data) {
        root.targetScreen = pickScreen();
        if (cards.count >= 4) cards.remove(0);
        root.serial++;
        cards.append(Object.assign({
            cid: root.serial,
            kind: "shot",        // "shot" | "video" | "info"
            title: "",
            sub: "",
            file: "",
            imgW: 320,
            imgH: 200,
            ttl: 9
        }, data));
        root.rev++;
    }

    function dismiss(cid) {
        for (let i = 0; i < cards.count; i++) {
            if (cards.get(i).cid === cid) {
                cards.remove(i);
                break;
            }
        }
        root.rev++;
    }

    ListModel { id: cards }

    PanelWindow {
        id: cardWin
        screen: root.targetScreen
        visible: cards.count > 0
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "screenshot-cards"
        anchors { top: true; bottom: true; left: true; right: true }

        function slot(i) {
            void root.rev;
            void rep.count;
            return rep.itemAt(i) || null;
        }

        Column {
            id: stack
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 22
            anchors.bottomMargin: 22
            spacing: 12
            width: 392

            Repeater {
                id: rep
                model: cards

                delegate: Rectangle {
                    id: card
                    required property int cid
                    required property string kind
                    required property string title
                    required property string sub
                    required property string file
                    required property int imgW
                    required property int imgH
                    required property int ttl

                    property int remaining: ttl
                    property string copiedMsg: ""

                    width: stack.width
                    height: cardCol.implicitHeight + 28
                    radius: Theme.radius + 2
                    color: Theme.bg
                    border.width: 1.5
                    border.color: cardHover.hovered ? Theme.accentSolid : Theme.accent
                    clip: true

                    Timer {
                        interval: 1000
                        repeat: true
                        running: !cardHover.hovered
                        onTriggered: {
                            card.remaining--;
                            if (card.remaining <= 0) root.dismiss(card.cid);
                        }
                    }

                    Timer {
                        id: flashTimer
                        interval: 1200
                        onTriggered: card.copiedMsg = ""
                    }

                    function flash(msg) {
                        card.copiedMsg = msg;
                        flashTimer.restart();
                    }

                    HoverHandler { id: cardHover }

                    ColumnLayout {
                        id: cardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10

                        // Header row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                height: 22
                                Layout.preferredWidth: badgeTxt.implicitWidth + 14
                                radius: 4
                                color: Theme.alpha(Theme.accentSolid, 0.18)
                                border.width: 1
                                border.color: Theme.accentSolid
                                Text {
                                    id: badgeTxt
                                    anchors.centerIn: parent
                                    text: card.copiedMsg !== "" ? card.copiedMsg : card.kind.toUpperCase()
                                    color: Theme.accentSolid
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: card.title
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "×"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 18
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.dismiss(card.cid)
                                }
                            }
                        }

                        // Enlarged Screenshot thumbnail
                        Rectangle {
                            visible: card.kind === "shot" && card.file !== ""
                            Layout.fillWidth: true
                            Layout.preferredHeight: 196
                            radius: 6
                            color: Theme.bgPanel
                            border.width: 1
                            border.color: Theme.borderAccent
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: 3
                                source: (card.kind === "shot" && card.file !== "") ? root.fileUrl(card.file) : ""
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                cache: false
                            }
                        }

                        // Subtitle
                        Text {
                            visible: card.sub !== ""
                            Layout.fillWidth: true
                            text: card.sub
                            color: Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideMiddle
                        }

                        // Action buttons for SHOT (PIN / COPY / OPEN)
                        RowLayout {
                            visible: card.kind === "shot"
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: [
                                    { act: "pin",  label: "PIN",  accent: true },
                                    { act: "copy", label: "COPY", accent: false },
                                    { act: "open", label: "OPEN", accent: false }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 32
                                    radius: 5
                                    color: modelData.accent
                                        ? (bHov.hovered ? Theme.text : Theme.accentSolid)
                                        : (bHov.hovered ? Theme.alpha(Theme.accentSolid, 0.2) : Theme.bgCard)
                                    border.width: 1
                                    border.color: modelData.accent ? Theme.accentSolid : (bHov.hovered ? Theme.accentSolid : Theme.borderAccent)

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: modelData.accent ? Theme.bgPanel : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.bold: modelData.accent
                                    }

                                    HoverHandler { id: bHov }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (modelData.act === "pin") {
                                                root.pinRequested(card.file, card.imgW, card.imgH);
                                                root.dismiss(card.cid);
                                            } else if (modelData.act === "copy") {
                                                root.copyImageRequested(card.file);
                                                card.flash("COPIED");
                                            } else if (modelData.act === "open") {
                                                root.openPathRequested(card.file);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Action buttons for VIDEO recording
                        RowLayout {
                            visible: card.kind === "video"
                            Layout.fillWidth: true
                            spacing: 8
                            Rectangle {
                                Layout.fillWidth: true; height: 32; radius: 5
                                color: Theme.accentSolid
                                Text { anchors.centerIn: parent; text: "OPEN VIDEO"; color: Theme.bgPanel; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openPathRequested(card.file)
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; height: 32; radius: 5
                                color: Theme.bgCard; border.width: 1; border.color: Theme.borderAccent
                                Text { anchors.centerIn: parent; text: "EXPORT GIF"; color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.makeGifRequested(card.file); card.flash("GIF..."); }
                                }
                            }
                        }
                    }
                }
            }
        }

        mask: Region {
            Region { item: cardWin.slot(0) }
            Region { item: cardWin.slot(1) }
            Region { item: cardWin.slot(2) }
            Region { item: cardWin.slot(3) }
        }
    }
}
