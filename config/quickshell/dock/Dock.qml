// ~/.config/quickshell/dock/Dock.qml
// Lucid-inspired bottom notch dock with smooth concave flares, launcher button,
// pinned + running app icons, window count badges, running dots, tooltips,
// right-click context menu, and optional dynamic auto-hide.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."
import "../icons"

PanelWindow {
    id: dockWin

    // Provided by DockSuite
    property bool dockEnabled: true
    property bool suppressed: false
    readonly property bool dockActive: dockWin.dockEnabled && !dockWin.suppressed
    property bool autoHide: true
    property bool waveEnabled: true
    property bool waveOnTop: false
    property string wavePosition: "bottom"
    property var pinnedItems: []      // [{ id, name, icon, entry, windows, focused }]
    property var runningItems: []     // unpinned running [{ id, appClass, name, icon, entry, windows, focused }]

    signal launchRequested(var item)
    signal focusWindowRequested(string addr, int wsId)
    signal closeWindowRequested(string addr)
    signal closeAppRequested(var windows)
    signal togglePinRequested(string appId)
    signal toggleLauncherRequested()
    signal toggleAutoHideRequested()
    signal toggleWaveRequested()
    signal toggleWaveLayerRequested()
    signal toggleWavePositionRequested()

    // Exposed geometry for AudioWave notch coordination (in screen-local coords)
    readonly property real dockBarHeight: 56
    readonly property int flareSize: 36
    readonly property int topCornerRadius: 20
    readonly property color dockSurface: Theme.alpha(Theme._bgBase, Math.max(0.94, Theme.bgAlpha))

    readonly property real shellLeft: Math.round(shell.x)
    readonly property real shellWidth: Math.round(shell.width)
    readonly property real shellRight: shellLeft + shellWidth
    readonly property real revealProgress: {
        if (!dockWin.dockActive || dockWin.dockBarHeight <= 0) return 0;
        const hidden = -shell.anchors.bottomMargin;
        return Math.max(0, Math.min(1, 1.0 - hidden / dockWin.dockBarHeight));
    }

    // Hover / menu hold state (always auto-hidden unless pointer hovers bottom edge or menu is open)
    property bool menuOpen: false
    property var menuTarget: null      // null = dock settings menu; object = app item
    property real menuAnchorX: dockWin.width * 0.5
    property bool hoverHeld: false

    property string hoveredLabel: ""
    property string hoveredSub: ""
    property real hoveredCenterX: dockWin.width * 0.5
    property bool tooltipShown: false

    readonly property bool pointerActive: shellHover.hovered
        || hitBoxHover.hovered
        || revealHover.hovered
        || revealMouse.containsMouse
        || (dockWin.menuOpen && menuHover.hovered)
    onPointerActiveChanged: {
        if (dockWin.pointerActive) {
            hoverReleaseTimer.stop();
            dockWin.hoverHeld = true;
        } else {
            hoverReleaseTimer.restart();
        }
    }

    Timer {
        id: hoverReleaseTimer
        interval: 260
        onTriggered: {
            if (!dockWin.pointerActive) dockWin.hoverHeld = false;
        }
    }

    readonly property bool dockRevealed: dockWin.dockActive && (!dockWin.autoHide || dockWin.hoverHeld || dockWin.menuOpen)

    function showTooltip(label, sub, item) {
        if (dockWin.menuOpen || !item) return;
        const p = item.mapToItem(dockContentRoot, item.width * 0.5, 0);
        dockWin.hoveredLabel = label;
        dockWin.hoveredSub = sub || "";
        dockWin.hoveredCenterX = p.x;
        dockWin.tooltipShown = true;
    }

    function hideTooltip() {
        dockWin.tooltipShown = false;
    }

    function openContextMenu(itemData, anchorItem) {
        dockWin.tooltipShown = false;
        dockWin.menuTarget = itemData || null;
        if (anchorItem) {
            const p = anchorItem.mapToItem(dockContentRoot, anchorItem.width * 0.5, 0);
            dockWin.menuAnchorX = p.x;
        } else {
            dockWin.menuAnchorX = dockWin.width * 0.5;
        }
        dockWin.menuOpen = true;
        menuAutoClose.stop();
    }

    function closeContextMenu() {
        dockWin.menuOpen = false;
        dockWin.menuTarget = null;
        menuAutoClose.stop();
    }

    function handleAppClick(item) {
        dockWin.closeContextMenu();
        if (!item) return;
        const wins = item.windows || [];
        if (wins.length === 0) {
            dockWin.launchRequested(item);
            return;
        }
        if (wins.length === 1) {
            const w = wins[0];
            dockWin.focusWindowRequested(w.address, w.workspace ? Number(w.workspace.id) : 0);
            return;
        }
        // Multiple windows: cycle to the next window after currently focused one
        let activeIdx = -1;
        for (let i = 0; i < wins.length; i++) {
            if (wins[i].isActive) { activeIdx = i; break; }
        }
        const nextWin = wins[(activeIdx + 1) % wins.length];
        dockWin.focusWindowRequested(nextWin.address, nextWin.workspace ? Number(nextWin.workspace.id) : 0);
    }

    // Close context menu gently after pointer leaves both menu and dock
    Timer {
        id: menuAutoClose
        interval: 420
        onTriggered: {
            if (dockWin.menuOpen && !menuHover.hovered && !shellHover.hovered)
                dockWin.closeContextMenu();
        }
    }

    // Layer shell configuration
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: (!dockWin.dockActive || dockWin.autoHide) ? 0 : dockWin.dockBarHeight
    color: "transparent"

    anchors {
        left: true
        right: true
        bottom: true
    }

    // Extra vertical headroom above the dock for tooltips + popup menu (click-through outside mask)
    implicitHeight: 340
    visible: dockWin.dockActive

    // Strict input mask: ONLY the dock hit box (untransformed target rect), active menu,
    // and bottom auto-hide reveal strip catch pointer events. Re-emit changed() because
    // Wayland input regions do not always follow dynamic geometry/visibility bindings.
    mask: Region {
        id: dockMask
        Region {
            item: dockWin.dockRevealed ? dockHitBox : null
        }
        Region {
            item: revealTrigger.visible ? revealTrigger : null
        }
        Region {
            item: dockWin.menuOpen ? contextMenuBox : null
        }
    }

    function emitMaskChanged() { dockMask.changed(); }
    function refreshMask() { Qt.callLater(dockWin.emitMaskChanged); }

    onDockEnabledChanged: refreshMask()
    onSuppressedChanged: {
        if (dockWin.suppressed) {
            dockWin.hoverHeld = false;
            dockWin.closeContextMenu();
            dockWin.hideTooltip();
        }
        refreshMask();
    }
    onAutoHideChanged: refreshMask()
    onDockRevealedChanged: {
        refreshMask();
        maskSettleTimer.restart();
    }
    onMenuOpenChanged: {
        refreshMask();
        maskSettleTimer.restart();
    }
    onWidthChanged: refreshMask()
    onHeightChanged: refreshMask()
    Component.onCompleted: refreshMask()

    Timer {
        id: maskSettleTimer
        interval: 260
        onTriggered: dockWin.refreshMask()
    }

    Item {
        id: dockContentRoot
        anchors.fill: parent

        // Untransformed hit target matching the revealed dock + concave flares so the Wayland
        // input mask covers the entire dock immediately on reveal (never lagging behind shell.y).
        Item {
            id: dockHitBox
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(shell.width) + dockWin.flareSize * 2
            height: dockWin.dockBarHeight
            onXChanged: dockWin.refreshMask()
            onWidthChanged: dockWin.refreshMask()

            HoverHandler {
                id: hitBoxHover
            }
        }

        // Thin 10px bottom-center trigger strip whenever auto-hide is enabled (stays active for smooth handoff)
        Item {
            id: revealTrigger
            visible: dockWin.dockActive && dockWin.autoHide
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(480, shell.implicitWidth + dockWin.flareSize * 2)
            height: 10
            onXChanged: dockWin.refreshMask()
            onWidthChanged: dockWin.refreshMask()

            HoverHandler {
                id: revealHover
            }

            MouseArea {
                id: revealMouse
                anchors.fill: parent
                hoverEnabled: true
            }
        }

        // Concave left & right flares seamlessly extending the notch into the bottom edge
        DockFlare {
            id: leftFlare
            mirrored: false
            size: dockWin.flareSize
            depth: Math.max(0, Math.min(dockWin.flareSize, Math.floor(shell.height - dockWin.topCornerRadius)))
            fillColor: dockWin.dockSurface
            x: Math.round(shell.x) - width
            y: Math.round(shell.y + shell.height) - height
            visible: dockWin.revealProgress > 0.01
        }

        DockFlare {
            id: rightFlare
            mirrored: true
            size: dockWin.flareSize
            depth: Math.max(0, Math.min(dockWin.flareSize, Math.floor(shell.height - dockWin.topCornerRadius)))
            fillColor: dockWin.dockSurface
            x: Math.round(shell.x) + Math.round(shell.width)
            y: Math.round(shell.y + shell.height) - height
            visible: dockWin.revealProgress > 0.01
        }

        // Main notch slab flush with the bottom edge
        Rectangle {
            id: shell

            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: dockWin.dockRevealed ? 0 : -(dockWin.dockBarHeight + 4)

            implicitWidth: Math.round(dockRow.implicitWidth + 24)
            implicitHeight: dockWin.dockBarHeight
            width: implicitWidth
            height: implicitHeight

            color: dockWin.dockSurface
            topLeftRadius: dockWin.topCornerRadius
            topRightRadius: dockWin.topCornerRadius
            bottomLeftRadius: 0
            bottomRightRadius: 0

            Behavior on anchors.bottomMargin {
                NumberAnimation {
                    duration: 240
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            HoverHandler {
                id: shellHover
                onHoveredChanged: {
                    if (!hovered && dockWin.menuOpen && !menuHover.hovered)
                        menuAutoClose.restart();
                    if (!hovered)
                        dockWin.hideTooltip();
                }
            }

            // Right-click empty dock area -> quick dock settings menu
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: dockWin.openContextMenu(null, shell)
            }

            Row {
                id: dockRow
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 7
                spacing: 8

                // ---- 1. Launcher 2x2 grid button ----
                Item {
                    id: launcherBtn
                    width: 40
                    height: 40

                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: launcherMouse.containsMouse
                            ? Theme.alpha(Theme.accentSolid, 0.22)
                            : Theme.alpha(Theme.text, 0.08)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        scale: launcherMouse.pressed ? 0.92 : (launcherMouse.containsMouse ? 1.08 : 1.0)
                        y: launcherMouse.containsMouse ? -2 : 0
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on y { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        // 2x2 rounded square grid (matching Lucid's launcher button)
                        Grid {
                            anchors.centerIn: parent
                            columns: 2
                            rows: 2
                            spacing: 4

                            Repeater {
                                model: 4
                                Rectangle {
                                    width: 6
                                    height: 6
                                    radius: 2
                                    color: "transparent"
                                    border.width: 1.5
                                    border.color: launcherMouse.containsMouse
                                        ? Theme.accentSolid
                                        : Theme.alpha(Theme.accentSolid, 0.85)
                                    Behavior on border.color { ColorAnimation { duration: 120 } }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: launcherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: dockWin.showTooltip("APPS", "SUPER + A", launcherBtn)
                        onExited: dockWin.hideTooltip()
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                dockWin.openContextMenu(null, launcherBtn);
                            } else {
                                dockWin.closeContextMenu();
                                dockWin.toggleLauncherRequested();
                            }
                        }
                    }
                }

                // ---- Divider after Launcher ----
                Item {
                    width: 5
                    height: 40
                    visible: dockWin.pinnedItems.length > 0 || dockWin.runningItems.length > 0
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 22
                        radius: 1
                        color: Theme.alpha(Theme.text, 0.16)
                    }
                }

                // ---- 2. Pinned Apps ----
                Repeater {
                    model: dockWin.pinnedItems

                    delegate: Item {
                        id: pinSlot
                        required property var modelData
                        required property int index

                        readonly property var wins: modelData.windows || []
                        readonly property int winCount: wins.length
                        readonly property bool isRunning: winCount > 0
                        readonly property bool isFocused: !!modelData.focused
                        readonly property string tonalSlot: LucidAppIcons.slotFor(modelData.id || "", "", modelData.name || "")

                        width: 40
                        height: 46

                        // Icon tile + hover lift
                        Rectangle {
                            id: pinTile
                            width: 38
                            height: 38
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: pinMouse.containsMouse ? -3 : 0
                            radius: 11
                            color: pinMouse.containsMouse
                                ? Theme.alpha(Theme.text, 0.14)
                                : (pinSlot.isFocused ? Theme.alpha(Theme.accentSolid, 0.16)
                                    : (pinSlot.isRunning ? Theme.alpha(Theme.text, 0.06) : "transparent"))

                            scale: pinMouse.pressed ? 0.90 : (pinMouse.containsMouse ? 1.12 : 1.0)
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on y { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 130 } }

                            TonalAppIcon {
                                anchors.centerIn: parent
                                visible: pinSlot.tonalSlot !== "" && valid
                                slot: pinSlot.tonalSlot
                                size: 32
                                hovered: pinMouse.containsMouse
                                scaleHint: 1.15
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 30
                                height: 30
                                source: pinSlot.tonalSlot === "" ? (pinSlot.modelData.icon || "") : ""
                                sourceSize.width: 64
                                sourceSize.height: 64
                                smooth: true
                                mipmap: true
                                visible: pinSlot.tonalSlot === "" && status === Image.Ready
                            }

                            // Fallback initial if no icon exists
                            Text {
                                anchors.centerIn: parent
                                visible: pinSlot.tonalSlot === "" && (!pinSlot.modelData.icon || pinSlot.modelData.icon === "")
                                text: String(pinSlot.modelData.name || "?").slice(0, 2).toUpperCase()
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }

                            // Window count badge when >= 2 windows (matching screenshot)
                            Rectangle {
                                visible: pinSlot.winCount >= 2
                                width: 15
                                height: 15
                                radius: 8
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: -3
                                anchors.rightMargin: -3
                                color: Theme.accentSolid
                                border.width: 1.5
                                border.color: dockWin.dockSurface

                                Text {
                                    anchors.centerIn: parent
                                    text: pinSlot.winCount > 9 ? "9+" : String(pinSlot.winCount)
                                    color: Theme._bgBase
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }
                        }

                        // Running indicator dots/pill underneath
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            spacing: 3
                            visible: pinSlot.isRunning

                            Repeater {
                                model: Math.min(4, pinSlot.winCount)
                                Rectangle {
                                    required property int index
                                    readonly property bool activeDot: pinSlot.wins[index] && pinSlot.wins[index].isActive
                                    width: (pinSlot.winCount === 1 && pinSlot.isFocused) ? 12 : (activeDot ? 8 : 3)
                                    height: 3
                                    radius: 2
                                    color: (activeDot || (pinSlot.winCount === 1 && pinSlot.isFocused))
                                        ? Theme.accentSolid
                                        : Theme.alpha(Theme.text, 0.52)
                                    Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                            }
                        }

                        MouseArea {
                            id: pinMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                const sub = pinSlot.winCount > 0
                                    ? (pinSlot.winCount === 1
                                        ? ("WS " + (pinSlot.wins[0].workspace ? pinSlot.wins[0].workspace.id : "?"))
                                        : (pinSlot.winCount + " WINDOWS"))
                                    : "";
                                dockWin.showTooltip(pinSlot.modelData.name, sub, pinSlot);
                            }
                            onExited: dockWin.hideTooltip()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    dockWin.openContextMenu(pinSlot.modelData, pinSlot);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    dockWin.closeContextMenu();
                                    dockWin.launchRequested(pinSlot.modelData);
                                } else {
                                    dockWin.handleAppClick(pinSlot.modelData);
                                }
                            }
                        }
                    }
                }

                // ---- Divider before unpinned running apps ----
                Item {
                    width: 5
                    height: 40
                    visible: dockWin.pinnedItems.length > 0 && dockWin.runningItems.length > 0
                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 22
                        radius: 1
                        color: Theme.alpha(Theme.text, 0.16)
                    }
                }

                // ---- 3. Unpinned Running Apps ----
                Repeater {
                    model: dockWin.runningItems

                    delegate: Item {
                        id: runSlot
                        required property var modelData
                        required property int index

                        readonly property var wins: modelData.windows || []
                        readonly property int winCount: wins.length
                        readonly property bool isFocused: !!modelData.focused
                        readonly property string tonalSlot: LucidAppIcons.slotFor(modelData.appClass || modelData.id || "", "", modelData.name || "")

                        width: 40
                        height: 46

                        Rectangle {
                            width: 38
                            height: 38
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: runMouse.containsMouse ? -3 : 0
                            radius: 11
                            color: runMouse.containsMouse
                                ? Theme.alpha(Theme.text, 0.14)
                                : (runSlot.isFocused ? Theme.alpha(Theme.accentSolid, 0.16) : Theme.alpha(Theme.text, 0.06))

                            scale: runMouse.pressed ? 0.90 : (runMouse.containsMouse ? 1.12 : 1.0)
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on y { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 130 } }

                            TonalAppIcon {
                                anchors.centerIn: parent
                                visible: runSlot.tonalSlot !== "" && valid
                                slot: runSlot.tonalSlot
                                size: 32
                                hovered: runMouse.containsMouse
                                scaleHint: 1.15
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 30
                                height: 30
                                source: runSlot.tonalSlot === "" ? (runSlot.modelData.icon || "") : ""
                                sourceSize.width: 64
                                sourceSize.height: 64
                                smooth: true
                                mipmap: true
                                visible: runSlot.tonalSlot === "" && status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: runSlot.tonalSlot === "" && (!runSlot.modelData.icon || runSlot.modelData.icon === "")
                                text: String(runSlot.modelData.name || "?").slice(0, 2).toUpperCase()
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }

                            Rectangle {
                                visible: runSlot.winCount >= 2
                                width: 15
                                height: 15
                                radius: 8
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: -3
                                anchors.rightMargin: -3
                                color: Theme.accentSolid
                                border.width: 1.5
                                border.color: dockWin.dockSurface

                                Text {
                                    anchors.centerIn: parent
                                    text: runSlot.winCount > 9 ? "9+" : String(runSlot.winCount)
                                    color: Theme._bgBase
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                    font.bold: true
                                }
                            }
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            spacing: 3

                            Repeater {
                                model: Math.min(4, runSlot.winCount)
                                Rectangle {
                                    required property int index
                                    readonly property bool activeDot: runSlot.wins[index] && runSlot.wins[index].isActive
                                    width: (runSlot.winCount === 1 && runSlot.isFocused) ? 12 : (activeDot ? 8 : 3)
                                    height: 3
                                    radius: 2
                                    color: (activeDot || (runSlot.winCount === 1 && runSlot.isFocused))
                                        ? Theme.accentSolid
                                        : Theme.alpha(Theme.text, 0.52)
                                    Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                            }
                        }

                        MouseArea {
                            id: runMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                const sub = runSlot.winCount === 1
                                    ? ("WS " + (runSlot.wins[0].workspace ? runSlot.wins[0].workspace.id : "?"))
                                    : (runSlot.winCount + " WINDOWS");
                                dockWin.showTooltip(runSlot.modelData.name, sub, runSlot);
                            }
                            onExited: dockWin.hideTooltip()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    dockWin.openContextMenu(runSlot.modelData, runSlot);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    dockWin.closeContextMenu();
                                    dockWin.launchRequested(runSlot.modelData);
                                } else {
                                    dockWin.handleAppClick(runSlot.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- Floating Monospace Tooltip above hovered dock icon ----
        Rectangle {
            id: tooltipBox
            visible: opacity > 0.01
            opacity: (dockWin.tooltipShown && !dockWin.menuOpen && dockWin.dockRevealed) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            x: Math.max(12, Math.min(dockContentRoot.width - width - 12, Math.round(dockWin.hoveredCenterX - width * 0.5)))
            y: Math.round(shell.y) - height - 10
            width: tipRow.implicitWidth + 20
            height: 28
            radius: 8
            color: Theme.alpha(Theme._bgBase, 0.96)
            border.width: 1
            border.color: Theme.borderAccent

            Row {
                id: tipRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: dockWin.hoveredLabel
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                }
                Text {
                    visible: dockWin.hoveredSub !== ""
                    text: dockWin.hoveredSub
                    color: Theme.accentSolid
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }
        }

        // ---- Right-click Context Menu (App actions + Dock/Wave quick toggles) ----
        Rectangle {
            id: contextMenuBox
            visible: dockWin.menuOpen
            x: Math.max(12, Math.min(dockContentRoot.width - width - 12, Math.round(dockWin.menuAnchorX - width * 0.5)))
            y: Math.max(8, Math.round(shell.y) - height - 10)
            width: 230
            height: menuCol.implicitHeight + 16
            radius: 12
            color: Theme.alpha(Theme._bgBase, 0.97)
            border.width: 1
            border.color: Theme.borderAccent

            HoverHandler {
                id: menuHover
                onHoveredChanged: {
                    if (hovered) menuAutoClose.stop();
                    else if (dockWin.menuOpen && !shellHover.hovered) menuAutoClose.restart();
                }
            }

            Column {
                id: menuCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 3

                // Header
                Text {
                    width: parent.width - 8
                    x: 6
                    text: dockWin.menuTarget ? String(dockWin.menuTarget.name || "APP").toUpperCase() : "DOCK & WAVE"
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    elide: Text.ElideRight
                    bottomPadding: 4
                }

                // Running windows list (when right-clicking a running app)
                Repeater {
                    model: (dockWin.menuTarget && dockWin.menuTarget.windows) ? dockWin.menuTarget.windows.slice(0, 5) : []
                    delegate: Rectangle {
                        required property var modelData
                        width: menuCol.width
                        height: 26
                        radius: 6
                        color: winItemMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.18) : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: "WS " + (modelData.workspace ? modelData.workspace.id : "?")
                                color: Theme.accentSolid
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: String(modelData.title || modelData["class"] || "Window")
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: winItemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dockWin.focusWindowRequested(modelData.address, modelData.workspace ? Number(modelData.workspace.id) : 0);
                                dockWin.closeContextMenu();
                            }
                        }
                    }
                }

                // App actions
                Rectangle {
                    visible: !!dockWin.menuTarget
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: newWinMouse.containsMouse ? Theme.alpha(Theme.text, 0.10) : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8
                        text: "NEW WINDOW"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: newWinMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.launchRequested(dockWin.menuTarget);
                            dockWin.closeContextMenu();
                        }
                    }
                }

                Rectangle {
                    visible: !!dockWin.menuTarget && !!dockWin.menuTarget.id
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: pinToggleMouse.containsMouse ? Theme.alpha(Theme.text, 0.10) : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8
                        text: (dockWin.menuTarget && dockWin.menuTarget.pinned) ? "UNPIN FROM DOCK" : "PIN TO DOCK"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: pinToggleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.togglePinRequested(dockWin.menuTarget.id);
                            dockWin.closeContextMenu();
                        }
                    }
                }

                Rectangle {
                    visible: !!dockWin.menuTarget && dockWin.menuTarget.windows && dockWin.menuTarget.windows.length > 0
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: closeAppMouse.containsMouse ? Theme.alpha(Theme.danger, 0.22) : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8
                        text: (dockWin.menuTarget && dockWin.menuTarget.windows && dockWin.menuTarget.windows.length > 1)
                            ? ("CLOSE ALL (" + dockWin.menuTarget.windows.length + ")")
                            : "CLOSE WINDOW"
                        color: Theme.danger
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                    MouseArea {
                        id: closeAppMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.closeAppRequested(dockWin.menuTarget.windows);
                            dockWin.closeContextMenu();
                        }
                    }
                }

                // Divider before global Dock/Wave settings
                Rectangle {
                    visible: !!dockWin.menuTarget
                    width: menuCol.width
                    height: 1
                    color: Theme.border
                }

                // Toggle Auto-Hide
                Rectangle {
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: autoHideMouse.containsMouse ? Theme.alpha(Theme.text, 0.10) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        Text {
                            Layout.fillWidth: true
                            text: "AUTO-HIDE DOCK"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                        Text {
                            text: dockWin.autoHide ? "ON" : "OFF"
                            color: dockWin.autoHide ? Theme.accentSolid : Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: autoHideMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.toggleAutoHideRequested();
                            dockWin.closeContextMenu();
                        }
                    }
                }

                // Toggle Audio Wave
                Rectangle {
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: waveToggleMouse.containsMouse ? Theme.alpha(Theme.text, 0.10) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        Text {
                            Layout.fillWidth: true
                            text: "AUDIO WAVE"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                        Text {
                            text: dockWin.waveEnabled ? "ON" : "OFF"
                            color: dockWin.waveEnabled ? Theme.accentSolid : Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: waveToggleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.toggleWaveRequested();
                            dockWin.closeContextMenu();
                        }
                    }
                }

                // Toggle Wave Layer (Bottom vs Top)
                Rectangle {
                    visible: dockWin.waveEnabled
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: waveLayerMouse.containsMouse ? Theme.alpha(Theme.text, 0.10) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        Text {
                            Layout.fillWidth: true
                            text: "WAVE LAYER"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                        Text {
                            text: dockWin.waveOnTop ? "TOP" : "DESKTOP"
                            color: Theme.accentSolid
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: waveLayerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.toggleWaveLayerRequested();
                            dockWin.closeContextMenu();
                        }
                    }
                }

                // Toggle Wave Position (Bottom vs Top edge)
                Rectangle {
                    visible: dockWin.waveEnabled
                    width: menuCol.width
                    height: 28
                    radius: 6
                    color: wavePosMouse.containsMouse ? Theme.alpha(Theme.text, 0.10) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        Text {
                            Layout.fillWidth: true
                            text: "WAVE POSITION"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                        Text {
                            text: dockWin.wavePosition === "top" ? "TOP" : "BOTTOM"
                            color: Theme.accentSolid
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: wavePosMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dockWin.toggleWavePositionRequested();
                            dockWin.closeContextMenu();
                        }
                    }
                }
            }
        }
    }
}
