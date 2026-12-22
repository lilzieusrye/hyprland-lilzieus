// ~/.config/quickshell/dock/AudioWave.qml
// Edge-to-edge audio spectrum bars synced with Theme.qml and parting around the notch dock.
// Uses static GPU-batched QtQuick Gradients + imperative height updates (zero per-frame JS binding churn).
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

    readonly property int visualBars: Math.max(64, Math.min(192, Math.round(Math.max(1, width) / 10)))
    readonly property real slotW: width > 0 ? (width / visualBars) : 10
    readonly property real barW: Math.max(2, Math.min(3, Math.floor(slotW * 0.34)))

    // Cached bar delegate references to avoid repeated Repeater.itemAt() QObject lookups
    property var _barCache: []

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

    function ensureCache() {
        const count = barRepeater.count;
        if (_barCache.length === count) return _barCache;
        const next = new Array(count);
        for (let i = 0; i < count; i++) next[i] = barRepeater.itemAt(i);
        _barCache = next;
        return next;
    }

    function invalidateBars() {
        const items = ensureCache();
        for (let i = 0; i < items.length; i++) {
            if (items[i]) items[i].lastH = -1;
        }
        if (waveWin.visible) updateBars();
    }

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

        const items = ensureCache();

        if (!arr || arr.length === 0) {
            for (let i = 0; i < count; i++) {
                const it = items[i];
                if (it) it.setBarHeight(0);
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
            const it = items[i];
            if (!it) continue;

            const bx = Math.round(i * slot + (slot - bw) * 0.5);
            const cx = bx + halfW;

            let scale = 1.0;
            if (hasDockMask && cx >= dL && cx <= dR) {
                scale = 1.0 - dRev;
                if (scale <= 0.02) {
                    it.setBarHeight(0);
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
            it.setBarHeight(bh >= 1 ? bh : 0);
        }
    }

    onVisibleChanged: if (visible) updateBars()
    onFrameTickChanged: updateBars()
    onPositionChanged: invalidateBars()
    onTopBarFadePxChanged: invalidateBars()
    onDockLeftChanged: if (visible) updateBars()
    onDockRightChanged: if (visible) updateBars()
    onDockRevealChanged: if (visible) updateBars()
    onWidthChanged: invalidateBars()

    Item {
        id: waveContainer
        anchors.fill: parent
        clip: true

        readonly property color cTip: Qt.lighter(Theme.accentSolid, 1.18)
        readonly property color cMid: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.96)
        readonly property color cBase: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.82)
        // Strongly dimmed (~92% faded) where the wave sits behind top bar islands
        readonly property color cBarStub: Qt.rgba(Theme.accentSolid.r, Theme.accentSolid.g, Theme.accentSolid.b, 0.08)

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
            onCountChanged: {
                waveWin._barCache = [];
                if (waveWin.visible) waveWin.updateBars();
            }

            delegate: Item {
                id: barSlot
                required property int index
                property int lastH: -1

                readonly property real barCx: x + width * 0.5
                readonly property bool fadeBar: waveWin.isUnderTopBar(barCx)

                x: Math.round(index * waveWin.slotW + (waveWin.slotW - waveWin.barW) * 0.5)
                y: 0
                width: waveWin.barW
                height: waveContainer.height
                visible: false

                function setBarHeight(bh) {
                    const h = bh | 0;
                    if (h === lastH) return;
                    lastH = h;
                    if (h <= 0) {
                        visible = false;
                        return;
                    }
                    visible = true;
                    if (fadeBar) {
                        const fadePx = waveWin.topBarFadePx;
                        const tailH = h - fadePx;
                        stubRect.height = (tailH > 0 ? fadePx : h) + 2;
                        if (tailH > 0) {
                            tailRect.y = fadePx - 1;
                            tailRect.height = tailH + 3;
                            tailRect.opacity = tailH >= 24 ? 1.0 : (tailH / 24.0);
                            tailRect.visible = true;
                        } else {
                            tailRect.visible = false;
                        }
                    } else {
                        fullRect.y = waveWin.isTop ? -2 : (waveContainer.height - h);
                        fullRect.height = h + 2;
                    }
                }

                onFadeBarChanged: {
                    const prev = lastH;
                    lastH = -1;
                    if (prev >= 0) setBarHeight(prev);
                }

                // Normal bar (bottom mode or between top-bar islands): 100% static gradient
                Rectangle {
                    id: fullRect
                    visible: !barSlot.fadeBar
                    x: 0
                    width: barSlot.width
                    radius: width * 0.5
                    antialiasing: false

                    gradient: Gradient {
                        GradientStop { position: 0.0; color: waveWin.isTop ? waveContainer.cBase : waveContainer.cTip }
                        GradientStop { position: waveWin.isTop ? 0.65 : 0.35; color: waveContainer.cMid }
                        GradientStop { position: 1.0; color: waveWin.isTop ? waveContainer.cTip : waveContainer.cBase }
                    }
                }

                // Behind top-bar island: solid low-alpha stub (single batched GPU draw call)
                Rectangle {
                    id: stubRect
                    visible: barSlot.fadeBar
                    x: 0
                    y: -2
                    width: barSlot.width
                    radius: tailRect.visible ? 0 : (width * 0.5)
                    color: waveContainer.cBarStub
                    antialiasing: false
                }

                // Emerging vibrant tail below top-bar island: 100% static gradient + smooth opacity bloom
                Rectangle {
                    id: tailRect
                    visible: false
                    x: 0
                    width: barSlot.width
                    radius: width * 0.5
                    antialiasing: false

                    gradient: Gradient {
                        GradientStop { position: 0.0; color: waveContainer.cBarStub }
                        GradientStop { position: 0.55; color: waveContainer.cMid }
                        GradientStop { position: 1.0; color: waveContainer.cTip }
                    }
                }
            }
        }
    }
}
