// ~/.config/quickshell/dock/AudioWave.qml
// Edge-to-edge bottom audio spectrum bars synced with Theme.qml and parting around the notch dock.
// Uses GPU-batched QtQuick Rectangles instead of CPU Canvas to keep CPU usage minimal.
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
    property string position: "bottom"
    readonly property bool isTop: position === "top"

    // Live top-bar visibility & island X-spans from Bar.qml (0 / [] when bar is hidden)
    property int topBarFadePx: 0
    property bool topBarFullWidth: false
    property var topBarSpans: []

    function isUnderTopBar(cx) {
        if (!waveWin.isTop || waveWin.topBarFadePx <= 0) return false;
        if (waveWin.topBarFullWidth) return true;
        const sp = waveWin.topBarSpans;
        if (!sp || sp.length === 0) return false;
        for (let i = 0; i < sp.length; i++) {
            if (cx >= (sp[i].a - 4) && cx <= (sp[i].b + 4)) return true;
        }
        return false;
    }

    // Dock geometry in screen-local X coordinates so bars never poke above the notch dock
    property real dockLeft: 0
    property real dockRight: 0
    property real dockReveal: 0 // 0 = hidden, 1 = fully visible

    readonly property int visualBars: Math.max(80, Math.min(240, Math.round(Math.max(1, width) / 8)))
    readonly property real slotW: width > 0 ? (width / visualBars) : 8
    readonly property real barW: Math.max(2, Math.min(3, Math.floor(slotW * 0.38)))

    WlrLayershell.namespace: "audiowave"
    WlrLayershell.layer: waveWin.onTop ? WlrLayer.Top : WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors {
        left: true
        right: true
        top: waveWin.isTop
        bottom: !waveWin.isTop
    }

    implicitHeight: waveWin.isTop ? 128 : 112
    visible: waveWin.waveEnabled && (waveWin.waveActive || waveContainer.opacity > 0.01)

    // 100% click-through at all times
    mask: Region {}

    function sampleSlice(arr, startIdx, count, u) {
        if (count <= 0) return 0;
        const clamped = u < 0 ? 0 : (u > 1 ? 1 : u);
        const pos = clamped * (count - 1);
        const i0 = Math.floor(pos);
        const i1 = i0 + 1 < count ? i0 + 1 : count - 1;
        const f = pos - i0;
        const v0 = Number(arr[startIdx + i0]) || 0;
        const v1 = Number(arr[startIdx + i1]) || 0;
        return v0 + (v1 - v0) * f;
    }

    function updateBars() {
        if (!waveWin.visible) return;
        const w = waveWin.width;
        const h = waveWin.height;
        const arr = waveWin.levels;
        const count = barRepeater.count;
        if (w <= 0 || h <= 0 || count <= 0) return;

        if (!arr || arr.length === 0) {
            for (let i = 0; i < count; i++) {
                const it = barRepeater.itemAt(i);
                if (it) it.barH = 0;
            }
            return;
        }

        const n = arr.length;
        const halfN = Math.floor(n / 2);
        const slot = w / count;
        const bw = waveWin.barW;
        const halfW = bw * 0.5;
        const maxBarH = h - 6;
        const minBarH = 2;

        const dRev = waveWin.isTop ? 0 : Math.max(0, Math.min(1, waveWin.dockReveal));
        const dL = waveWin.dockLeft - 2;
        const dR = waveWin.dockRight + 2;
        const hasDockMask = !waveWin.isTop && dRev > 0.01 && (dR > dL) && dL > 20 && (w - dR) > 20;
        const midX = w * 0.5;
        const splitL = midX + (dL - midX) * dRev;
        const splitR = midX + (dR - midX) * dRev;
        const useStereo = halfN >= 4 && splitL > 4 && (w - splitR) > 4;

        for (let i = 0; i < count; i++) {
            const it = barRepeater.itemAt(i);
            if (!it) continue;

            const bx = Math.round(i * slot + (slot - bw) * 0.5);
            const cx = bx + halfW;

            let scale = 1.0;
            if (hasDockMask && cx >= dL && cx <= dR) {
                scale = 1.0 - dRev;
                if (scale <= 0.02) {
                    it.barH = 0;
                    continue;
                }
            }

            let rawLv = 0;
            if (useStereo) {
                if (cx <= splitL) {
                    rawLv = sampleSlice(arr, 0, halfN, cx / splitL);
                } else if (cx >= splitR) {
                    rawLv = sampleSlice(arr, halfN, n - halfN, (cx - splitR) / (w - splitR));
                } else {
                    rawLv = sampleSlice(arr, 0, n, cx / w);
                }
            } else {
                rawLv = sampleSlice(arr, 0, n, cx / w);
            }

            const lv = (rawLv < 0 ? 0 : (rawLv > 1 ? 1 : rawLv)) * scale;
            const bh = Math.max(minBarH * scale, Math.round(lv * maxBarH));
            it.barH = bh >= 1 ? bh : 0;
        }
    }

    onVisibleChanged: if (visible) updateBars()
    onFrameTickChanged: updateBars()
    onPositionChanged: if (visible) updateBars()
    onDockLeftChanged: if (visible) updateBars()
    onDockRightChanged: if (visible) updateBars()
    onDockRevealChanged: if (visible) updateBars()
    onWidthChanged: if (visible) updateBars()

    Item {
        id: waveContainer
        anchors.fill: parent
        clip: true

        readonly property color cTip: Qt.lighter(Theme.accentSolid, 1.18)
        readonly property color cMid: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.96)
        readonly property color cBase: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.82)
        // Strongly dimmed (~85-95% faded) where the wave sits behind top bar islands
        readonly property color cBarTop: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.03)
        readonly property color cBarEdge: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.06)
        readonly property color cBarEnd: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.09)

        opacity: (waveWin.waveEnabled && waveWin.waveActive) ? 1.0 : 0.0
        Behavior on opacity {
            NumberAnimation {
                duration: 380
                easing.type: Easing.OutCubic
            }
        }

        Repeater {
            id: barRepeater
            model: waveWin.visualBars

            delegate: Rectangle {
                id: barRect
                required property int index
                property real barH: 0

                readonly property real barCx: x + width * 0.5
                readonly property bool fadeBar: waveWin.isUnderTopBar(barCx)
                readonly property real hSafe: Math.max(1, height)
                readonly property bool clearsBar: height > (waveWin.topBarFadePx + 6)
                readonly property real pCut: clearsBar ? Math.min(0.84, (waveWin.topBarFadePx + 2) / hSafe) : 0.65
                readonly property real pBloom: clearsBar ? Math.min(0.95, (waveWin.topBarFadePx + 18) / hSafe) : 0.98

                x: Math.round(index * waveWin.slotW + (waveWin.slotW - waveWin.barW) * 0.5)
                y: waveWin.isTop ? -2 : (waveContainer.height - barH)
                width: waveWin.barW
                // Extend slightly past anchored edge so only the free tip appears rounded
                height: barH > 0 ? (barH + 2) : 0
                visible: barH > 0
                radius: width * 0.5
                antialiasing: false

                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: barRect.fadeBar
                            ? waveContainer.cBarTop
                            : (waveWin.isTop ? waveContainer.cBase : waveContainer.cTip)
                    }
                    GradientStop {
                        position: barRect.fadeBar ? barRect.pCut : (waveWin.isTop ? 0.65 : 0.35)
                        color: barRect.fadeBar ? waveContainer.cBarEdge : waveContainer.cMid
                    }
                    GradientStop {
                        position: barRect.fadeBar ? barRect.pBloom : (waveWin.isTop ? 0.85 : 0.70)
                        color: barRect.fadeBar
                            ? (barRect.clearsBar ? waveContainer.cMid : waveContainer.cBarEnd)
                            : (waveWin.isTop ? waveContainer.cMid : waveContainer.cBase)
                    }
                    GradientStop {
                        position: 1.0
                        color: barRect.fadeBar
                            ? (barRect.clearsBar ? waveContainer.cTip : waveContainer.cBarEnd)
                            : (waveWin.isTop ? waveContainer.cTip : waveContainer.cBase)
                    }
                }
            }
        }
    }
}
