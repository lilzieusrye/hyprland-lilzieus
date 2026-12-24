// ~/.config/quickshell/SettingsPages/SmoothWheel.qml
// Smooth 100Hz-friendly wheel scrolling for Flickable containers.
// - Discrete mouse wheel notches animate smoothly with OutCubic easing and target accumulation.
// - High-resolution touchpad scrolling applies directly 1:1 with zero added latency.
import QtQuick

WheelHandler {
    id: handler

    property var flickable: null
    property real wheelStepFactor: 0.85
    property int animDuration: 140
    property real _targetY: 0

    readonly property var _fl: flickable
        ? flickable
        : ((parent && parent.contentY !== undefined)
            ? parent
            : ((parent && parent.parent && parent.parent.contentY !== undefined)
                ? parent.parent
                : null))

    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    orientation: Qt.Vertical

    property NumberAnimation _scrollAnim: NumberAnimation {
        target: handler._fl
        property: "contentY"
        duration: handler.animDuration
        easing.type: Easing.OutCubic
    }

    property Connections _flickConn: Connections {
        target: handler._fl
        enabled: handler._fl !== null
        ignoreUnknownSignals: true
        function onDraggingChanged() {
            if (handler._fl && handler._fl.dragging) {
                handler._scrollAnim.stop()
                handler._targetY = handler._fl.contentY
            }
        }
        function onMovingChanged() {
            if (handler._fl && !handler._fl.moving && !handler._scrollAnim.running)
                handler._targetY = handler._fl.contentY
        }
    }

    onWheel: function(event) {
        const fl = handler._fl
        if (!fl) return
        const maxY = Math.max(0, fl.contentHeight - fl.height)
        if (maxY <= 0) {
            event.accepted = true
            return
        }

        // High-res touchpad gesture: track pixels 1:1 immediately
        const isTouchpad = event.device && event.device.type === PointerDevice.TouchPad
        if (isTouchpad && event.pixelDelta && event.pixelDelta.y !== 0) {
            handler._scrollAnim.stop()
            const nextPx = Math.max(0, Math.min(maxY, fl.contentY - event.pixelDelta.y))
            fl.contentY = nextPx
            handler._targetY = nextPx
            event.accepted = true
            return
        }

        // Discrete mouse wheel tick: smoothly glide to accumulated target
        const dy = event.angleDelta ? event.angleDelta.y : 0
        if (dy === 0) return

        const base = handler._scrollAnim.running ? handler._targetY : fl.contentY
        const next = Math.max(0, Math.min(maxY, base - dy * handler.wheelStepFactor))
        if (Math.abs(next - fl.contentY) < 0.5) {
            handler._scrollAnim.stop()
            handler._targetY = fl.contentY
            event.accepted = true
            return
        }
        handler._targetY = next
        handler._scrollAnim.stop()
        handler._scrollAnim.from = fl.contentY
        handler._scrollAnim.to = next
        handler._scrollAnim.start()
        event.accepted = true
    }
}
