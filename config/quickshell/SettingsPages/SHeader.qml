// ~/.config/quickshell/SettingsPages/SHeader.qml
// Soft Modern Page Header: rounded accent pill bar, friendly Title Case heading, subtitle, action slot.
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: hdr
    property string title: ""
    property string subtitle: ""
    default property alias actions: actionRow.data

    function formatTitle(raw) {
        const s = String(raw || "").trim()
        if (s === "") return ""
        // Convert ALL-CAPS headings to friendly Title Case while keeping acronyms
        if (s === s.toUpperCase() && s !== s.toLowerCase()) {
            const keep = { "UI": true, "GPU": true, "CPU": true, "RAM": true, "MP4": true, "IP": true, "I/O": true, "BT": true }
            return s.split(/\s+/).map(w => {
                if (keep[w]) return w
                if (w === "&") return "&"
                return w.charAt(0).toUpperCase() + w.slice(1).toLowerCase()
            }).join(" ")
        }
        return s
    }

    readonly property string displayTitle: formatTitle(hdr.title)

    width: parent ? parent.width : 400
    height: col.implicitHeight + 18

    RowLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 12

        // Soft vertical rounded accent pill
        Rectangle {
            Layout.preferredWidth: 4
            Layout.preferredHeight: Math.max(24, titleCol.implicitHeight - 2)
            Layout.alignment: Qt.AlignVCenter
            radius: 2
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.accentSolid }
                GradientStop { position: 1.0; color: Theme.alpha(Theme.accent2, 0.7) }
            }
        }

        ColumnLayout {
            id: titleCol
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: hdr.displayTitle
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 20
                font.bold: true
                font.letterSpacing: 0.2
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

    // Soft minimalist bottom hairline with rounded accent accentuation
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 6

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            radius: 0.5
            color: Theme.alpha(Theme.text, 0.08)
        }

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 3
            radius: 1.5
            color: Theme.alpha(Theme.accentSolid, 0.78)
        }
    }
}
