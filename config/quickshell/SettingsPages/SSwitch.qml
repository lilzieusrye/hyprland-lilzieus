// ~/.config/quickshell/SettingsPages/SSwitch.qml
// Tactile Sci-Fi Circuit Breaker toggle switch shared across all Settings pages.
import QtQuick
import ".."

Rectangle {
    id: sw
    property bool checked: false
    property bool interactive: false
    signal toggled(bool nextVal)

    width: 46
    height: 22
    radius: 3
    color: sw.checked
        ? Theme.alpha(Theme.accentSolid, 0.22)
        : (swMa.containsMouse && sw.interactive ? Theme.alpha(Theme.text, 0.11) : Theme.alpha(Theme.text, 0.06))
    border.width: 1
    border.color: sw.checked
        ? Theme.accentSolid
        : (swMa.containsMouse && sw.interactive ? Theme.alpha(Theme.text, 0.28) : Theme.alpha(Theme.text, 0.16))

    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Recessed state markers ("I" on left when active, "0" on right when off)
    Text {
        anchors.left: parent.left
        anchors.leftMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        text: "I"
        color: Theme.accentSolid
        opacity: sw.checked ? 0.95 : 0.0
        font.family: Theme.monoFont
        font.pixelSize: 9
        font.bold: true
        Behavior on opacity { NumberAnimation { duration: 110 } }
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: "0"
        color: Theme.textFaint
        opacity: sw.checked ? 0.0 : 0.85
        font.family: Theme.monoFont
        font.pixelSize: 9
        font.bold: true
        Behavior on opacity { NumberAnimation { duration: 110 } }
    }

    // Angular sliding actuator block with precision center grip notch
    Rectangle {
        width: 18
        height: 16
        radius: 2
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? (parent.width - width - 3) : 3
        color: sw.checked ? Theme.accentSolid : Theme.alpha(Theme.text, 0.72)

        Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }

        // Dual micro tactical grip slits
        Row {
            anchors.centerIn: parent
            spacing: 2
            Rectangle {
                width: 1; height: 8
                color: sw.checked ? Theme._bgBase : Theme.bgCard
                opacity: 0.7
            }
            Rectangle {
                width: 1; height: 8
                color: sw.checked ? Theme._bgBase : Theme.bgCard
                opacity: 0.7
            }
        }
    }

    MouseArea {
        id: swMa
        visible: sw.interactive
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
