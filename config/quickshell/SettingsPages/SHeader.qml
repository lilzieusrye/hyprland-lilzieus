// ~/.config/quickshell/SettingsPages/SHeader.qml
// Unified page title + concise subtitle + optional right-side action slot for all Settings pages.
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: hdr
    property string title: ""
    property string subtitle: ""
    default property alias actions: actionRow.data

    width: parent ? parent.width : 400
    height: col.implicitHeight + 12

    RowLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            Text {
                text: hdr.title
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 16
                font.bold: true
                font.letterSpacing: 0.6
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                visible: hdr.subtitle !== ""
                text: hdr.subtitle
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        Row {
            id: actionRow
            spacing: 8
            Layout.alignment: Qt.AlignVCenter
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.border
    }
}
