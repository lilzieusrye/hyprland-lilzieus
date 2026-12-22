// ~/.config/quickshell/SettingsPages/SCard.qml
// Shared soft glass card container across Settings pages.
import QtQuick
import ".."

Rectangle {
    id: card
    readonly property bool isCard: true
    default property alias contentData: cardColumn.data
    property alias spacing: cardColumn.spacing

    width: parent ? parent.width : 400
    height: cardColumn.implicitHeight + 36
    radius: 16
    color: Theme.alpha(Theme.bgCard, 0.72)
    border.width: 1
    border.color: Theme.alpha(Theme.text, 0.08)

    Column {
        id: cardColumn
        x: 18; y: 18
        width: parent.width - 36
        spacing: 14
    }
}
