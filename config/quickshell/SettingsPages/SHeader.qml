// ~/.config/quickshell/SettingsPages/SHeader.qml
// Clean Sci-Fi Tactical Header: accent vertical bar, bold monospace title, subtitle, action slot, reticle rule.
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: hdr
    property string title: ""
    property string subtitle: ""
    default property alias actions: actionRow.data

    readonly property string displayTitle: String(hdr.title || "").trim().toUpperCase()

    width: parent ? parent.width : 400
    height: col.implicitHeight + 18

    RowLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        // Vertical glowing tactical slash bar
        Rectangle {
            Layout.preferredWidth: 4
            Layout.preferredHeight: Math.max(24, titleCol.implicitHeight - 2)
            Layout.alignment: Qt.AlignVCenter
            radius: 1
            color: Theme.accentSolid

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 6
                color: Theme.accent2
                opacity: 0.75
            }
        }

        ColumnLayout {
            id: titleCol
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: hdr.displayTitle
                color: Theme.text
                font.family: Theme.monoFont
                font.pixelSize: 19
                font.bold: true
                font.letterSpacing: 1.4
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                visible: hdr.subtitle !== ""
                text: hdr.subtitle
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 12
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

    // Bottom technical reticle divider
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 7

        Rectangle {
            anchors.left: parent.left
            anchors.right: endDiamond.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Theme.alpha(Theme.text, 0.11)
        }

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 56
            height: 2
            color: Theme.accentSolid
        }

        Rectangle {
            x: 62
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 2
            color: Theme.alpha(Theme.accentSolid, 0.45)
        }

        Rectangle {
            id: endDiamond
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            width: 5; height: 5
            rotation: 45
            color: "transparent"
            border.width: 1
            border.color: Theme.alpha(Theme.accentSolid, 0.65)
        }
    }
}
