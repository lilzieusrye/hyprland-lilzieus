// ~/.config/quickshell/overview/WorkspaceOverview.qml
// Ultra-clear full-screen Workspace Overview (triggered only by SUPER+G):
// - Shows ONLY real workspaces (occupied + active) with zero wasted slots and no "+" tile
// - Mathematically maximizes tile size across the entire monitor for any workspace count
// - Live ScreencopyView previews + clean header per workspace + 1-click instant jump
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

Scope {
    id: root

    property bool open: false
    property bool mounted: false
    property bool everOpened: false
    property var targetScreen: Quickshell.screens[0]

    property var clients: []
    property var monMap: ({})
    property int focusedIdx: 0
    property string hoveredTitle: ""
    property string hoveredClass: ""

    // Drag state for optional window move/swap
    property bool dragging: false
    property string dragAddr: ""
    property int dropWsId: -1
    property string swapTargetAddr: ""

    readonly property var tlByAddr: {
        const m = ({});
        for (const t of Hyprland.toplevels.values) {
            if (!t) continue;
            const o = t.lastIpcObject;
            if (o && o.address && (t.wayland !== null || o.xwayland === true))
                m[o.address] = t;
        }
        return m;
    }

    readonly property int activeWsId: {
        for (const w of Hyprland.workspaces.values) {
            if (w && w.id > 0 && w.focused) return w.id;
        }
        const fm = Hyprland.focusedMonitor;
        if (fm && fm.activeWorkspace && fm.activeWorkspace.id > 0)
            return fm.activeWorkspace.id;
        return 1;
    }

    // Only existing workspaces (any workspace with windows + active workspace), sorted ascending
    readonly property var regularWsIds: {
        const seen = ({});
        const arr = [];
        function addId(id) {
            const n = Number(id);
            if (n > 0 && n <= 10 && !seen[n]) {
                seen[n] = true;
                arr.push(n);
            }
        }
        addId(root.activeWsId);
        for (const w of Hyprland.workspaces.values) {
            if (w && w.id > 0 && w.id <= 10) addId(w.id);
        }
        for (const c of root.clients) {
            if (c.workspace && c.workspace.id > 0) addId(c.workspace.id);
        }
        arr.sort((a, b) => a - b);
        return arr;
    }

    readonly property var specialWorkspaces: {
        const byName = ({});
        for (const c of root.clients) {
            const wn = c.workspace ? String(c.workspace.name || "") : "";
            if (wn.indexOf("special:") === 0) {
                if (!byName[wn]) byName[wn] = { name: wn, shortName: wn.slice(8), windows: [] };
                byName[wn].windows.push(c);
            }
        }
        const list = [];
        for (const k in byName) list.push(byName[k]);
        list.sort((a, b) => a.shortName.localeCompare(b.shortName));
        return list;
    }

    function clientsOnWs(wsId) {
        const arr = [];
        for (const c of root.clients) {
            if (c.workspace && Number(c.workspace.id) === wsId) arr.push(c);
        }
        return arr;
    }

    function iconFor(appClass) {
        if (!appClass) return "";
        const c = String(appClass);
        const de = DesktopEntries.heuristicLookup(c)
            || DesktopEntries.heuristicLookup(c.toLowerCase())
            || DesktopEntries.byId(c)
            || DesktopEntries.byId(c.toLowerCase());
        if (de && de.icon) {
            const p = Quickshell.iconPath(de.icon, true);
            if (p) return p;
        }
        const direct = Quickshell.iconPath(c.toLowerCase(), true);
        if (direct) return direct;
        return Quickshell.iconPath("application-x-executable", true) || "";
    }

    function luaStr(s) {
        return "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "\\'") + "'";
    }

    // Deferred Hyprland jump: Hyprland 0.57.2 restores focus to the previous window
    // when an Exclusive-keyboard-focus layer surface releases focus. Closing the overlay
    // first and executing the jump ~50ms later guarantees Hyprland never yanks us back!
    property string _pendingLua: ""

    Timer {
        id: pendingJumpTimer
        interval: 55
        onTriggered: {
            if (root._pendingLua !== "") {
                const code = root._pendingLua;
                root._pendingLua = "";
                root.runHypr(code);
            }
        }
    }

    Process {
        id: dispatchProc
        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) console.warn("[overview] hyprctl err:", text.trim())
        }
    }

    function runHypr(luaCode) {
        if (dispatchProc.running) {
            Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\"", "sh", luaCode]);
        } else {
            dispatchProc.command = ["sh", "-c", "hyprctl eval \"$1\"", "sh", luaCode];
            dispatchProc.running = true;
        }
    }

    function scheduleJump(luaCode) {
        root._pendingLua = luaCode;
        root.close();
        pendingJumpTimer.restart();
    }

    function focusWorkspace(wsId) {
        scheduleJump("hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " }))");
    }

    function focusWindow(addr, wsId) {
        const lua = (wsId > 0 ? ("hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " })); ") : "")
            + "hl.dispatch(hl.dsp.focus({ window = " + luaStr("address:" + addr) + " }))";
        scheduleJump(lua);
    }

    function toggleSpecial(shortName) {
        scheduleJump("hl.dispatch(hl.dsp.workspace.toggle_special(" + luaStr(shortName) + "))");
    }

    function moveWindowToWs(addr, wsId) {
        runHypr("hl.dispatch(hl.dsp.window.move({ workspace = " + wsId + ", follow = false, window = " + luaStr("address:" + addr) + " }))");
        refreshDelay.restart();
    }

    function swapWindows(addrA, addrB) {
        runHypr("hl.dispatch(hl.dsp.window.swap({ target = " + luaStr("address:" + addrB) + ", window = " + luaStr("address:" + addrA) + " }))");
        refreshDelay.restart();
    }

    function closeWindow(addr) {
        const lua = "local w=nil for _,win in pairs(hl.get_windows()) do if win.address==" + luaStr(addr) + " then w=win break end end if w then hl.dispatch(hl.dsp.window.close({ window = w })) end";
        runHypr(lua);
        refreshDelay.restart();
    }

    function screenForFocused() {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (const s of Quickshell.screens) {
                if (s.name === fm.name) return s;
            }
        }
        return Quickshell.screens[0];
    }

    function show() {
        root.targetScreen = screenForFocused();
        root.everOpened = true;
        root.mounted = true;
        root.hoveredTitle = "";
        root.hoveredClass = "";
        root.dragging = false;
        root.dragAddr = "";
        root.dropWsId = -1;
        root.swapTargetAddr = "";
        const idx = root.regularWsIds.indexOf(root.activeWsId);
        root.focusedIdx = idx >= 0 ? idx : 0;
        refreshState();
        unmountTimer.stop();
        root.open = true;
    }

    function close() {
        if (!root.open) return;
        root.open = false;
        root.dragging = false;
        root.dragAddr = "";
        root.dropWsId = -1;
        root.swapTargetAddr = "";
        unmountTimer.restart();
    }

    function toggle() {
        if (root.open) root.close();
        else root.show();
    }

    function refreshState() {
        if (!clientsProc.running) clientsProc.running = true;
        if (!monsProc.running) monsProc.running = true;
    }

    IpcHandler {
        target: "overview"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.close(); }
        function jump(ws: int): void { root.focusWorkspace(ws); }
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (!root.open) return;
            const n = ev.name;
            if (n === "openwindow" || n === "closewindow" || n === "movewindow"
                || n === "movewindowv2" || n === "workspace" || n === "workspacev2"
                || n === "activewindow" || n === "changefloatingmode" || n === "fullscreen") {
                refreshDelay.restart();
            }
        }
    }

    Timer {
        id: refreshDelay
        interval: 60
        onTriggered: if (root.open) root.refreshState()
    }

    Timer {
        id: unmountTimer
        interval: Theme.animMed + 80
        onTriggered: if (!root.open) root.mounted = false
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text);
                    if (Array.isArray(arr)) {
                        root.clients = arr.filter(c => c && c.mapped !== false && !c.hidden);
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: monsProc
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text);
                    if (Array.isArray(arr)) {
                        const m = ({});
                        for (const mon of arr) {
                            const scale = mon.scale || 1;
                            const rot = (mon.transform === 1 || mon.transform === 3 || mon.transform === 5 || mon.transform === 7);
                            m[mon.id] = {
                                x: mon.x || 0,
                                y: mon.y || 0,
                                w: (rot ? mon.height : mon.width) / scale,
                                h: (rot ? mon.width : mon.height) / scale,
                                name: mon.name
                            };
                        }
                        root.monMap = m;
                    }
                } catch (e) {}
            }
        }
    }

    Loader {
        active: root.mounted
        sourceComponent: PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "workspace-overview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property real monAspect: Math.max(1.2, Math.min(2.4, win.width / Math.max(1, win.height)))
            readonly property int totalSlots: Math.max(1, root.regularWsIds.length)
            readonly property int tileGap: 18

            // Fullscreen dark backdrop
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(Theme.bgPanel.r, Theme.bgPanel.g, Theme.bgPanel.b, root.open ? 0.88 : 0.0)
                Behavior on color { ColorAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }
            }

            // Keyboard navigation
            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) { root.close(); e.accepted = true; return; }
                    if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9) {
                        root.focusWorkspace(e.key - Qt.Key_0);
                        e.accepted = true;
                        return;
                    }
                    if (e.key === Qt.Key_0) { root.focusWorkspace(10); e.accepted = true; return; }
                    const n = root.regularWsIds.length;
                    if (n === 0) return;
                    if (e.key === Qt.Key_Left || e.key === Qt.Key_H) {
                        root.focusedIdx = (root.focusedIdx - 1 + n) % n;
                        e.accepted = true;
                        return;
                    }
                    if (e.key === Qt.Key_Right || e.key === Qt.Key_L) {
                        root.focusedIdx = (root.focusedIdx + 1) % n;
                        e.accepted = true;
                        return;
                    }
                    if (e.key === Qt.Key_Up || e.key === Qt.Key_K) {
                        if (root.focusedIdx - gridHost.bestGrid.cols >= 0) root.focusedIdx -= gridHost.bestGrid.cols;
                        e.accepted = true;
                        return;
                    }
                    if (e.key === Qt.Key_Down || e.key === Qt.Key_J) {
                        if (root.focusedIdx + gridHost.bestGrid.cols < n) root.focusedIdx += gridHost.bestGrid.cols;
                        e.accepted = true;
                        return;
                    }
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
                        const idx = Math.max(0, Math.min(n - 1, root.focusedIdx));
                        root.focusWorkspace(root.regularWsIds[idx]);
                        e.accepted = true;
                        return;
                    }
                }
            }

            // Fullscreen layout
            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 16
                anchors.bottomMargin: 16
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 12
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 1.03

                Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

                // ── Compact Top Bar ──
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 12

                    Text {
                        text: "WORKSPACES"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.bold: true
                        font.letterSpacing: 1.8
                    }

                    Rectangle {
                        height: 22
                        Layout.preferredWidth: wsMetaTxt.implicitWidth + 14
                        radius: 4
                        color: Theme.bgCard
                        border.width: 1
                        border.color: Theme.borderAccent
                        Text {
                            id: wsMetaTxt
                            anchors.centerIn: parent
                            text: root.regularWsIds.length + " WS  ·  " + root.clients.length + " WIN  ·  ACTIVE WS " + root.activeWsId
                            color: Theme.accentSolid
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: root.hoveredTitle !== ""
                        text: root.hoveredClass !== "" ? (root.hoveredClass + " — " + root.hoveredTitle) : root.hoveredTitle
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Item {
                        Layout.fillWidth: true
                        visible: root.hoveredTitle === ""
                    }

                    Text {
                        text: "[CLICK] JUMP   [1-9] WS   [DRAG] MOVE   [MMB] CLOSE WIN   [ESC / SUPER+G]"
                        color: Theme.textFaint
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                }

                // ── AREA-MAXIMIZED FULL-SCREEN WORKSPACE GRID ──
                Item {
                    id: gridHost
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property int headerH: 34
                    readonly property real availW: Math.max(240, width)
                    readonly property real availH: Math.max(180, height)

                    // Pick (cols, rows) that produces the largest possible workspace preview tiles!
                    readonly property var bestGrid: {
                        const n = win.totalSlots;
                        const gap = win.tileGap;
                        const aspect = win.monAspect;
                        const hh = headerH;
                        let bestCols = 1;
                        let bestRows = n;
                        let bestW = 0;

                        for (let c = 1; c <= n; c++) {
                            const r = Math.ceil(n / c);
                            const maxW = (availW - gap * (c - 1)) / c;
                            const maxH = (availH - gap * (r - 1)) / r;
                            // Reserve headerH for clean non-overlapping workspace title strip; preview below keeps monitor aspect
                            const previewHMax = Math.max(40, maxH - hh);
                            const tileW = Math.min(maxW, previewHMax * aspect);
                            if (tileW > bestW) {
                                bestW = tileW;
                                bestCols = c;
                                bestRows = r;
                            }
                        }
                        // When only 1 workspace exists, cap gently at 82% so it looks clearly framed as an overview
                        if (n === 1) bestW = Math.min(bestW, availW * 0.82);
                        const finalW = Math.floor(bestW);
                        const finalPreviewH = Math.floor(finalW / aspect);
                        const finalH = finalPreviewH + hh;
                        return {
                            cols: bestCols,
                            rows: bestRows,
                            tileW: finalW,
                            tileH: finalH,
                            previewH: finalPreviewH
                        };
                    }

                    readonly property real tileW: bestGrid.tileW
                    readonly property real tileH: bestGrid.tileH
                    readonly property real previewH: bestGrid.previewH
                    readonly property int cols: bestGrid.cols
                    readonly property int rows: bestGrid.rows
                    readonly property real usedW: cols * tileW + (cols - 1) * win.tileGap
                    readonly property real usedH: rows * tileH + (rows - 1) * win.tileGap

                    Item {
                        id: gridArea
                        anchors.centerIn: parent
                        width: gridHost.usedW
                        height: gridHost.usedH

                        function rowItemCount(row) {
                            return (row === gridHost.rows - 1)
                                ? (win.totalSlots - row * gridHost.cols)
                                : gridHost.cols;
                        }
                        function slotX(idx) {
                            const row = Math.floor(idx / gridHost.cols);
                            const col = idx % gridHost.cols;
                            const rc = rowItemCount(row);
                            const rowW = rc * gridHost.tileW + (rc - 1) * win.tileGap;
                            const offsetX = (gridArea.width - rowW) / 2;
                            return offsetX + col * (gridHost.tileW + win.tileGap);
                        }
                        function slotY(idx) {
                            return Math.floor(idx / gridHost.cols) * (gridHost.tileH + win.tileGap);
                        }
                        function slotWsAtPoint(px, py) {
                            for (let i = 0; i < root.regularWsIds.length; i++) {
                                const sx = slotX(i);
                                const sy = slotY(i);
                                if (px >= sx && px <= sx + gridHost.tileW && py >= sy && py <= sy + gridHost.tileH)
                                    return root.regularWsIds[i];
                            }
                            return -1;
                        }
                        function windowAtPoint(px, py, excludeAddr) {
                            for (let i = 0; i < winRepeater.count; i++) {
                                const item = winRepeater.itemAt(i);
                                if (!item || !item.visible || item.addr === excludeAddr) continue;
                                if (px >= item.restX && px <= item.restX + item.restW
                                    && py >= item.restY && py <= item.restY + item.restH) {
                                    return item.addr;
                                }
                            }
                            return "";
                        }

                        // ── Workspace Cards (100% real workspaces, no "+" tile) ──
                        Repeater {
                            model: root.regularWsIds
                            delegate: Rectangle {
                                id: wsTile
                                required property int modelData
                                required property int index

                                readonly property bool isActive: modelData === root.activeWsId
                                readonly property bool isKeyFocused: index === root.focusedIdx
                                readonly property bool isDrop: root.dragging && root.dropWsId === modelData
                                readonly property var wsClients: root.clientsOnWs(modelData)

                                x: gridArea.slotX(index)
                                y: gridArea.slotY(index)
                                width: gridHost.tileW
                                height: gridHost.tileH
                                radius: Theme.radius + 2
                                clip: true
                                color: isDrop
                                    ? Theme.alpha(Theme.ok, 0.16)
                                    : (isActive ? Theme.alpha(Theme.bgCard, 0.98) : Theme.alpha(Theme.bgPanel, 0.92))
                                border.width: (isActive || isDrop || isKeyFocused || tileHover.hovered) ? 2 : 1
                                border.color: isDrop
                                    ? Theme.ok
                                    : (isActive
                                        ? Theme.accentSolid
                                        : (tileHover.hovered || isKeyFocused ? Theme.text : Theme.borderAccent))

                                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                                // Clean top header strip (never overlaps windows underneath!)
                                Rectangle {
                                    id: tileHeader
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: gridHost.headerH
                                    color: wsTile.isActive
                                        ? Theme.alpha(Theme.accentSolid, 0.16)
                                        : Theme.alpha(Theme.bgCard, 0.92)

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: 1
                                        color: wsTile.isActive ? Theme.alpha(Theme.accentSolid, 0.5) : Theme.border
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 8

                                        Rectangle {
                                            height: 22
                                            Layout.preferredWidth: numBadge.implicitWidth + 14
                                            radius: 4
                                            color: wsTile.isActive ? Theme.accentSolid : Theme.bgPanel
                                            border.width: wsTile.isActive ? 0 : 1
                                            border.color: Theme.borderAccent
                                            Text {
                                                id: numBadge
                                                anchors.centerIn: parent
                                                text: "WS " + wsTile.modelData
                                                color: wsTile.isActive ? Theme.bgPanel : Theme.text
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            visible: wsTile.isActive
                                            text: "CURRENT"
                                            color: Theme.accentSolid
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                            font.letterSpacing: 1.0
                                        }

                                        Item { Layout.fillWidth: true }

                                        // Quick visual row of app icons on this workspace
                                        Row {
                                            spacing: 4
                                            Repeater {
                                                model: wsTile.wsClients.slice(0, 6)
                                                delegate: Image {
                                                    required property var modelData
                                                    readonly property string src: root.iconFor(modelData["class"] || modelData.initialClass || "")
                                                    visible: src !== ""
                                                    width: 16; height: 16
                                                    source: src
                                                    sourceSize: Qt.size(32, 32)
                                                    smooth: true
                                                }
                                            }
                                        }

                                        Text {
                                            text: wsTile.wsClients.length > 0 ? (wsTile.wsClients.length + " WIN") : "EMPTY"
                                            color: Theme.textDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                        }
                                    }
                                }

                                // Empty workspace center label
                                Text {
                                    visible: wsTile.wsClients.length === 0
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: gridHost.headerH + (gridHost.previewH - implicitHeight) / 2
                                    text: wsTile.modelData < 10 ? ("0" + wsTile.modelData) : String(wsTile.modelData)
                                    color: wsTile.isActive ? Theme.alpha(Theme.accentSolid, 0.35) : Theme.alpha(Theme.textFaint, 0.38)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 52
                                    font.bold: true
                                }

                                HoverHandler { id: tileHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.focusWorkspace(wsTile.modelData)
                                }
                            }
                        }

                        // ── Live Window Previews positioned strictly inside each tile's preview area ──
                        Repeater {
                            id: winRepeater
                            model: root.clients
                            delegate: Rectangle {
                                id: thumb
                                required property var modelData

                                readonly property string addr: String(modelData.address || "")
                                readonly property int wsId: modelData.workspace ? Number(modelData.workspace.id) : -1
                                readonly property int slotIdx: root.regularWsIds.indexOf(wsId)
                                readonly property bool validSlot: slotIdx >= 0
                                readonly property string appClass: String(modelData["class"] || modelData.initialClass || "")
                                readonly property string winTitle: String(modelData.title || appClass)
                                readonly property bool isFocused: modelData.focusHistoryID === 0
                                readonly property var toplevel: root.tlByAddr[addr] || null
                                readonly property string iconSrc: root.iconFor(appClass)

                                readonly property var mon: {
                                    const m = root.monMap[modelData.monitor];
                                    if (m) return m;
                                    return { x: 0, y: 0, w: Math.max(1, win.width), h: Math.max(1, win.height) };
                                }

                                readonly property real pad: 8
                                readonly property real usableW: gridHost.tileW - pad * 2
                                readonly property real usableH: gridHost.previewH - pad * 2
                                readonly property real relX: ((modelData.at ? modelData.at[0] : 0) - mon.x) / Math.max(1, mon.w)
                                readonly property real relY: ((modelData.at ? modelData.at[1] : 0) - mon.y) / Math.max(1, mon.h)
                                readonly property real relW: (modelData.size ? modelData.size[0] : 200) / Math.max(1, mon.w)
                                readonly property real relH: (modelData.size ? modelData.size[1] : 150) / Math.max(1, mon.h)

                                readonly property real cW: Math.max(44, Math.min(usableW, relW * usableW))
                                readonly property real cH: Math.max(34, Math.min(usableH, relH * usableH))
                                readonly property real cX: Math.max(0, Math.min(usableW - cW, relX * usableW))
                                readonly property real cY: Math.max(0, Math.min(usableH - cH, relY * usableH))

                                readonly property real restX: (validSlot ? gridArea.slotX(slotIdx) : 0) + pad + cX + 2
                                readonly property real restY: (validSlot ? gridArea.slotY(slotIdx) : 0) + gridHost.headerH + pad + cY + 2
                                readonly property real restW: Math.max(40, cW - 4)
                                readonly property real restH: Math.max(30, cH - 4)

                                readonly property bool isSwapTarget: root.dragging && root.swapTargetAddr === addr
                                property bool isDraggingThis: false
                                property real dragCurX: 0
                                property real dragCurY: 0
                                property bool everHadContent: false

                                visible: validSlot
                                x: isDraggingThis ? dragCurX : restX
                                y: isDraggingThis ? dragCurY : restY
                                width: restW
                                height: restH
                                radius: 6
                                clip: true
                                z: isDraggingThis ? 100 : (modelData.floating ? 8 : (thumbMouse.containsMouse ? 6 : 2))
                                scale: isDraggingThis ? 1.04 : 1.0
                                opacity: isDraggingThis ? 0.92 : 1.0
                                color: Theme.bgCard
                                border.width: (isDraggingThis || isSwapTarget || isFocused || thumbMouse.containsMouse) ? 2 : 1
                                border.color: isSwapTarget
                                    ? Theme.ok
                                    : (isDraggingThis || thumbMouse.containsMouse ? Theme.accentSolid : (isFocused ? Theme.accent : Theme.borderAccent))

                                Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                                // Live Wayland window preview (crisp aspect-fit, no distortion!)
                                ScreencopyView {
                                    id: preview
                                    anchors.centerIn: parent
                                    constraintSize.width: Math.max(1, Math.round(thumb.width))
                                    constraintSize.height: Math.max(1, Math.round(thumb.height))
                                    captureSource: root.everOpened && thumb.toplevel ? thumb.toplevel.wayland : null
                                    live: root.open
                                    visible: thumb.everHadContent || hasContent
                                    onHasContentChanged: if (hasContent) thumb.everHadContent = true

                                    transform: Scale {
                                        origin.x: preview.width / 2
                                        origin.y: preview.height / 2
                                        xScale: (preview.width > 0 && preview.height > 0)
                                            ? Math.min(thumb.width / preview.width, thumb.height / preview.height)
                                            : 1
                                        yScale: xScale
                                    }
                                }

                                // Fallback centered icon + class when frame hasn't arrived yet
                                Column {
                                    visible: !(thumb.everHadContent || preview.hasContent)
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Image {
                                        visible: thumb.iconSrc !== ""
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 32; height: 32
                                        source: thumb.iconSrc
                                        sourceSize: Qt.size(64, 64)
                                        smooth: true
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: Math.min(implicitWidth, thumb.width - 14)
                                        text: thumb.appClass
                                        color: Theme.textDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                }

                                // Readable bottom title bar inside each window preview
                                Rectangle {
                                    visible: thumb.width >= 75 && thumb.height >= 44
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 26
                                    color: Theme.alpha(Theme.bgPanel, 0.86)
                                    z: 5

                                    Row {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        Image {
                                            visible: thumb.iconSrc !== ""
                                            width: 15; height: 15
                                            source: thumb.iconSrc
                                            sourceSize: Qt.size(30, 30)
                                            smooth: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: thumb.winTitle
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                            width: Math.max(20, parent.width - (thumb.iconSrc !== "" ? 24 : 0))
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }

                                // Unified click + touchpad-safe drag (18px threshold) + middle-click close
                                MouseArea {
                                    id: thumbMouse
                                    anchors.fill: parent
                                    z: 6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton

                                    property real pressSceneX: 0
                                    property real pressSceneY: 0
                                    property real startRestX: 0
                                    property real startRestY: 0
                                    property bool leftDown: false

                                    onContainsMouseChanged: {
                                        if (containsMouse) {
                                            root.hoveredTitle = thumb.winTitle;
                                            root.hoveredClass = thumb.appClass;
                                        } else if (root.hoveredTitle === thumb.winTitle) {
                                            root.hoveredTitle = "";
                                            root.hoveredClass = "";
                                        }
                                    }

                                    onPressed: mouse => {
                                        if (mouse.button === Qt.MiddleButton) {
                                            root.closeWindow(thumb.addr);
                                            mouse.accepted = true;
                                            return;
                                        }
                                        const p = thumb.mapToItem(gridArea, mouse.x, mouse.y);
                                        pressSceneX = p.x;
                                        pressSceneY = p.y;
                                        startRestX = thumb.restX;
                                        startRestY = thumb.restY;
                                        leftDown = true;
                                        mouse.accepted = true;
                                    }

                                    onPositionChanged: mouse => {
                                        if (!leftDown) return;
                                        const p = thumb.mapToItem(gridArea, mouse.x, mouse.y);
                                        const dx = p.x - pressSceneX;
                                        const dy = p.y - pressSceneY;
                                        if (!thumb.isDraggingThis && (dx * dx + dy * dy) > 324) {
                                            thumb.isDraggingThis = true;
                                            root.dragging = true;
                                            root.dragAddr = thumb.addr;
                                        }
                                        if (thumb.isDraggingThis) {
                                            thumb.dragCurX = startRestX + dx;
                                            thumb.dragCurY = startRestY + dy;
                                            const cx = thumb.dragCurX + thumb.width / 2;
                                            const cy = thumb.dragCurY + thumb.height / 2;
                                            const tws = gridArea.slotWsAtPoint(cx, cy);
                                            root.dropWsId = tws;
                                            root.swapTargetAddr = (tws === thumb.wsId) ? gridArea.windowAtPoint(cx, cy, thumb.addr) : "";
                                        }
                                    }

                                    onReleased: mouse => {
                                        if (mouse.button === Qt.MiddleButton) return;
                                        leftDown = false;
                                        if (thumb.isDraggingThis) {
                                            const cx = thumb.dragCurX + thumb.width / 2;
                                            const cy = thumb.dragCurY + thumb.height / 2;
                                            const swapAddr = gridArea.windowAtPoint(cx, cy, thumb.addr);
                                            const targetWs = gridArea.slotWsAtPoint(cx, cy);
                                            thumb.isDraggingThis = false;
                                            root.dragging = false;
                                            root.dragAddr = "";
                                            root.dropWsId = -1;
                                            root.swapTargetAddr = "";

                                            if (swapAddr !== "" && targetWs === thumb.wsId) {
                                                root.swapWindows(thumb.addr, swapAddr);
                                            } else if (targetWs > 0 && targetWs !== thumb.wsId) {
                                                root.moveWindowToWs(thumb.addr, targetWs);
                                            }
                                        } else {
                                            // Instant 1-click jump to workspace + focus window!
                                            root.focusWindow(thumb.addr, thumb.wsId);
                                        }
                                    }

                                    onCanceled: {
                                        leftDown = false;
                                        if (thumb.isDraggingThis) {
                                            thumb.isDraggingThis = false;
                                            root.dragging = false;
                                            root.dragAddr = "";
                                            root.dropWsId = -1;
                                            root.swapTargetAddr = "";
                                        }
                                    }
                                }

                                // Hover close button (sits above thumbMouse at z: 10)
                                Rectangle {
                                    visible: (thumbMouse.containsMouse || clBtnHov.hovered) && !thumb.isDraggingThis && thumb.width >= 60
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 6
                                    width: 24; height: 24; radius: 4
                                    color: clBtnHov.hovered ? Theme.danger : Theme.alpha(Theme.bgPanel, 0.92)
                                    border.width: 1
                                    border.color: clBtnHov.hovered ? Theme.danger : Theme.borderAccent
                                    z: 10

                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: clBtnHov.hovered ? Theme.bgPanel : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                    HoverHandler { id: clBtnHov }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.closeWindow(thumb.addr)
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: thumbMouse.containsMouse && !thumb.isDraggingThis
                                    color: Theme.alpha(Theme.accentSolid, 0.08)
                                }
                            }
                        }
                    }
                }

                // Active Special Workspaces strip (only visible if any scratchpads exist)
                Row {
                    visible: root.specialWorkspaces.length > 0
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "SCRATCHPADS"
                        color: Theme.textFaint
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Repeater {
                        model: root.specialWorkspaces
                        delegate: Rectangle {
                            required property var modelData
                            height: 28
                            width: spRow.implicitWidth + 18
                            radius: 5
                            color: spHover.hovered ? Theme.alpha(Theme.accentSolid, 0.16) : Theme.bgCard
                            border.width: 1
                            border.color: spHover.hovered ? Theme.accentSolid : Theme.borderAccent

                            Row {
                                id: spRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: modelData.shortName.toUpperCase()
                                    color: Theme.accentSolid
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Text {
                                    text: "(" + modelData.windows.length + ")"
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                            }

                            HoverHandler { id: spHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleSpecial(modelData.shortName)
                            }
                        }
                    }
                }
            }
        }
    }
}
