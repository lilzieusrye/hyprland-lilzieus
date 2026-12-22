// ~/.config/quickshell/SettingsPages/SSwitch.qml
// Smooth pill toggle switch shared across all Settings pages.
import QtQuick
import ".."

Rectangle {
    id: sw
    property bool checked: false
    property bool interactive: false
    signal toggled(bool nextVal)

    readonly property bool _lightAccent: (0.2126 * Theme.accentSolid.r + 0.7152 * Theme.accentSolid.g + 0.0722 * Theme.accentSolid.b) > 0.62

    width: 44
    height: 24
    radius: 12
    color: sw.checked
        ? Theme.accentSolid
        : (swMa.containsMouse && sw.interactive ? Theme.alpha(Theme.text, 0.20) : Theme.alpha(Theme.text, 0.14))
    border.width: 1
    border.color: sw.checked
        ? Theme.alpha(Theme.accentSolid, 0.85)
        : (swMa.containsMouse && sw.interactive ? Theme.alpha(Theme.text, 0.26) : Theme.alpha(Theme.text, 0.14))

    Behavior on color { ColorAnimation { duration: 150 } }
    Behavior on border.color { ColorAnimation { duration: 150 } }

    // Smooth circular thumb
    Rectangle {
        width: (swMa.pressed && sw.interactive) ? 20 : 18
        height: 18
        radius: 9
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? (parent.width - width - 3) : 3
        color: sw.checked
            ? (sw._lightAccent ? Theme._bgBase : "#ffffff")
            : Theme.alpha(Theme.text, 0.86)

        Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 140 } }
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
