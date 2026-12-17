// ~/.config/quickshell/dock/DockFlare.qml
// Concave quarter-ellipse fillet connecting the notch dock smoothly to the bottom screen edge.
import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: flare

    property bool mirrored: false
    property int size: 36
    property int depth: 36
    property color fillColor: Theme.bg

    implicitWidth: flare.size
    implicitHeight: flare.depth
    width: flare.size
    height: flare.depth
    visible: flare.size > 0 && flare.depth > 0

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        transform: Scale {
            xScale: flare.mirrored ? -1 : 1
            origin.x: flare.width / 2
        }

        ShapePath {
            strokeWidth: 0
            fillColor: flare.fillColor
            startX: flare.size
            startY: 0

            PathArc {
                x: 0
                y: flare.depth
                radiusX: flare.size
                radiusY: flare.depth
                direction: PathArc.Clockwise
            }

            PathLine {
                x: flare.size
                y: flare.depth
            }

            PathLine {
                x: flare.size
                y: 0
            }
        }
    }
}
