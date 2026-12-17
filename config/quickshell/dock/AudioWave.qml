// ~/.config/quickshell/dock/AudioWave.qml
// Edge-to-edge bottom audio spectrum bars synced with Theme.qml and parting around the notch dock.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: waveWin

    property var levels: []
    property int frameTick: 0
    property bool waveActive: false
    property bool waveEnabled: true
    property bool onTop: false

    // Dock geometry in screen-local X coordinates so bars never poke above the notch dock
    property real dockLeft: 0
    property real dockRight: 0
    property real dockReveal: 0 // 0 = hidden, 1 = fully visible

    WlrLayershell.namespace: "audiowave"
    WlrLayershell.layer: waveWin.onTop ? WlrLayer.Top : WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors {
        left: true
        right: true
        bottom: true
    }

    implicitHeight: 112
    visible: waveWin.waveEnabled && (waveWin.waveActive || waveCanvas.opacity > 0.01)

    // 100% click-through at all times
    mask: Region {}

    onVisibleChanged: {
        if (waveWin.visible) waveCanvas.requestPaint();
    }
    onFrameTickChanged: {
        if (waveWin.visible) waveCanvas.requestPaint();
    }
    onDockLeftChanged: if (waveWin.visible) waveCanvas.requestPaint()
    onDockRightChanged: if (waveWin.visible) waveCanvas.requestPaint()
    onDockRevealChanged: if (waveWin.visible) waveCanvas.requestPaint()
    onWidthChanged: if (waveWin.visible) waveCanvas.requestPaint()

    Connections {
        target: Theme
        function onAccentSolidChanged() {
            if (waveWin.visible) waveCanvas.requestPaint();
        }
    }

    Canvas {
        id: waveCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: false

        opacity: (waveWin.waveEnabled && waveWin.waveActive) ? 1.0 : 0.0
        Behavior on opacity {
            NumberAnimation {
                duration: 380
                easing.type: Easing.OutCubic
            }
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);

            const arr = waveWin.levels;
            if (!arr || arr.length === 0 || w <= 0 || h <= 0) return;

            const n = arr.length;
            const halfN = Math.floor(n / 2);
            const visualBars = Math.max(80, Math.min(280, Math.round(w / 7)));
            const slot = w / visualBars;
            const barW = Math.max(2, Math.floor(slot * 0.48));
            const halfW = barW * 0.5;
            const maxBarH = h - 6;
            const minBarH = 2;

            function sampleSlice(startIdx, count, u) {
                if (count <= 0) return 0;
                const clamped = Math.max(0, Math.min(1, u));
                const pos = clamped * (count - 1);
                const i0 = Math.floor(pos);
                const i1 = Math.min(count - 1, i0 + 1);
                const f = pos - i0;
                const v0 = Number(arr[startIdx + i0]) || 0;
                const v1 = Number(arr[startIdx + i1]) || 0;
                return v0 + (v1 - v0) * f;
            }

            // Theme-synced vertical gradient: crisp base -> vibrant accent tip
            function rgbaCss(c, a) {
                return "rgba("
                    + Math.round(Math.max(0, Math.min(1, c.r)) * 255) + ","
                    + Math.round(Math.max(0, Math.min(1, c.g)) * 255) + ","
                    + Math.round(Math.max(0, Math.min(1, c.b)) * 255) + ","
                    + a + ")";
            }
            const accent = Theme.accentSolid;
            const tip = Qt.lighter(accent, 1.18);
            const grad = ctx.createLinearGradient(0, h, 0, 8);
            grad.addColorStop(0.0, rgbaCss(accent, 0.82));
            grad.addColorStop(0.65, rgbaCss(accent, 0.96));
            grad.addColorStop(1.0, rgbaCss(tip, 1.0));
            ctx.fillStyle = grad;

            const dRev = Math.max(0, Math.min(1, waveWin.dockReveal));
            const dL = waveWin.dockLeft - 2;
            const dR = waveWin.dockRight + 2;
            const hasDockMask = dRev > 0.01 && (dR > dL) && dL > 20 && (w - dR) > 20;
            // Effective left/right split edges blend smoothly when dock auto-hides
            const midX = w * 0.5;
            const splitL = midX + (dL - midX) * dRev;
            const splitR = midX + (dR - midX) * dRev;

            for (let i = 0; i < visualBars; i++) {
                const bx = Math.round(i * slot + (slot - barW) * 0.5);
                const cx = bx + halfW;

                let scale = 1.0;
                if (hasDockMask && cx >= dL && cx <= dR) {
                    scale = 1.0 - dRev;
                    if (scale <= 0.02) continue;
                }

                let rawLv = 0;
                if (halfN >= 4 && splitL > 4 && (w - splitR) > 4) {
                    if (cx <= splitL) {
                        // Left stereo channel (high -> bass right beside left flare)
                        rawLv = sampleSlice(0, halfN, cx / splitL);
                    } else if (cx >= splitR) {
                        // Right stereo channel (bass right beside right flare -> high)
                        rawLv = sampleSlice(halfN, n - halfN, (cx - splitR) / (w - splitR));
                    } else {
                        // Center gap while dock is sliding away
                        rawLv = sampleSlice(0, n, cx / w);
                    }
                } else {
                    rawLv = sampleSlice(0, n, cx / w);
                }

                const lv = Math.max(0, Math.min(1, rawLv)) * scale;
                const bh = Math.max(minBarH * scale, Math.round(lv * maxBarH));
                if (bh < 1) continue;

                const topY = h - bh;
                const r = Math.min(halfW, bh * 0.5);

                // Flat flush bottom edge + smooth rounded top cap
                ctx.beginPath();
                ctx.moveTo(bx, h);
                ctx.lineTo(bx, topY + r);
                ctx.arcTo(bx, topY, bx + halfW, topY, r);
                ctx.arcTo(bx + barW, topY, bx + barW, topY + r, r);
                ctx.lineTo(bx + barW, h);
                ctx.closePath();
                ctx.fill();
            }
        }
    }
}
