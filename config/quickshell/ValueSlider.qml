import QtQuick

// Precision Sci-Fi Telemetry Fader shared across Settings pages.
//
// Two layouts:
//   stacked (default)         inline: true  (for use inside a Row, e.g. volume rows)
//   LABEL ......... [ 0.85 ]  ────[|]──── [ 0.85 ]
//   ───[|]──────────────────
//
// Preserves full keyboard, undo/redo, and inline numeric edit APIs.
Item {
    id: sl

    // ---- data ----
    property string label: ""
    property real from: 0
    property real to: 1
    property real step: 1
    property real value: 0

    // ---- display ----
    property string unit: ""
    property real displayScale: 1
    property int decimals: 0
    property string zeroText: ""
    property string displayText: ""

    // ---- layout ----
    property bool inline: false
    property real valueWidth: 56
    property int valueFontSize: Theme.textSizeSmall

    // ---- behaviour ----
    property bool keyboardAdjust: true
    property bool undoKeys: true
    property int undoLimit: 100
    property bool editing: false

    // ---- look (tweak per use) ----
    property color accentColor: Theme.accentSolid
    property color valueColor: Theme.text

    signal moved(real v)
    signal committed(real v)
    signal editFinished()
    signal escapePressed()

    readonly property real ratio: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0
    readonly property bool canUndo: _undo.length > 0
    readonly property bool canRedo: _redo.length > 0
    readonly property bool dragging: _dragging

    // internal undo state
    property var _undo: []
    property var _redo: []
    property bool _applying: false
    property bool _dragging: false
    property bool _dragPushed: false

    width: parent.cellWidth ?? parent.width
    height: inline ? 30 : 44
    opacity: enabled ? 1.0 : 0.4
    activeFocusOnTab: keyboardAdjust || undoKeys

    // ------------------------------------------------------------------
    // Logic
    // ------------------------------------------------------------------

    function clampSnap(v) {
        v = Math.max(from, Math.min(to, v))
        if (step > 0) v = +(Math.round(v / step) * step).toFixed(3)
        return Math.max(from, Math.min(to, v))
    }

    function record() {
        if (_applying) return
        if (_dragging) {
            if (_dragPushed) return
            _dragPushed = true
        }
        _undo.push(value)
        if (_undo.length > undoLimit) _undo.shift()
        _redo = []
        _undo = _undo
    }

    function emitIfChanged(v) {
        v = clampSnap(v)
        if (v === value) return
        record()
        moved(v)
    }

    function emitCommitted(v) {
        v = clampSnap(v)
        if (v === value) return
        record()
        moved(v)
        committed(v)
    }

    function undo() {
        if (_undo.length === 0) return
        const prev = _undo.pop()
        _redo.push(value)
        _undo = _undo; _redo = _redo
        _applying = true
        moved(prev); committed(prev)
        _applying = false
    }

    function redo() {
        if (_redo.length === 0) return
        const next = _redo.pop()
        _undo.push(value)
        _undo = _undo; _redo = _redo
        _applying = true
        moved(next); committed(next)
        _applying = false
    }

    function startEdit() {
        if (!enabled) return
        valueEdit.text = (value * displayScale).toFixed(decimals)
        editing = true
        valueEdit.forceActiveFocus()
        valueEdit.selectAll()
    }

    function commitEdit() {
        if (!editing) return
        editing = false
        const raw = parseFloat(valueEdit.text.replace(",", "."))
        if (isNaN(raw)) return
        emitCommitted(raw / (displayScale !== 0 ? displayScale : 1))
    }

    function cancelEdit() {
        editing = false
    }

    Keys.onPressed: event => {
        if (editing || !enabled) return

        if (event.key === Qt.Key_Escape) {
            escapePressed()
            event.accepted = true
            return
        }

        if (undoKeys && (event.modifiers & Qt.ControlModifier)) {
            if (event.key === Qt.Key_Z && (event.modifiers & Qt.ShiftModifier)) {
                redo(); event.accepted = true; return
            }
            if (event.key === Qt.Key_Z) { undo(); event.accepted = true; return }
            if (event.key === Qt.Key_Y) { redo(); event.accepted = true; return }
        }

        if (!keyboardAdjust) return
        const s = step > 0 ? step : (to - from) / 100
        switch (event.key) {
        case Qt.Key_Left:     emitCommitted(value - s);      break
        case Qt.Key_Right:    emitCommitted(value + s);      break
        case Qt.Key_PageDown: emitCommitted(value - s * 10); break
        case Qt.Key_PageUp:   emitCommitted(value + s * 10); break
        case Qt.Key_Home:     emitCommitted(from);           break
        case Qt.Key_End:      emitCommitted(to);             break
        case Qt.Key_Return:
        case Qt.Key_Enter:    startEdit();                   break
        default: return
        }
        event.accepted = true
    }

    // ------------------------------------------------------------------
    // Technical Label + Monospace Telemetry Readout
    // ------------------------------------------------------------------

    Text {
        visible: !sl.inline
        anchors.left: parent.left
        anchors.right: valueBox.left
        anchors.rightMargin: 8
        y: 3
        elide: Text.ElideRight
        text: sl.label
        color: Theme.textDim
        font.family: Theme.monoFont
        font.pixelSize: 10
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }

    Item {
        id: valueBox
        anchors.right: parent.right
        y: sl.inline ? Math.round((sl.height - height) / 2) : 0
        width: sl.inline ? sl.valueWidth
                         : Math.max(50, (sl.editing ? Math.max(60, valueText.implicitWidth + 16) : valueText.implicitWidth + 16))
        height: 21

        Rectangle {
            anchors.fill: parent
            radius: 3
            color: sl.editing
                ? Theme.alpha(sl.accentColor, 0.18)
                : (valueMouse.containsMouse ? Theme.alpha(sl.accentColor, 0.12) : Theme.alpha(Theme.text, 0.055))
            border.width: 1
            border.color: sl.editing
                ? sl.accentColor
                : (valueMouse.containsMouse ? Theme.alpha(sl.accentColor, 0.55) : Theme.alpha(Theme.text, 0.11))
            Behavior on color { ColorAnimation { duration: 90 } }
            Behavior on border.color { ColorAnimation { duration: 90 } }

            // Left micro accent notch
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 2
                radius: 1
                color: sl.editing || sl._dragging ? sl.accentColor : Theme.alpha(sl.accentColor, 0.5)
            }
        }

        Text {
            id: valueText
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            visible: !sl.editing
            text: sl.displayText !== "" ? sl.displayText
                  : (sl.zeroText !== "" && sl.value === 0)
                  ? sl.zeroText
                  : (sl.value * sl.displayScale).toFixed(sl.decimals) + sl.unit
            color: (valueMouse.containsMouse || sl._dragging) ? sl.accentColor : sl.valueColor
            font.family: Theme.monoFont
            font.pixelSize: 10
            font.bold: true
        }

        TextInput {
            id: valueEdit
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 5
            visible: sl.editing
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignHCenter
            selectByMouse: true
            inputMethodHints: Qt.ImhFormattedNumbersOnly
            color: sl.accentColor
            selectionColor: Theme.alpha(sl.accentColor, 0.32)
            selectedTextColor: Theme.text
            font.family: Theme.monoFont
            font.pixelSize: 10
            font.bold: true

            Keys.onReturnPressed: { sl.commitEdit(); sl.editFinished() }
            Keys.onEnterPressed:  { sl.commitEdit(); sl.editFinished() }
            Keys.onEscapePressed: { sl.cancelEdit(); sl.editFinished() }
            onActiveFocusChanged: if (!activeFocus) sl.commitEdit()
        }

        MouseArea {
            id: valueMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: sl.enabled && !sl.editing
            cursorShape: Qt.IBeamCursor
            onClicked: sl.startEdit()
        }
    }

    // ------------------------------------------------------------------
    // Precision Calibrated Track + Reticle Caliper Thumb
    // ------------------------------------------------------------------

    Item {
        id: trackWrap
        anchors.left: parent.left
        anchors.right: sl.inline ? valueBox.left : parent.right
        anchors.rightMargin: sl.inline ? 12 : 0
        y: sl.inline ? Math.round((sl.height - height) / 2) : 24
        height: 18

        // Micro calibration ticks (0%, 25%, 50%, 75%, 100%)
        Repeater {
            model: 5
            delegate: Rectangle {
                required property int index
                x: Math.round((index / 4) * (trackWrap.width - 1))
                anchors.bottom: parent.bottom
                width: 1
                height: (index === 0 || index === 2 || index === 4) ? 4 : 2
                color: (index / 4) <= sl.ratio ? Theme.alpha(sl.accentColor, 0.65) : Theme.alpha(Theme.text, 0.16)
            }
        }

        // Sharp recessed track channel
        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
            height: 4
            radius: 1
            color: Theme.alpha(Theme.text, 0.12)

            // Energy fill bar
            Rectangle {
                width: Math.max(2, knob.x + knob.width / 2)
                height: parent.height
                radius: 1
                color: sl.accentColor
            }

            // Focus/drag glow halo behind reticle
            Rectangle {
                visible: sl._dragging || sl.activeFocus
                width: knob.width + 8
                height: knob.height + 6
                radius: 3
                anchors.centerIn: knob
                color: Theme.alpha(sl.accentColor, sl._dragging ? 0.24 : 0.14)
            }

            // Tactical vertical caliper thumb
            Rectangle {
                id: knob
                width: (sl._dragging || trackMouse.containsMouse) ? 12 : 10
                height: (sl._dragging || trackMouse.containsMouse) ? 16 : 14
                radius: 2
                anchors.verticalCenter: parent.verticalCenter
                x: sl.ratio * (track.width - width)
                color: Theme.bgPanel
                border.width: 2
                border.color: sl.accentColor
                Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                // Bright center reticle core slit
                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: parent.height - 6
                    radius: 1
                    color: (sl._dragging || trackMouse.containsMouse) ? sl.accentColor : Theme.text
                }
            }
        }
    }

    MouseArea {
        id: trackMouse
        anchors.left: parent.left
        anchors.right: sl.inline ? valueBox.left : parent.right
        anchors.rightMargin: sl.inline ? 12 : 0
        y: sl.inline ? Math.round((sl.height - 24) / 2) : 20
        height: 24
        hoverEnabled: true
        preventStealing: true
        enabled: sl.enabled
        cursorShape: Qt.PointingHandCursor

        function apply(mx) {
            const usable = track.width - knob.width
            if (usable <= 0) return
            const r = Math.max(0, Math.min(1, (mx - knob.width / 2) / usable))
            sl.emitIfChanged(sl.from + r * (sl.to - sl.from))
        }

        onPressed: m => {
            if (sl.keyboardAdjust || sl.undoKeys) sl.forceActiveFocus()
            sl._dragging = true
            sl._dragPushed = false
            apply(m.x)
        }
        onPositionChanged: m => { if (pressed) apply(m.x) }
        onReleased: { sl.committed(sl.value); sl._dragging = false }
        onCanceled: sl._dragging = false
    }
}
