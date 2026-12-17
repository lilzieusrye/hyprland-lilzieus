// ~/.config/quickshell/SettingsPages/SSwitch.qml
// Crisp animated pill toggle switch shared across all Settings pages.
import QtQuick
import ".."

Rectangle {
    id: sw
    property bool checked: false
    property bool interactive: false
    signal toggled(bool nextVal)

    width: 38
    height: 20
    radius: 10
    color: sw.checked ? Theme.accentSolid : Theme.trackBg
    border.width: 1
    border.color: sw.checked ? Theme.accentSolid : Theme.borderAccent

    Behavior on color { ColorAnimation { duration: 130 } }
    Behavior on border.color { ColorAnimation { duration: 130 } }

    Rectangle {
        width: 14
        height: 14
        radius: 7
        y: 2
        x: sw.checked ? 20 : 2
        color: sw.checked ? Theme._bgBase : Theme.textDim
        Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 130 } }
    }

    MouseArea {
        visible: sw.interactive
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
