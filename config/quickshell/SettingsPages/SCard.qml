// ~/.config/quickshell/SettingsPages/SCard.qml
// Shared Sci-Fi tactical card frame with top-left accent corner pip.
import QtQuick
import ".."

Rectangle {
    id: card
    readonly property bool isCard: true
    default property alias contentData: cardColumn.data
    property alias spacing: cardColumn.spacing

    width: parent ? parent.width : 400
    height: cardColumn.implicitHeight + 32
    radius: 4
    color: Theme.alpha(Theme.bgCard, 0.68)
    border.width: 1
    border.color: Theme.alpha(Theme.accentSolid, 0.22)

    // Tactical corner bracket pip (top-left)
    Rectangle { x: 0; y: 0; width: 18; height: 2; color: Theme.accentSolid }
    Rectangle { x: 0; y: 0; width: 2; height: 12; color: Theme.accentSolid }

    Column {
        id: cardColumn
        x: 16; y: 16
        width: parent.width - 32
        spacing: 13
    }
}
