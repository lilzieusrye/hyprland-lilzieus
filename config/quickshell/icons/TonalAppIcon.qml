// ~/.config/quickshell/icons/TonalAppIcon.qml
// Renders one slot from lucid's Gravity tonal icon set on a 48x48 vector grid,
// dynamically recolored to Theme.qml with smooth hover micro-motion.
import QtQuick
import QtQuick.Shapes
import QtQuick.Window

Item {
    id: icon

    property string slot: ""
    property real size: 32
    property bool hovered: false
    property real scaleHint: 1

    readonly property var parts: LucidAppIcons.parts(icon.slot)
    readonly property bool valid: icon.parts.length > 0
    readonly property int _palVer: LucidAppIcons.paletteVersion

    readonly property real _scale: {
        let k = 1;
        for (let p = icon; p; p = p.parent)
            k *= p.scale;
        return k;
    }

    implicitWidth: Math.round(icon.size)
    implicitHeight: Math.round(icon.size)
    width: Math.round(icon.size)
    height: Math.round(icon.size)

    Item {
        id: canvas

        readonly property real pad: Math.ceil(icon.size * 0.16)

        x: -canvas.pad
        y: -canvas.pad
        width: Math.ceil(icon.size) + 2 * canvas.pad
        height: Math.ceil(icon.size) + 2 * canvas.pad
        layer.enabled: icon.valid && icon.width > 0
        layer.samples: 8
        layer.smooth: Math.abs(icon._scale - 1) > 0.001
        layer.textureSize: icon.scaleHint > 1
            ? Qt.size(
                Math.ceil(canvas.width * icon.scaleHint * Screen.devicePixelRatio),
                Math.ceil(canvas.height * icon.scaleHint * Screen.devicePixelRatio)
            )
            : Qt.size(0, 0)

        Item {
            x: canvas.pad
            y: canvas.pad
            width: 48
            height: 48
            scale: icon.size / 48
            transformOrigin: Item.TopLeft

            Repeater {
                model: icon.parts

                delegate: Shape {
                    id: part

                    required property var modelData
                    readonly property bool graded: part.modelData.grad !== undefined
                    readonly property var hv: part.modelData.hover || null
                    readonly property bool live: icon.hovered && part.hv !== null

                    width: 48
                    height: 48
                    opacity: part.modelData.opacity !== undefined ? part.modelData.opacity : 1
                    preferredRendererType: Shape.GeometryRenderer

                    transform: [
                        Scale {
                            origin.x: part.hv ? part.hv.ox : 24
                            origin.y: part.hv ? part.hv.oy : 24
                            xScale: part.live ? part.hv.sx : 1
                            yScale: part.live ? part.hv.sy : 1
                            Behavior on xScale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on yScale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        },
                        Rotation {
                            origin.x: part.hv ? part.hv.ox : 24
                            origin.y: part.hv ? part.hv.oy : 24
                            angle: part.live ? part.hv.rot : 0
                            Behavior on angle { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        },
                        Translate {
                            x: part.live ? part.hv.dx : 0
                            y: part.live ? part.hv.dy : 0
                            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        }
                    ]

                    ShapePath {
                        strokeWidth: -1
                        strokeColor: "transparent"
                        fillRule: ShapePath.WindingFill
                        fillColor: {
                            void icon._palVer;
                            return LucidAppIcons.tone(part.graded ? part.modelData.stops[0][1] : part.modelData.fill);
                        }
                        fillGradient: part.graded ? shade : null

                        PathSvg {
                            path: part.modelData.d || ""
                        }
                    }

                    LinearGradient {
                        id: shade
                        x1: part.graded ? part.modelData.grad[0] : 0
                        y1: part.graded ? part.modelData.grad[1] : 0
                        x2: part.graded ? part.modelData.grad[2] : 0
                        y2: part.graded ? part.modelData.grad[3] : 48

                        GradientStop {
                            position: 0
                            color: {
                                void icon._palVer;
                                return part.graded ? LucidAppIcons.tone(part.modelData.stops[0][1]) : "transparent";
                            }
                        }
                        GradientStop {
                            position: 1
                            color: {
                                void icon._palVer;
                                return part.graded ? LucidAppIcons.tone(part.modelData.stops[1][1]) : "transparent";
                            }
                        }
                    }
                }
            }
        }
    }
}
