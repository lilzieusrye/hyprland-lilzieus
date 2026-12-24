// ~/.config/quickshell/dock/DockSuite.qml
// Coordinates the shared CavaEngine, persistent dock pins/settings, live Hyprland window tracking,
// and per-screen AudioWave + Notch Dock instances.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import ".."

Scope {
    id: suite
    property var bar: null

    property bool dockEnabled: true
    property bool autoHide: true
    property bool waveEnabled: true
    property bool waveOnTop: false
    property string wavePosition: "bottom"
    property var pinnedIds: []
    property bool pinsLoaded: false

    property var clients: []
    property string activeAddr: ""
    property var fullscreenMonitors: ({})
    property bool allMonitorsFullscreen: false
    property bool gameModeSubmap: false
    property bool gameModeFile: false
    readonly property bool gameMode: gameModeSubmap || gameModeFile

    readonly property string stateDir: Quickshell.env("HOME") + "/.config/quickshell/state"
    readonly property string cfgPath: stateDir + "/dock.json"
    readonly property string pinsPath: stateDir + "/dock-pins.json"
    readonly property string gamePath: stateDir + "/gamemode.json"

    // Stereo FFT band count fed to cava (20 L + 20 R, smoothly interpolated to ~112 visual bars)
    readonly property int desiredBands: 40

    function stripDesktop(id) {
        return String(id || "").trim().replace(/\.desktop$/i, "");
    }

    function lookupEntry(key) {
        if (!key) return null;
        const k = String(key).trim();
        const bare = stripDesktop(k);
        return DesktopEntries.byId(bare)
            || DesktopEntries.byId(bare + ".desktop")
            || DesktopEntries.heuristicLookup(bare)
            || DesktopEntries.heuristicLookup(bare.toLowerCase())
            || null;
    }

    function resolveIcon(entry, fallbackClass) {
        if (entry && entry.icon) {
            const p = Quickshell.iconPath(entry.icon, true);
            if (p) return p;
        }
        if (fallbackClass) {
            const c = String(fallbackClass).toLowerCase();
            if (c === "org.quickshell") {
                const qsIcon = Quickshell.iconPath("preferences-system", true);
                if (qsIcon) return qsIcon;
            }
            const p2 = Quickshell.iconPath(c, true);
            if (p2) return p2;
        }
        return Quickshell.iconPath("application-x-executable", true) || "";
    }

    function seedDefaultPins() {
        const groups = [
            ["brave-browser", "com.brave.Browser", "zen", "firefox", "chromium", "google-chrome"],
            ["kitty", "alacritty", "foot", "wezterm"],
            ["antigravity", "code", "cursor", "dev.zed.Zed"],
            ["org.gnome.Nautilus", "thunar", "org.kde.dolphin", "nemo"],
            ["steam"],
            ["discord", "vesktop", "spotify", "vlc"]
        ];
        const picked = [];
        for (let g = 0; g < groups.length; g++) {
            for (let j = 0; j < groups[g].length; j++) {
                const cand = groups[g][j];
                const de = lookupEntry(cand);
                if (de && !de.noDisplay) {
                    const id = stripDesktop(de.id || cand);
                    if (picked.indexOf(id) < 0) {
                        picked.push(id);
                        break;
                    }
                }
            }
        }
        suite.pinnedIds = picked;
        savePins();
    }

    function saveConfig() {
        cfgFile.setText(JSON.stringify({
            dockEnabled: suite.dockEnabled,
            autoHide: suite.autoHide,
            waveEnabled: suite.waveEnabled,
            waveOnTop: suite.waveOnTop,
            wavePosition: suite.wavePosition
        }, null, 2) + "\n");
    }

    function savePins() {
        pinsFile.setText(JSON.stringify(suite.pinnedIds, null, 2) + "\n");
    }

    function togglePin(appId) {
        const id = stripDesktop(appId);
        if (!id) return;
        const next = suite.pinnedIds.slice();
        const idx = next.findIndex(x => stripDesktop(x).toLowerCase() === id.toLowerCase());
        if (idx >= 0) next.splice(idx, 1);
        else next.push(id);
        suite.pinnedIds = next;
        savePins();
    }

    function luaStr(s) {
        return "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "\\'") + "'";
    }

    function focusWindow(addr, wsId) {
        if (!addr) return;
        const lua = (wsId > 0 ? ("hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " })); ") : "")
            + "hl.dispatch(hl.dsp.focus({ window = " + luaStr("address:" + addr) + " }))";
        Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\"", "sh", lua]);
    }

    function closeWindow(addr) {
        if (!addr) return;
        const lua = "local w=nil for _,win in pairs(hl.get_windows()) do if win.address=="
            + luaStr(addr) + " then w=win break end end if w then hl.dispatch(hl.dsp.window.close({ window = w })) end";
        Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\"", "sh", lua]);
    }

    function closeAppWindows(windows) {
        if (!windows || windows.length === 0) return;
        const stmts = [];
        for (let i = 0; i < windows.length; i++) {
            const addr = windows[i] && windows[i].address;
            if (!addr) continue;
            stmts.push("for _,win in pairs(hl.get_windows()) do if win.address=="
                + luaStr(addr) + " then hl.dispatch(hl.dsp.window.close({ window = win })) break end end");
        }
        if (stmts.length > 0)
            Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\"", "sh", stmts.join("; ")]);
    }

    function launchItem(item) {
        if (!item) return;
        if (item.entry && typeof item.entry.execute === "function") {
            item.entry.execute();
            return;
        }
        const de = lookupEntry(item.id || item.appClass);
        if (de && typeof de.execute === "function") {
            de.execute();
            return;
        }
        const cmd = String(item.appClass || item.id || "").trim();
        if (cmd !== "")
            Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\"", "sh", "hl.exec_cmd(" + luaStr(cmd) + ")"]);
    }

    // Match an open Hyprland client to a pinned app id or canonical desktop id
    function matchPinnedIndex(c, pinMeta) {
        const cls = String(c["class"] || "").toLowerCase();
        const init = String(c.initialClass || "").toLowerCase();
        const de = lookupEntry(c["class"]) || lookupEntry(c.initialClass);
        const deId = de ? stripDesktop(de.id).toLowerCase() : "";

        for (let i = 0; i < pinMeta.length; i++) {
            const pm = pinMeta[i];
            if (deId && (deId === pm.idLower || deId === pm.entryIdLower)) return i;
            if (cls && (cls === pm.idLower || cls === pm.entryIdLower || cls === pm.wmClassLower)) return i;
            if (init && (init === pm.idLower || init === pm.entryIdLower || init === pm.wmClassLower)) return i;
            if (cls.length >= 4 && (pm.idLower.indexOf(cls) >= 0 || cls.indexOf(pm.idLower) >= 0)) return i;
            if (pm.nameLower.length >= 4 && (cls === pm.nameLower || init === pm.nameLower)) return i;
        }
        return -1;
    }

    // Computed pinned & unpinned running models
    readonly property var dockModels: {
        const pinMeta = [];
        for (let i = 0; i < suite.pinnedIds.length; i++) {
            const rawId = stripDesktop(suite.pinnedIds[i]);
            if (!rawId) continue;
            const de = lookupEntry(rawId);
            const entryId = de ? stripDesktop(de.id || rawId) : rawId;
            pinMeta.push({
                id: rawId,
                idLower: rawId.toLowerCase(),
                entryIdLower: entryId.toLowerCase(),
                wmClassLower: (de && de.startupClass) ? String(de.startupClass).toLowerCase() : "",
                name: (de && de.name) ? String(de.name) : rawId,
                nameLower: ((de && de.name) ? String(de.name) : rawId).toLowerCase(),
                icon: resolveIcon(de, rawId),
                entry: de,
                pinned: true,
                windows: [],
                focused: false
            });
        }

        const unpinnedMap = ({});
        const unpinnedOrder = [];
        const activeA = suite.activeAddr;

        for (let i = 0; i < suite.clients.length; i++) {
            const c = suite.clients[i];
            if (!c || c.hidden || !c.mapped) continue;
            const ws = c.workspace;
            if (ws && String(ws.name || "").indexOf("special:") === 0) continue;

            const isAct = activeA !== "" && String(c.address || "") === activeA;
            const winObj = {
                address: String(c.address || ""),
                title: String(c.title || ""),
                "class": String(c["class"] || ""),
                workspace: ws,
                isActive: isAct
            };

            const pIdx = matchPinnedIndex(c, pinMeta);
            if (pIdx >= 0) {
                pinMeta[pIdx].windows.push(winObj);
                if (isAct) pinMeta[pIdx].focused = true;
                continue;
            }

            const cls = String(c["class"] || c.initialClass || "").trim();
            if (!cls) continue;
            const de = lookupEntry(cls) || lookupEntry(c.initialClass);
            const groupId = de ? stripDesktop(de.id || cls) : cls;
            const key = groupId.toLowerCase();

            if (!unpinnedMap[key]) {
                unpinnedMap[key] = {
                    id: groupId,
                    appClass: cls,
                    name: (de && de.name) ? String(de.name) : cls,
                    icon: resolveIcon(de, cls),
                    entry: de,
                    pinned: false,
                    windows: [],
                    focused: false
                };
                unpinnedOrder.push(key);
            }
            unpinnedMap[key].windows.push(winObj);
            if (isAct) unpinnedMap[key].focused = true;
        }

        const running = [];
        for (let i = 0; i < unpinnedOrder.length; i++) {
            running.push(unpinnedMap[unpinnedOrder[i]]);
        }
        return { pinned: pinMeta, running: running };
    }

    function refreshClients() {
        if (!clientPoller.running) clientPoller.running = true;
    }

    Component.onCompleted: {
        refreshClients();
    }

    // ---- Persistent state files ----
    FileView {
        id: cfgFile
        path: suite.cfgPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text());
                if (typeof s.dockEnabled === "boolean") suite.dockEnabled = s.dockEnabled;
                if (typeof s.autoHide === "boolean") suite.autoHide = s.autoHide;
                if (typeof s.waveEnabled === "boolean") suite.waveEnabled = s.waveEnabled;
                if (typeof s.waveOnTop === "boolean") suite.waveOnTop = s.waveOnTop;
                if (s.wavePosition === "top" || s.wavePosition === "bottom") suite.wavePosition = s.wavePosition;
            } catch (e) {}
        }
        onLoadFailed: suite.saveConfig()
    }

    FileView {
        id: pinsFile
        path: suite.pinsPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const arr = JSON.parse(text());
                if (Array.isArray(arr) && arr.length > 0) {
                    suite.pinnedIds = arr.map(x => stripDesktop(x)).filter(x => x !== "");
                    suite.pinsLoaded = true;
                    return;
                }
            } catch (e) {}
            suite.pinsLoaded = true;
            suite.seedDefaultPins();
        }
        onLoadFailed: {
            suite.pinsLoaded = true;
            suite.seedDefaultPins();
        }
    }

    // ---- Reactive Hyprland client + active window + fullscreen tracking ----
    Process {
        id: clientPoller
        command: ["sh", "-c", "printf '%s\\n---ACTIVE---\\n%s\\n---MONS---\\n%s\\n---SUBMAP---\\n%s\\n' \"$(hyprctl clients -j)\" \"$(hyprctl activewindow -j)\" \"$(hyprctl monitors -j)\" \"$(hyprctl submap)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text;
                const sepA = "\n---ACTIVE---\n";
                const sepM = "\n---MONS---\n";
                const sepS = "\n---SUBMAP---\n";
                const idxA = raw.indexOf(sepA);
                const idxM = raw.indexOf(sepM);
                const idxS = raw.indexOf(sepS);
                const clientsJson = idxA >= 0 ? raw.slice(0, idxA) : raw;
                const activeJson = idxA >= 0 ? raw.slice(idxA + sepA.length, idxM >= 0 ? idxM : raw.length) : "";
                const monsJson = idxM >= 0 ? raw.slice(idxM + sepM.length, idxS >= 0 ? idxS : raw.length) : "";
                if (idxS >= 0) {
                    const sm = raw.slice(idxS + sepS.length).trim();
                    suite.gameModeSubmap = (sm === "game");
                }
                let parsedClients = [];
                try {
                    const parsed = JSON.parse(clientsJson);
                    if (Array.isArray(parsed)) {
                        suite.clients = parsed;
                        parsedClients = parsed;
                    }
                } catch (e) {}
                try {
                    const act = JSON.parse(activeJson);
                    suite.activeAddr = (act && act.address) ? String(act.address) : "";
                } catch (e) {
                    suite.activeAddr = "";
                }
                let fsMons = {};
                let allFs = false;
                try {
                    const mons = JSON.parse(monsJson);
                    if (Array.isArray(mons) && mons.length > 0) {
                        const wsToMon = {};
                        let activeCount = 0;
                        let fsCount = 0;
                        for (let i = 0; i < mons.length; i++) {
                            const m = mons[i];
                            if (!m || m.disabled) continue;
                            activeCount++;
                            const id = m.activeWorkspace ? m.activeWorkspace.id : null;
                            if (id !== null && id !== undefined) wsToMon[id] = m.name;
                        }
                        for (let i = 0; i < parsedClients.length; i++) {
                            const c = parsedClients[i];
                            // Hyprland fullscreen bitmask: 1 = maximize (bar visible), 2 = true fullscreen (bar hidden)
                            if (c && c.mapped && !c.hidden && (Number(c.fullscreen || 0) & 2) !== 0
                                && c.workspace && c.workspace.id !== undefined && c.workspace.id !== null
                                && wsToMon[c.workspace.id]) {
                                const monName = wsToMon[c.workspace.id];
                                if (!fsMons[monName]) {
                                    fsMons[monName] = true;
                                    fsCount++;
                                }
                            }
                        }
                        allFs = activeCount > 0 && fsCount >= activeCount;
                    }
                } catch (e) {}
                suite.fullscreenMonitors = fsMons;
                suite.allMonitorsFullscreen = allFs;
            }
        }
    }

    Timer {
        id: refreshDebounce
        interval: 40
        onTriggered: suite.refreshClients()
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            const n = ev.name;
            if (n === "submap") {
                suite.gameModeSubmap = (String(ev.data || "").trim() === "game");
                return;
            }
            if (n === "openwindow" || n === "closewindow" || n === "activewindow"
                || n === "activewindowv2" || n === "movewindow" || n === "movewindowv2"
                || n === "workspace" || n === "workspacev2" || n === "focusedmon"
                || n === "fullscreen" || n === "changefloatingmode"
                || n === "monitoradded" || n === "monitorremoved") {
                refreshDebounce.restart();
            }
        }
    }

    // ---- Game Mode state sync (shared with SidePanel & AppearancePage) ----
    FileView {
        id: gameModeView
        path: suite.gamePath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                suite.gameModeFile = (JSON.parse(text()).on === true);
            } catch (e) {
                suite.gameModeFile = false;
            }
        }
    }

    // ---- Shared PipeWire-gated Cava engine ----
    CavaEngine {
        id: cava
        enabled: suite.waveEnabled
        paused: suite.allMonitorsFullscreen || suite.gameMode
        bands: suite.desiredBands
    }

    // ---- Per-screen synchronized AudioWave + Notch Dock pair ----
    Variants {
        model: Quickshell.screens

        Scope {
            id: screenPair
            required property ShellScreen modelData
            readonly property string screenName: screenPair.modelData ? String(screenPair.modelData.name || "") : ""

            AudioWave {
                id: wave
                screen: screenPair.modelData
                levels: cava.levels
                frameTick: cava.frameTick
                waveActive: cava.active
                waveEnabled: suite.waveEnabled && !suite.gameMode && (screenPair.screenName === "" || !Boolean(suite.fullscreenMonitors[screenPair.screenName]))
                onTop: suite.waveOnTop
                position: suite.wavePosition
                topBarFadePx: suite.bar ? suite.bar.topBarFadePx : 0
                topBarFullWidth: suite.bar ? suite.bar.topBarFullWidth : false
                topBarSpans: (suite.bar && suite.bar.frameSpans && screenPair.screenName !== "" && suite.bar.frameSpans[screenPair.screenName])
                    ? suite.bar.frameSpans[screenPair.screenName]
                    : []
                dockLeft: dock.shellLeft
                dockRight: dock.shellRight
                dockReveal: dock.revealProgress
            }

            Dock {
                id: dock
                screen: screenPair.modelData
                dockEnabled: suite.dockEnabled
                suppressed: suite.gameMode || (screenPair.screenName !== "" && Boolean(suite.fullscreenMonitors[screenPair.screenName]))
                autoHide: suite.autoHide
                waveEnabled: suite.waveEnabled
                waveOnTop: suite.waveOnTop
                wavePosition: suite.wavePosition
                pinnedItems: suite.dockModels.pinned
                runningItems: suite.dockModels.running

                onLaunchRequested: item => suite.launchItem(item)
                onFocusWindowRequested: (addr, wsId) => suite.focusWindow(addr, wsId)
                onCloseWindowRequested: addr => suite.closeWindow(addr)
                onCloseAppRequested: wins => suite.closeAppWindows(wins)
                onTogglePinRequested: appId => suite.togglePin(appId)
                onToggleLauncherRequested: Quickshell.execDetached(["qs", "ipc", "call", "launcher", "toggle"])
                onToggleAutoHideRequested: {
                    suite.autoHide = !suite.autoHide;
                    suite.saveConfig();
                }
                onToggleWaveRequested: {
                    suite.waveEnabled = !suite.waveEnabled;
                    suite.saveConfig();
                }
                onToggleWaveLayerRequested: {
                    suite.waveOnTop = !suite.waveOnTop;
                    suite.saveConfig();
                }
                onToggleWavePositionRequested: {
                    suite.wavePosition = (suite.wavePosition === "top") ? "bottom" : "top";
                    suite.saveConfig();
                }
            }
        }
    }

    // ---- IPC handlers ----
    IpcHandler {
        target: "dock"
        function toggle(): void {
            suite.dockEnabled = !suite.dockEnabled;
            suite.saveConfig();
        }
        function show(): void {
            suite.dockEnabled = true;
            suite.saveConfig();
        }
        function hide(): void {
            suite.dockEnabled = false;
            suite.saveConfig();
        }
        function autohide(): void {
            suite.autoHide = !suite.autoHide;
            suite.saveConfig();
        }
    }

    IpcHandler {
        target: "audiowave"
        function toggle(): void {
            suite.waveEnabled = !suite.waveEnabled;
            suite.saveConfig();
        }
        function on(): void {
            suite.waveEnabled = true;
            suite.saveConfig();
        }
        function off(): void {
            suite.waveEnabled = false;
            suite.saveConfig();
        }
        function layer(): void {
            suite.waveOnTop = !suite.waveOnTop;
            suite.saveConfig();
        }
        function position(): void {
            suite.wavePosition = (suite.wavePosition === "top") ? "bottom" : "top";
            suite.saveConfig();
        }
        function setPosition(pos: string): void {
            if (pos === "top" || pos === "bottom") {
                suite.wavePosition = pos;
                suite.saveConfig();
            }
        }
        function demo(): void {
            cava.demoMode = !cava.demoMode;
        }
    }
}
