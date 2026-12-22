// ~/.config/quickshell/SettingsPages/ChamferBox.qml
// Hardware-accelerated 45-degree chamfered polygon frame for the Sci-Fi Settings HUD.
import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: box

    property real cutTL: 0
    property real cutTR: 12
    property real cutBL: 12
    property real cutBR: 0

    property color fillColor: Theme.alpha(Theme.bgPanel, 0.78)
    property color strokeColor: Theme.alpha(Theme.accentSolid, 0.28)
    property real strokeWidth: 1

    // Optional bright corner bracket accents (top-left & bottom-right)
    property bool cornerBrackets: false
    property real bracketLen: 12
    property color bracketColor: Theme.accentSolid

    readonly property real _w: Math.max(2, width)
    readonly property real _h: Math.max(2, height)
    readonly property real _maxC: Math.min(_w, _h) * 0.45
    readonly property real _tl: Math.min(cutTL, _maxC)
    readonly property real _tr: Math.min(cutTR, _maxC)
    readonly property real _bl: Math.min(cutBL, _maxC)
    readonly property real _br: Math.min(cutBR, _maxC)
    readonly property real _o: strokeWidth * 0.5

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: box.fillColor
            strokeColor: box.strokeWidth > 0 ? box.strokeColor : "transparent"
            strokeWidth: box.strokeWidth
            joinStyle: ShapePath.MiterJoin

            startX: box._o + box._tl
            startY: box._o

            PathLine { x: box._w - box._o - box._tr; y: box._o }
            PathLine { x: box._w - box._o;           y: box._o + box._tr }
            PathLine { x: box._w - box._o;           y: box._h - box._o - box._br }
            PathLine { x: box._w - box._o - box._br; y: box._h - box._o }
            PathLine { x: box._o + box._bl;          y: box._h - box._o }
            PathLine { x: box._o;                    y: box._h - box._o - box._bl }
            PathLine { x: box._o;                    y: box._o + box._tl }
            PathLine { x: box._o + box._tl;          y: box._o }
        }
    }

    // Crisp L-brackets on non-chamfered corners (TL & BR) for tactical HUD framing
    Item {
        visible: box.cornerBrackets
        anchors.fill: parent

        // Top-left bracket
        Rectangle {
            visible: box._tl === 0
            x: 0; y: 0
            width: box.bracketLen; height: 2
            color: box.bracketColor
        }
        Rectangle {
            visible: box._tl === 0
            x: 0; y: 0
            width: 2; height: box.bracketLen
            color: box.bracketColor
        }

        // Bottom-right bracket
        Rectangle {
            visible: box._br === 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: box.bracketLen; height: 2
            color: box.bracketColor
        }
        Rectangle {
            visible: box._br === 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 2; height: box.bracketLen
            color: box.bracketColor
        }
    }
}
