// ~/.config/quickshell/screenshot/ShotOverlay.qml
// Enlarged frozen-screen capture overlay: SHOT (Region / Window Snap / Screen + Markup + Pin) & RECORD.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: win

    property var ctl

    readonly property bool isMine: ctl.curScreen === screen.name
    readonly property string imgUrl: ctl.freezeSerial > 0
        ? ("file:///tmp/qs-screenshot-" + screen.name + ".png?v=" + ctl.freezeSerial)
        : ""
    readonly property real sf: freezeImg.implicitWidth > 0 ? (freezeImg.implicitWidth / Math.max(1, win.width)) : 1.0
    readonly property int px: Math.max(0, Math.min(Math.max(0, freezeImg.implicitWidth - 1), Math.floor(win.localMx * sf)))
    readonly property int py: Math.max(0, Math.min(Math.max(0, freezeImg.implicitHeight - 1), Math.floor(win.localMy * sf)))

    property real localMx: 0
    property real localMy: 0
    property bool pointerInside: false

    // Selection state (logical pixels on this monitor)
    property bool hasSelection: false
    property bool isDraggingSel: false
    property bool isMovingSel: false
    property real anchorX: 0
    property real anchorY: 0
    property real moveOffsetX: 0
    property real moveOffsetY: 0
    property real selX: 0
    property real selY: 0
    property real selW: 0
    property real selH: 0

    // Inline markup state: "select" | "pen" | "arrow" | "rect" | "highlight" | "blur"
    property string drawTool: "select"
    property string drawColor: "#ff2e55"
    property var marks: []
    property var activeMark: null
    property bool drawingNow: false

    readonly property var screenWinRects: ctl.windowRectsByScreen[screen.name] || []
    property var hoveredWinRect: null

    visible: ctl.overlayOpen
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "screenshot"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (ctl.overlayOpen && screen.name === ctl.focusScreen)
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function resetSelection() {
        hasSelection = false;
        isDraggingSel = false;
        isMovingSel = false;
        selX = 0; selY = 0; selW = 0; selH = 0;
        drawTool = "select";
        marks = [];
        activeMark = null;
        drawingNow = false;
        annotCanvas.requestPaint();
    }

    onVisibleChanged: {
        if (visible) {
            resetSelection();
            annotCanvas.loadImage(imgUrl);
            stageFocus.forceActiveFocus();
        } else {
            annotCanvas.unloadImage(imgUrl);
        }
    }

    onImgUrlChanged: {
        if (visible && imgUrl !== "") annotCanvas.loadImage(imgUrl);
    }

    function findWindowUnder(mx, my) {
        for (let i = 0; i < screenWinRects.length; i++) {
            const r = screenWinRects[i];
            if (mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h)
                return r;
        }
        return null;
    }

    function commitCapture(andPin) {
        if (!hasSelection || selW < 4 || selH < 4) return;
        const physX = Math.max(0, Math.round(selX * sf));
        const physY = Math.max(0, Math.round(selY * sf));
        const physW = Math.max(2, Math.round(selW * sf));
        const physH = Math.max(2, Math.round(selH * sf));

        if (ctl.mode === "shot") {
            if (marks.length > 0) {
                const tmpAnnot = "/tmp/qs-screenshot-annot.png";
                annotCanvas.save(tmpAnnot);
                ctl.finishShot(screen.name, physX, physY, physW, physH, selX, selY, selW, selH, tmpAnnot, andPin);
            } else {
                ctl.finishShot(screen.name, physX, physY, physW, physH, selX, selY, selW, selH, "", andPin);
            }
        } else if (ctl.mode === "record") {
            const mon = ctl.monitorGeomByScreen[screen.name] || { x: 0, y: 0 };
            const gx = Math.round(mon.x + selX);
            const gy = Math.round(mon.y + selY);
            const gw = Math.max(16, Math.round(selW) & ~1);
            const gh = Math.max(16, Math.round(selH) & ~1);
            ctl.startRegionRecord(screen.name, gx + "," + gy + " " + gw + "x" + gh);
        }
    }

    function captureWholeScreen(andPin) {
        const physW = freezeImg.implicitWidth > 0 ? freezeImg.implicitWidth : Math.round(win.width * sf);
        const physH = freezeImg.implicitHeight > 0 ? freezeImg.implicitHeight : Math.round(win.height * sf);
        if (ctl.mode === "shot") {
            ctl.finishShot(screen.name, 0, 0, physW, physH, 40, 40, Math.round(win.width * 0.45), Math.round(win.height * 0.45), "", andPin);
        } else if (ctl.mode === "record") {
            ctl.startMonitorRecord(screen.name);
        }
    }

    Item {
        id: stageFocus
        anchors.fill: parent
        focus: true

        Keys.onPressed: e => {
            const ctrl = (e.modifiers & Qt.ControlModifier) !== 0;
            if (e.key === Qt.Key_Escape) {
                if (win.hasSelection) win.resetSelection();
                else ctl.cancelOverlay();
                e.accepted = true;
                return;
            }
            if (e.key === Qt.Key_1) { ctl.mode = "shot"; win.resetSelection(); e.accepted = true; return; }
            if (e.key === Qt.Key_2) { ctl.mode = "record"; win.resetSelection(); e.accepted = true; return; }

            if (ctrl && e.key === Qt.Key_Z && win.marks.length > 0) {
                win.marks = win.marks.slice(0, win.marks.length - 1);
                annotCanvas.requestPaint();
                e.accepted = true;
                return;
            }
            if (e.key === Qt.Key_P && win.hasSelection && ctl.mode === "shot") {
                win.commitCapture(true);
                e.accepted = true;
                return;
            }
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                if (win.hasSelection) win.commitCapture(false);
                else if (ctl.target === "screen") win.captureWholeScreen(false);
                e.accepted = true;
                return;
            }
            if (e.key === Qt.Key_W) { ctl.target = "window"; win.resetSelection(); e.accepted = true; return; }
            if (e.key === Qt.Key_R) { ctl.target = "region"; win.resetSelection(); e.accepted = true; return; }
            if (e.key === Qt.Key_F) { win.captureWholeScreen(false); e.accepted = true; return; }
        }

        Image {
            id: freezeImg
            anchors.fill: parent
            source: win.visible ? win.imgUrl : ""
            cache: false
            smooth: false
            fillMode: Image.Stretch
        }

        readonly property real dimAlpha: 0.44
        readonly property bool hasCutout: win.hasSelection || (ctl.target === "window" && win.hoveredWinRect !== null)
        readonly property real cutX: win.hasSelection ? win.selX : (win.hoveredWinRect ? win.hoveredWinRect.x : 0)
        readonly property real cutY: win.hasSelection ? win.selY : (win.hoveredWinRect ? win.hoveredWinRect.y : 0)
        readonly property real cutW: win.hasSelection ? win.selW : (win.hoveredWinRect ? win.hoveredWinRect.w : 0)
        readonly property real cutH: win.hasSelection ? win.selH : (win.hoveredWinRect ? win.hoveredWinRect.h : 0)

        Rectangle { visible: !stageFocus.hasCutout; anchors.fill: parent; color: Qt.rgba(0, 0, 0, stageFocus.dimAlpha) }
        Rectangle { visible: stageFocus.hasCutout; x: 0; y: 0; width: parent.width; height: Math.max(0, stageFocus.cutY); color: Qt.rgba(0, 0, 0, stageFocus.dimAlpha) }
        Rectangle { visible: stageFocus.hasCutout; x: 0; y: stageFocus.cutY + stageFocus.cutH; width: parent.width; height: Math.max(0, parent.height - y); color: Qt.rgba(0, 0, 0, stageFocus.dimAlpha) }
        Rectangle { visible: stageFocus.hasCutout; x: 0; y: stageFocus.cutY; width: Math.max(0, stageFocus.cutX); height: stageFocus.cutH; color: Qt.rgba(0, 0, 0, stageFocus.dimAlpha) }
        Rectangle { visible: stageFocus.hasCutout; x: stageFocus.cutX + stageFocus.cutW; y: stageFocus.cutY; width: Math.max(0, parent.width - x); height: stageFocus.cutH; color: Qt.rgba(0, 0, 0, stageFocus.dimAlpha) }

        // Selection / Window-snap crisp border
        Rectangle {
            visible: stageFocus.hasCutout
            x: stageFocus.cutX - 1
            y: stageFocus.cutY - 1
            width: stageFocus.cutW + 2
            height: stageFocus.cutH + 2
            color: "transparent"
            border.width: 2
            border.color: ctl.mode === "record" ? Theme.danger : Theme.accentSolid

            Repeater {
                model: [
                    { cx: -4, cy: -4 },
                    { cx: stageFocus.cutW - 2, cy: -4 },
                    { cx: -4, cy: stageFocus.cutH - 2 },
                    { cx: stageFocus.cutW - 2, cy: stageFocus.cutH - 2 }
                ]
                delegate: Rectangle {
                    required property var modelData
                    x: modelData.cx; y: modelData.cy
                    width: 8; height: 8; radius: 1
                    color: ctl.mode === "record" ? Theme.danger : Theme.accentSolid
                }
            }
        }

        // Larger dimension / Window title pill
        Rectangle {
            visible: stageFocus.hasCutout && stageFocus.cutW > 12 && stageFocus.cutH > 12
            x: Math.max(10, Math.min(win.width - width - 10, stageFocus.cutX))
            y: stageFocus.cutY >= 36 ? (stageFocus.cutY - 34) : (stageFocus.cutY + 8)
            height: 28
            width: dimPillTxt.implicitWidth + 18
            radius: 5
            color: Theme.bgPanel
            border.width: 1
            border.color: ctl.mode === "record" ? Theme.danger : Theme.accentSolid

            Text {
                id: dimPillTxt
                anchors.centerIn: parent
                text: {
                    const wh = Math.round(stageFocus.cutW * win.sf) + " × " + Math.round(stageFocus.cutH * win.sf);
                    if (!win.hasSelection && win.hoveredWinRect && win.hoveredWinRect.title)
                        return wh + "  ·  " + win.hoveredWinRect.title.slice(0, 36);
                    return wh;
                }
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
            }
        }

        // Inline Markup Canvas
        Canvas {
            id: annotCanvas
            visible: win.hasSelection && ctl.mode === "shot"
            x: win.selX
            y: win.selY
            width: Math.max(1, Math.round(win.selW))
            height: Math.max(1, Math.round(win.selH))
            renderTarget: Canvas.Image
            z: 4

            function drawStroke(ctx, m) {
                if (!m) return;
                ctx.save();
                if (m.tool === "pen" && m.pts && m.pts.length > 1) {
                    ctx.strokeStyle = m.color;
                    ctx.lineWidth = 3.5;
                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    ctx.beginPath();
                    ctx.moveTo(m.pts[0].x, m.pts[0].y);
                    for (let i = 1; i < m.pts.length; i++) ctx.lineTo(m.pts[i].x, m.pts[i].y);
                    ctx.stroke();
                } else if (m.tool === "highlight" && m.pts && m.pts.length > 1) {
                    ctx.strokeStyle = m.color;
                    ctx.globalAlpha = 0.36;
                    ctx.lineWidth = 18;
                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    ctx.beginPath();
                    ctx.moveTo(m.pts[0].x, m.pts[0].y);
                    for (let i = 1; i < m.pts.length; i++) ctx.lineTo(m.pts[i].x, m.pts[i].y);
                    ctx.stroke();
                } else if (m.tool === "rect") {
                    ctx.strokeStyle = m.color;
                    ctx.lineWidth = 3.5;
                    const rx = Math.min(m.x1, m.x2), ry = Math.min(m.y1, m.y2);
                    ctx.strokeRect(rx, ry, Math.abs(m.x2 - m.x1), Math.abs(m.y2 - m.y1));
                } else if (m.tool === "arrow") {
                    ctx.strokeStyle = m.color;
                    ctx.fillStyle = m.color;
                    ctx.lineWidth = 3.5;
                    ctx.lineCap = "round";
                    ctx.beginPath();
                    ctx.moveTo(m.x1, m.y1);
                    ctx.lineTo(m.x2, m.y2);
                    ctx.stroke();
                    const ang = Math.atan2(m.y2 - m.y1, m.x2 - m.x1);
                    const head = 15;
                    ctx.beginPath();
                    ctx.moveTo(m.x2, m.y2);
                    ctx.lineTo(m.x2 - head * Math.cos(ang - 0.45), m.y2 - head * Math.sin(ang - 0.45));
                    ctx.lineTo(m.x2 - head * Math.cos(ang + 0.45), m.y2 - head * Math.sin(ang + 0.45));
                    ctx.closePath();
                    ctx.fill();
                } else if (m.tool === "blur") {
                    const bx = Math.min(m.x1, m.x2), by = Math.min(m.y1, m.y2);
                    const bw = Math.abs(m.x2 - m.x1), bh = Math.abs(m.y2 - m.y1);
                    if (bw > 2 && bh > 2) {
                        const cell = 10;
                        const loaded = isImageLoaded(win.imgUrl);
                        for (let yy = by; yy < by + bh; yy += cell) {
                            for (let xx = bx; xx < bx + bw; xx += cell) {
                                const cw = Math.min(cell, by + bh - yy);
                                const rw = Math.min(cell, bx + bw - xx);
                                if (loaded) {
                                    const sx = Math.max(0, Math.min(freezeImg.implicitWidth - 1, Math.floor((win.selX + xx + rw * 0.5) * win.sf)));
                                    const sy = Math.max(0, Math.min(freezeImg.implicitHeight - 1, Math.floor((win.selY + yy + cw * 0.5) * win.sf)));
                                    ctx.imageSmoothingEnabled = false;
                                    ctx.drawImage(win.imgUrl, sx, sy, 1, 1, xx, yy, rw, cw);
                                } else {
                                    ctx.fillStyle = ((Math.floor(xx / cell) + Math.floor(yy / cell)) % 2 === 0) ? "#222222" : "#3a3a3a";
                                    ctx.fillRect(xx, yy, rw, cw);
                                }
                            }
                        }
                    }
                }
                ctx.restore();
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                for (let i = 0; i < win.marks.length; i++) drawStroke(ctx, win.marks[i]);
                if (win.activeMark) drawStroke(ctx, win.activeMark);
            }
        }

        // Main pointer layer
        MouseArea {
            id: stageMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: win.isMovingSel ? Qt.ClosedHandCursor : Qt.CrossCursor

            onEntered: {
                win.pointerInside = true;
                ctl.curScreen = win.screen.name;
            }
            onExited: win.pointerInside = false

            onPressed: m => {
                ctl.curScreen = win.screen.name;
                win.localMx = m.x;
                win.localMy = m.y;

                if (m.button === Qt.RightButton) {
                    if (win.hasSelection) win.resetSelection();
                    else ctl.cancelOverlay();
                    return;
                }

                if (ctl.target === "screen") {
                    win.captureWholeScreen(false);
                    return;
                }

                if (ctl.target === "window") {
                    const wr = win.findWindowUnder(m.x, m.y);
                    if (wr) {
                        win.selX = wr.x; win.selY = wr.y;
                        win.selW = wr.w; win.selH = wr.h;
                        win.hasSelection = true;
                        win.commitCapture(false);
                    }
                    return;
                }

                const insideSel = win.hasSelection
                    && m.x >= win.selX && m.x <= win.selX + win.selW
                    && m.y >= win.selY && m.y <= win.selY + win.selH;

                if (insideSel && ctl.mode === "shot" && win.drawTool !== "select") {
                    win.drawingNow = true;
                    const lx = m.x - win.selX;
                    const ly = m.y - win.selY;
                    if (win.drawTool === "pen" || win.drawTool === "highlight") {
                        win.activeMark = { tool: win.drawTool, color: win.drawColor, pts: [{ x: lx, y: ly }] };
                    } else {
                        win.activeMark = { tool: win.drawTool, color: win.drawColor, x1: lx, y1: ly, x2: lx, y2: ly };
                    }
                    annotCanvas.requestPaint();
                    return;
                }

                if (insideSel && win.drawTool === "select") {
                    win.isMovingSel = true;
                    win.moveOffsetX = m.x - win.selX;
                    win.moveOffsetY = m.y - win.selY;
                    return;
                }

                win.resetSelection();
                win.isDraggingSel = true;
                win.anchorX = m.x;
                win.anchorY = m.y;
                win.selX = m.x;
                win.selY = m.y;
                win.selW = 0;
                win.selH = 0;
            }

            onPositionChanged: m => {
                ctl.curScreen = win.screen.name;
                win.localMx = m.x;
                win.localMy = m.y;

                if (ctl.target === "window") {
                    win.hoveredWinRect = win.findWindowUnder(m.x, m.y);
                }

                if (win.drawingNow && win.activeMark) {
                    const lx = Math.max(0, Math.min(win.selW, m.x - win.selX));
                    const ly = Math.max(0, Math.min(win.selH, m.y - win.selY));
                    if (win.activeMark.pts) win.activeMark.pts.push({ x: lx, y: ly });
                    else { win.activeMark.x2 = lx; win.activeMark.y2 = ly; }
                    annotCanvas.requestPaint();
                    return;
                }

                if (win.isMovingSel) {
                    win.selX = Math.max(0, Math.min(win.width - win.selW, m.x - win.moveOffsetX));
                    win.selY = Math.max(0, Math.min(win.height - win.selH, m.y - win.moveOffsetY));
                    return;
                }

                if (win.isDraggingSel) {
                    let dx = m.x - win.anchorX;
                    let dy = m.y - win.anchorY;
                    if ((m.modifiers & Qt.ShiftModifier) !== 0) {
                        const s = Math.max(Math.abs(dx), Math.abs(dy));
                        dx = dx < 0 ? -s : s;
                        dy = dy < 0 ? -s : s;
                    }
                    win.selX = Math.max(0, Math.min(win.anchorX, win.anchorX + dx));
                    win.selY = Math.max(0, Math.min(win.anchorY, win.anchorY + dy));
                    win.selW = Math.min(win.width - win.selX, Math.abs(dx));
                    win.selH = Math.min(win.height - win.selY, Math.abs(dy));
                    win.hasSelection = win.selW >= 4 && win.selH >= 4;
                }
            }

            onReleased: {
                if (win.drawingNow) {
                    win.drawingNow = false;
                    if (win.activeMark) {
                        const next = win.marks.slice();
                        next.push(win.activeMark);
                        win.marks = next;
                        win.activeMark = null;
                        annotCanvas.requestPaint();
                    }
                    return;
                }
                if (win.isMovingSel) { win.isMovingSel = false; return; }
                if (win.isDraggingSel) {
                    win.isDraggingSel = false;
                    if (win.selW >= 6 && win.selH >= 6) win.hasSelection = true;
                    else win.resetSelection();
                }
            }
        }

        // ── Enlarged Magnifier Loupe while dragging a region ──
        Rectangle {
            id: loupeBox
            z: 10
            visible: win.isMine && win.pointerInside && win.isDraggingSel
            width: 178
            height: 186
            radius: Theme.radius
            color: Theme.bgPanel
            border.width: 1.5
            border.color: Theme.accentSolid
            x: {
                const nx = win.localMx + 28;
                return (nx + width > win.width - 10) ? (win.localMx - 28 - width) : nx;
            }
            y: {
                const ny = win.localMy + 28;
                return (ny + height > win.height - 10) ? (win.localMy - 28 - height) : ny;
            }

            Item {
                id: loupeViewport
                x: 8; y: 8
                width: parent.width - 16
                height: 146
                clip: true
                readonly property real cell: width / 11

                Image {
                    source: freezeImg.source
                    cache: false
                    smooth: false
                    fillMode: Image.Stretch
                    width: freezeImg.implicitWidth * loupeViewport.cell
                    height: freezeImg.implicitHeight * loupeViewport.cell
                    x: loupeViewport.width / 2 - (win.px + 0.5) * loupeViewport.cell
                    y: loupeViewport.height / 2 - (win.py + 0.5) * loupeViewport.cell
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: loupeViewport.cell; height: loupeViewport.cell
                    color: "transparent"
                    border.color: "white"; border.width: 1.5
                    Rectangle {
                        anchors.fill: parent; anchors.margins: 1.5
                        color: "transparent"; border.color: "black"; border.width: 1
                    }
                }
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                text: win.px + ", " + win.py
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.bold: true
            }
        }

        // ── Enlarged Selection Action & Inline Markup Bar ──
        Rectangle {
            id: selActionBar
            z: 12
            visible: win.hasSelection && !win.isDraggingSel
            height: 48
            width: selActRow.implicitWidth + 24
            radius: Theme.radius
            color: Theme.bg
            border.width: 1.5
            border.color: ctl.mode === "record" ? Theme.danger : Theme.accentSolid
            x: Math.max(12, Math.min(win.width - width - 12, win.selX + win.selW - width))
            y: (win.selY + win.selH + 58 < win.height - 90)
                ? (win.selY + win.selH + 10)
                : Math.max(12, win.selY - 58)

            // Absorb clicks so stageMouse doesn't react
            MouseArea { anchors.fill: parent }

            Row {
                id: selActRow
                anchors.centerIn: parent
                spacing: 6

                Repeater {
                    model: ctl.mode === "shot" ? [
                        { id: "select",    label: "MOVE" },
                        { id: "pen",       label: "PEN" },
                        { id: "arrow",     label: "ARROW" },
                        { id: "rect",      label: "BOX" },
                        { id: "highlight", label: "MARK" },
                        { id: "blur",      label: "BLUR" }
                    ] : []
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool on: win.drawTool === modelData.id
                        height: 34; width: tLbl.implicitWidth + 18; radius: 5
                        color: on ? Theme.accentSolid : (tHov.hovered ? Theme.bgCard : Theme.bgPanel)
                        border.width: 1
                        border.color: on ? Theme.accentSolid : Theme.borderAccent
                        Text {
                            id: tLbl
                            anchors.centerIn: parent
                            text: modelData.label
                            color: on ? Theme.bgPanel : Theme.text
                            font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: on
                        }
                        HoverHandler { id: tHov }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: win.drawTool = modelData.id
                        }
                    }
                }

                // Color dots
                Row {
                    visible: ctl.mode === "shot" && win.drawTool !== "select" && win.drawTool !== "blur"
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: ["#ff2e55", "#00ff9c", "#00d4ff", "#ffcc00", "#ffffff"]
                        delegate: Rectangle {
                            required property string modelData
                            width: 20; height: 20; radius: 10
                            color: modelData
                            border.width: win.drawColor === modelData ? 2.5 : 1
                            border.color: win.drawColor === modelData ? Theme.text : Theme.border
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: win.drawColor = modelData
                            }
                        }
                    }
                }

                Rectangle {
                    visible: ctl.mode === "shot" && win.marks.length > 0
                    height: 34; width: 58; radius: 5
                    color: Theme.bgCard; border.width: 1; border.color: Theme.borderAccent
                    Text { anchors.centerIn: parent; text: "UNDO"; color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            win.marks = win.marks.slice(0, win.marks.length - 1);
                            annotCanvas.requestPaint();
                        }
                    }
                }

                Rectangle {
                    visible: ctl.mode === "shot"
                    width: 1; height: 24; color: Theme.borderAccent
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    visible: ctl.mode === "shot"
                    height: 34; width: 58; radius: 5
                    color: pinHov.hovered ? Theme.ok : Theme.bgCard
                    border.width: 1.5; border.color: Theme.ok
                    Text {
                        anchors.centerIn: parent
                        text: "PIN"
                        color: pinHov.hovered ? Theme.bgPanel : Theme.ok
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
                    }
                    HoverHandler { id: pinHov }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: win.commitCapture(true)
                    }
                }

                Rectangle {
                    height: 34
                    width: goLbl.implicitWidth + 24
                    radius: 5
                    color: ctl.mode === "record" ? Theme.danger : Theme.accentSolid
                    Text {
                        id: goLbl
                        anchors.centerIn: parent
                        text: ctl.mode === "record" ? "● START REC" : "SAVE & COPY"
                        color: Theme.bgPanel
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: win.commitCapture(false)
                    }
                }
            }
        }

        // ── Enlarged Bottom Toolbar (SHOT / RECORD + REGION / WINDOW / SCREEN) ──
        Rectangle {
            id: toolbar
            z: 15
            visible: win.screen.name === ctl.focusScreen || win.isMine
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            height: 58
            width: tbRow.implicitWidth + 28
            radius: Theme.radius + 2
            color: Theme.bg
            border.width: 1.5
            border.color: Theme.accent

            MouseArea { anchors.fill: parent }

            Row {
                id: tbRow
                anchors.centerIn: parent
                spacing: 8

                // 2 Modes only: SHOT & RECORD
                Repeater {
                    model: [
                        { id: "shot",   key: "1", label: "SHOT" },
                        { id: "record", key: "2", label: "RECORD" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: ctl.mode === modelData.id
                        height: 38
                        width: mBtnRow.implicitWidth + 22
                        radius: 6
                        color: active
                            ? (modelData.id === "record" ? Theme.danger : Theme.accentSolid)
                            : (mHov.hovered ? Theme.bgCard : Theme.bgPanel)
                        border.width: 1
                        border.color: active ? color : Theme.borderAccent

                        Row {
                            id: mBtnRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: modelData.key
                                color: active ? Theme.alpha(Theme.bgPanel, 0.65) : Theme.textFaint
                                font.family: Theme.fontFamily; font.pixelSize: 11
                            }
                            Text {
                                text: modelData.label
                                color: active ? Theme.bgPanel : Theme.text
                                font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: active
                            }
                        }

                        HoverHandler { id: mHov }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ctl.mode = modelData.id;
                                win.resetSelection();
                            }
                        }
                    }
                }

                Rectangle {
                    width: 1; height: 26; color: Theme.borderAccent
                    anchors.verticalCenter: parent.verticalCenter
                }

                // Targets: REGION / WINDOW / SCREEN
                Repeater {
                    model: [
                        { id: "region", label: "REGION" },
                        { id: "window", label: "WINDOW" },
                        { id: "screen", label: "SCREEN" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: ctl.target === modelData.id
                        height: 38
                        width: tgTxt.implicitWidth + 22
                        radius: 6
                        color: active ? Theme.alpha(Theme.accentSolid, 0.22) : (tgHov.hovered ? Theme.bgCard : "transparent")
                        border.width: 1
                        border.color: active ? Theme.accentSolid : Theme.borderAccent

                        Text {
                            id: tgTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: active ? Theme.accentSolid : Theme.text
                            font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: active
                        }
                        HoverHandler { id: tgHov }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.id === "screen") {
                                    win.captureWholeScreen(false);
                                } else {
                                    ctl.target = modelData.id;
                                    win.resetSelection();
                                }
                            }
                        }
                    }
                }

                // Audio toggle when in RECORD mode
                Rectangle {
                    visible: ctl.mode === "record"
                    height: 38
                    width: audTxt.implicitWidth + 20
                    radius: 6
                    color: ctl.recordAudio ? Theme.alpha(Theme.ok, 0.18) : Theme.bgPanel
                    border.width: 1
                    border.color: ctl.recordAudio ? Theme.ok : Theme.borderAccent
                    Text {
                        id: audTxt
                        anchors.centerIn: parent
                        text: ctl.recordAudio ? "AUDIO: ON" : "AUDIO: OFF"
                        color: ctl.recordAudio ? Theme.ok : Theme.textDim
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: ctl.recordAudio
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: ctl.recordAudio = !ctl.recordAudio
                    }
                }

                Rectangle {
                    width: 1; height: 26; color: Theme.borderAccent
                    anchors.verticalCenter: parent.verticalCenter
                }

                // Cancel button
                Rectangle {
                    height: 38; width: 58; radius: 6
                    color: escHov.hovered ? Theme.danger : Theme.bgPanel
                    border.width: 1; border.color: escHov.hovered ? Theme.danger : Theme.borderAccent
                    Text {
                        anchors.centerIn: parent
                        text: "ESC"
                        color: escHov.hovered ? Theme.bgPanel : Theme.text
                        font.family: Theme.fontFamily; font.pixelSize: 12
                    }
                    HoverHandler { id: escHov }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: ctl.cancelOverlay()
                    }
                }
            }
        }
    }
}
