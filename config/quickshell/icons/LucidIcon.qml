// ~/.config/quickshell/icons/LucidIcon.qml
// Google Material Symbols Rounded SVG vector icon ported from lucid.
// Supports smooth animated outline (fill: 0) -> filled (fill: 1) morphing
// and 8x MSAA geometry rendering at any pixel size.
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import ".."
import "SymbolPaths.js" as Symbols

Item {
    id: icon

    property string name: ""
    property real size: 16
    property real fill: 0
    property color color: Theme.text
    property bool animateFill: true
    property bool animateColor: true

    readonly property var paths: Symbols.p[icon.name] || null
    readonly property bool valid: icon.paths !== null
    property real _fill: Math.max(0, Math.min(1, icon.fill))

    readonly property real _scale: {
        let k = 1;
        for (let p = icon.parent; p; p = p.parent)
            k *= p.scale;
        return k;
    }
    readonly property real _zoom: icon._scale < 1.1 ? 1 : Math.ceil(icon._scale * 4) / 4

    implicitWidth: Math.round(icon.size)
    implicitHeight: Math.round(icon.size)
    width: Math.round(icon.size)
    height: Math.round(icon.size)

    layer.enabled: icon.paths !== null && icon.width > 0 && icon.height > 0
    layer.samples: 8
    layer.smooth: Math.abs(icon._scale - 1) > 0.001
    layer.textureSize: icon._zoom === 1
        ? Qt.size(0, 0)
        : Qt.size(
            Math.ceil(icon.width * icon._zoom * Screen.devicePixelRatio),
            Math.ceil(icon.height * icon._zoom * Screen.devicePixelRatio)
        )

    Behavior on _fill {
        enabled: icon.animateFill
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    Behavior on color {
        enabled: icon.animateColor
        ColorAnimation {
            duration: 120
        }
    }

    Shape {
        visible: icon.paths !== null
        width: 24
        height: 24
        preferredRendererType: Shape.GeometryRenderer
        transform: Scale {
            xScale: icon.width / 24
            yScale: icon.height / 24
        }

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: icon._fill >= 0.999
                ? "transparent"
                : Qt.rgba(icon.color.r, icon.color.g, icon.color.b, icon.color.a * (1 - icon._fill))

            PathSvg {
                path: icon.paths ? icon.paths[0] : ""
            }
        }

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: icon._fill <= 0.001
                ? "transparent"
                : Qt.rgba(icon.color.r, icon.color.g, icon.color.b, icon.color.a * icon._fill)

            PathSvg {
                path: icon.paths && icon._fill > 0.001 ? icon.paths[1] : ""
            }
        }
    }
}
