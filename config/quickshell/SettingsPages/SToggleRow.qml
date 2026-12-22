// ~/.config/quickshell/SettingsPages/SToggleRow.qml
// Shared interactive toggle row across Settings pages.
// Supports both rich 2-line rows (title + desc, height 60) and compact 1-line grid cells (compact: true, label, height 40).
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: rowRoot
    property string title: ""
    property string desc: ""
    property string label: ""
    property bool checked: false
    property bool compact: false
    signal toggled(bool nextVal)

    readonly property string effectiveTitle: title !== "" ? title : label

    width: parent ? (compact ? (parent.cellWidth ?? parent.width) : parent.width) : 320
    height: compact ? 40 : 60
    radius: compact ? 3 : 4
    opacity: enabled ? 1.0 : 0.4
    color: compact
        ? (rowMouse.containsMouse ? Theme.alpha(Theme.text, 0.065) : Theme.alpha(Theme.text, 0.03))
        : Theme.alpha(Theme.bgCard, 0.72)
    border.width: 1
    border.color: compact
        ? (rowRoot.checked ? Theme.alpha(Theme.accentSolid, 0.42) : Theme.alpha(Theme.text, 0.075))
        : (rowMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.35) : Theme.alpha(Theme.text, 0.08))

    Behavior on color { ColorAnimation { duration: 110 } }
    Behavior on border.color { ColorAnimation { duration: 110 } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: rowRoot.compact ? 12 : 16
        anchors.rightMargin: rowRoot.compact ? 10 : 16
        spacing: rowRoot.compact ? 8 : 14

        ColumnLayout {
            Layout.fillWidth: true
            spacing: rowRoot.compact ? 0 : 2

            Text {
                text: rowRoot.effectiveTitle
                color: rowRoot.compact
                    ? (rowRoot.checked ? Theme.text : Theme.textDim)
                    : Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: rowRoot.compact ? 11 : 13
                font.bold: true
                font.letterSpacing: rowRoot.compact ? 0.3 : 0
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                visible: !rowRoot.compact && rowRoot.desc !== ""
                text: rowRoot.desc
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        SSwitch {
            checked: rowRoot.checked
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: rowRoot.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: rowRoot.toggled(!rowRoot.checked)
    }
}
