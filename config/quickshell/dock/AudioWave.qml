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

    // Dock geometry in screen-local X coordinates so bars never poke above the notch dock
    property real dockLeft: 0
    property real dockRight: 0
    property real dockReveal: 0 // 0 = hidden, 1 = fully visible

    readonly property int visualBars: Math.max(48, Math.min(96, Math.round(Math.max(1, width) / 20)))
    readonly property real slotW: width > 0 ? (width / visualBars) : 20
    readonly property real barW: Math.max(3, Math.floor(slotW * 0.46))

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

        const dRev = Math.max(0, Math.min(1, waveWin.dockReveal));
        const dL = waveWin.dockLeft - 2;
        const dR = waveWin.dockRight + 2;
        const hasDockMask = dRev > 0.01 && (dR > dL) && dL > 20 && (w - dR) > 20;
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
                required property int index
                property real barH: 0

                x: Math.round(index * waveWin.slotW + (waveWin.slotW - waveWin.barW) * 0.5)
                y: waveContainer.height - barH
                width: waveWin.barW
                // Extend slightly below bottom edge so only top cap appears rounded (flush bottom)
                height: barH > 0 ? (barH + Math.min(width * 0.5, 4)) : 0
                visible: barH > 0
                radius: width * 0.5
                antialiasing: false

                gradient: Gradient {
                    GradientStop { position: 0.0; color: waveContainer.cTip }
                    GradientStop { position: 0.35; color: waveContainer.cMid }
                    GradientStop { position: 1.0; color: waveContainer.cBase }
                }
            }
        }
    }
}
