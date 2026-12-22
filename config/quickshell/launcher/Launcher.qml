// ~/.config/quickshell/launcher/Launcher.qml
// Minimal, modern Spotlight/Raycast-style Quickshell command palette:
// Apps (fuzzy + MRU + open windows) | Clips (filterable cliphist + full text/image/color preview) | Themes
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../icons"

Scope {
    id: root

    property bool open: false
    property bool mounted: false
    property var targetScreen: Quickshell.screens[0]

    // Modes: "apps" | "clipboard" | "theme"
    property string mode: "apps"
    property string clipFilter: "all"   // "all" | "text" | "image"
    property string query: ""
    property int selectedIdx: 0
    property bool wipeArmed: false

    property var usageMap: ({})
    property var openClients: []
    property var themeList: []

    readonly property string home: Quickshell.env("HOME")
    readonly property string usagePath: home + "/.config/quickshell/state/launcher-usage.json"
    readonly property bool isDarkMode: (0.2126 * Theme._bgBase.r + 0.7152 * Theme._bgBase.g + 0.0722 * Theme._bgBase.b) <= 0.5

    // Cohesive radius scale derived gracefully from Theme.radius
    readonly property int rShell: Theme.radius === 0 ? 0 : Math.min(20, Math.max(14, Math.round(Theme.radius * 0.58)))
    readonly property int rCard:  rShell === 0 ? 0 : 12
    readonly property int rRow:   rShell === 0 ? 0 : 10
    readonly property int rPill:  rShell === 0 ? 0 : 8

    readonly property var modeDefs: [
        { id: "apps",      label: "Apps",   icon: "apps",          hint: "Search apps or open windows…" },
        { id: "clipboard", label: "Clips",  icon: "content_paste", hint: "Search clipboard history…" },
        { id: "theme",     label: "Themes", icon: "palette",       hint: "Switch theme, dark/light, or Matugen…" }
    ]

    ClipBackend { id: clip }

    FileView {
        id: usageFile
        path: root.usagePath
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (parsed && typeof parsed === "object") root.usageMap = parsed;
            } catch (e) {}
        }
    }

    function recordUsage(appId) {
        if (!appId) return;
        const next = Object.assign({}, root.usageMap);
        next[appId] = (next[appId] || 0) + 1;
        root.usageMap = next;
        usageFile.setText(JSON.stringify(next));
    }

    function prettyThemeName(raw) {
        return String(raw || "")
            .replace(/[-_]+/g, " ")
            .replace(/\b\w/g, c => c.toUpperCase());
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

    function openMode(m) {
        const valid = (m === "clipboard" || m === "theme") ? m : "apps";
        root.targetScreen = screenForFocused();
        root.mode = valid;
        root.clipFilter = "all";
        root.query = "";
        root.selectedIdx = 0;
        root.wipeArmed = false;
        root.mounted = true;
        unmountTimer.stop();
        if (valid === "clipboard") clip.refresh();
        if (valid === "theme") themeListProc.running = true;
        if (!clientsProc.running) clientsProc.running = true;
        root.open = true;
    }

    function close() {
        if (!root.open) return;
        root.open = false;
        root.wipeArmed = false;
        unmountTimer.restart();
    }

    function toggleMode(m) {
        const target = (m === "clipboard" || m === "theme") ? m : "apps";
        if (root.open && root.mode === target) root.close();
        else root.openMode(target);
    }

    function switchMode(m) {
        root.mode = m;
        root.query = "";
        root.selectedIdx = 0;
        root.wipeArmed = false;
        if (m === "clipboard") {
            root.clipFilter = "all";
            clip.refresh();
        }
        if (m === "theme") themeListProc.running = true;
    }

    function cycleMode(dir) {
        let idx = 0;
        for (let i = 0; i < modeDefs.length; i++) {
            if (modeDefs[i].id === root.mode) { idx = i; break; }
        }
        const next = (idx + dir + modeDefs.length) % modeDefs.length;
        switchMode(modeDefs[next].id);
    }

    function handleQueryEdit(raw) {
        if (root.mode === "apps") {
            if (raw === ">clip ")  { switchMode("clipboard"); return; }
            if (raw === ">theme ") { switchMode("theme"); return; }
        }
        root.query = raw;
        root.selectedIdx = 0;
        root.wipeArmed = false;
    }

    function fuzzyScore(text, needle) {
        if (!needle) return 1;
        const t = String(text || "").toLowerCase();
        const n = needle.toLowerCase();
        if (!t) return 0;
        if (t === n) return 1000;
        if (t.indexOf(n) === 0) return 700 - Math.min(200, t.length);
        const wordIdx = t.indexOf(" " + n);
        if (wordIdx >= 0) return 520 - wordIdx;
        const subIdx = t.indexOf(n);
        if (subIdx >= 0) return 380 - subIdx;
        let ti = 0, ni = 0, score = 0, streak = 0;
        while (ti < t.length && ni < n.length) {
            if (t.charCodeAt(ti) === n.charCodeAt(ni)) {
                ni++;
                streak++;
                score += 12 + streak * 6;
                if (ti === 0 || t.charAt(ti - 1) === " " || t.charAt(ti - 1) === "-" || t.charAt(ti - 1) === "_")
                    score += 15;
            } else {
                streak = 0;
            }
            ti++;
        }
        return ni === n.length ? Math.max(1, score - Math.floor(t.length * 0.4)) : 0;
    }

    readonly property var openByClass: {
        const m = ({});
        for (const c of root.openClients) {
            const cls = String(c["class"] || c.initialClass || "").toLowerCase();
            if (!cls) continue;
            if (!m[cls]) m[cls] = c;
        }
        return m;
    }

    function findOpenWindow(entry) {
        if (!entry) return null;
        const keys = [
            String(entry.id || "").toLowerCase(),
            String(entry.id || "").toLowerCase().replace(/\.desktop$/, ""),
            String(entry.name || "").toLowerCase()
        ];
        for (const k of keys) {
            if (k && root.openByClass[k]) return root.openByClass[k];
        }
        for (const cls in root.openByClass) {
            if (cls.length >= 3 && (keys[1].indexOf(cls) >= 0 || cls.indexOf(keys[1]) >= 0))
                return root.openByClass[cls];
        }
        return null;
    }

    readonly property var clipCounts: {
        let img = 0, txt = 0;
        for (const c of clip.entries) {
            if (c.isImage) img++;
            else txt++;
        }
        return { all: clip.entries.length, text: txt, image: img };
    }

    readonly property var results: {
        const q = root.query.trim();
        const out = [];

        if (root.mode === "apps") {
            const seen = ({});
            const scored = [];
            const apps = DesktopEntries.applications ? DesktopEntries.applications.values : [];
            for (const e of apps) {
                if (!e || e.noDisplay) continue;
                const name = String(e.name || "").trim();
                if (!name) continue;
                const key = (e.id || name).toLowerCase();
                if (seen[key]) continue;
                seen[key] = true;

                let s = 1;
                if (q !== "") {
                    const sName = fuzzyScore(name, q);
                    const sGen = Math.floor(fuzzyScore(e.genericName || "", q) * 0.75);
                    const sId = Math.floor(fuzzyScore(e.id || "", q) * 0.8);
                    const sCom = Math.floor(fuzzyScore(e.comment || "", q) * 0.55);
                    const kwStr = Array.isArray(e.keywords) ? e.keywords.join(" ") : "";
                    const sKw = Math.floor(fuzzyScore(kwStr, q) * 0.65);
                    s = Math.max(sName, sGen, sId, sCom, sKw);
                    if (s <= 0) continue;
                }
                const uses = root.usageMap[e.id] || 0;
                const openWin = findOpenWindow(e);
                const rank = s + Math.min(240, uses * 18) + (openWin && q === "" ? 40 : 0);
                scored.push({
                    kind: "app",
                    entry: e,
                    id: e.id || name,
                    title: name,
                    sub: String(e.genericName || e.comment || ""),
                    icon: e.icon ? (Quickshell.iconPath(e.icon, true) || "") : "",
                    openWin: openWin,
                    tag: openWin
                        ? (openWin.workspace && Number(openWin.workspace.id) > 0
                            ? ("WS " + openWin.workspace.id)
                            : "Scratch")
                        : "",
                    rank: rank
                });
            }

            if (q !== "") {
                for (const c of root.openClients) {
                    const wt = String(c.title || "");
                    const wc = String(c["class"] || "");
                    const sc = Math.max(fuzzyScore(wt, q), Math.floor(fuzzyScore(wc, q) * 0.8));
                    if (sc >= 120) {
                        const de = DesktopEntries.heuristicLookup(wc) || DesktopEntries.heuristicLookup(wc.toLowerCase());
                        scored.push({
                            kind: "window",
                            addr: c.address,
                            wsId: c.workspace ? Number(c.workspace.id) : 0,
                            appClass: wc,
                            id: "win:" + c.address,
                            title: wt || wc,
                            sub: "Open window · " + wc,
                            icon: (de && de.icon) ? (Quickshell.iconPath(de.icon, true) || "") : (Quickshell.iconPath(wc.toLowerCase(), true) || ""),
                            tag: "WS " + (c.workspace ? c.workspace.id : "?"),
                            rank: sc + 110
                        });
                    }
                }
            }

            scored.sort((a, b) => b.rank - a.rank || a.title.localeCompare(b.title));
            return scored.slice(0, 60);
        }

        if (root.mode === "clipboard") {
            const ql = q.toLowerCase();
            for (const c of clip.entries) {
                if (root.clipFilter === "image" && !c.isImage) continue;
                if (root.clipFilter === "text" && c.isImage) continue;
                if (ql !== "") {
                    const hay = (c.text + " " + c.meta + " " + (c.isImage ? "image" : "")).toLowerCase();
                    if (hay.indexOf(ql) < 0) continue;
                }
                out.push({
                    kind: "clip",
                    id: c.id,
                    title: c.text,
                    sub: c.meta,
                    tag: c.isImage ? (c.format || "IMG") : (c.contentKind === "url" ? "URL" : (c.contentKind === "color" ? "HEX" : "")),
                    isImage: c.isImage,
                    contentKind: c.contentKind,
                    entry: c
                });
                if (out.length >= 80) break;
            }
            return out;
        }

        if (root.mode === "theme") {
            const specials = [
                {
                    kind: "theme_action",
                    id: "__toggle__",
                    title: root.isDarkMode ? "Switch to Light Mode" : "Switch to Dark Mode",
                    sub: root.isDarkMode
                        ? "Flip active theme & apps to light appearance"
                        : "Flip active theme & apps to dark appearance",
                    tag: root.isDarkMode ? "Light" : "Dark",
                    iconName: root.isDarkMode ? "light_mode" : "dark_mode",
                    arg: "toggle"
                },
                { kind: "theme_action", id: "__auto__", title: "Auto — Matugen", sub: "Generate palette from current wallpaper", tag: "Auto", iconName: "auto_awesome", arg: "auto" }
            ];
            const all = specials.concat(root.themeList.map(t => ({
                kind: "theme_preset",
                id: t.name,
                title: root.prettyThemeName(t.name),
                sub: t.desc || "Color preset",
                tag: t.active ? "Active" : "",
                iconName: "palette",
                active: t.active
            })));
            if (q === "") return all;
            return all.filter(it => fuzzyScore(it.title + " " + it.sub + " " + it.id, q) > 0);
        }

        return out;
    }

    onResultsChanged: {
        if (root.results.length === 0) root.selectedIdx = 0;
        else if (root.selectedIdx >= root.results.length) root.selectedIdx = root.results.length - 1;
        else if (root.selectedIdx < 0) root.selectedIdx = 0;
    }

    function launchApp(entry) {
        if (!entry) return;
        recordUsage(entry.id || entry.name);
        if (typeof entry.execute === "function") {
            entry.execute();
        } else if (entry.command && entry.command.length > 0) {
            if (entry.runInTerminal) Quickshell.execDetached(["kitty", "-e"].concat(entry.command));
            else Quickshell.execDetached(entry.command);
        }
    }

    property string _pendingFocusLua: ""

    Timer {
        id: pendingFocusTimer
        interval: 55
        onTriggered: {
            if (root._pendingFocusLua !== "") {
                const lua = root._pendingFocusLua;
                root._pendingFocusLua = "";
                Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\"", "sh", lua]);
            }
        }
    }

    function scheduleFocusWindow(addr, wsId) {
        const safe = String(addr).replace(/\\/g, "\\\\").replace(/'/g, "\\'");
        root._pendingFocusLua = (wsId > 0 ? ("hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " })); ") : "")
            + "hl.dispatch(hl.dsp.focus({ window = 'address:" + safe + "' }))";
        root.close();
        pendingFocusTimer.restart();
    }

    function activateItem(item, shiftHeld) {
        if (!item) return;

        if (item.kind === "app") {
            if (shiftHeld && item.openWin && item.openWin.address) {
                const wid = item.openWin.workspace ? Number(item.openWin.workspace.id) : 0;
                scheduleFocusWindow(item.openWin.address, wid);
                return;
            } else {
                launchApp(item.entry);
            }
            root.close();
            return;
        }
        if (item.kind === "window") {
            scheduleFocusWindow(item.addr, item.wsId || 0);
            return;
        }
        if (item.kind === "clip") {
            clip.copyEntry(item.id);
            root.close();
            return;
        }
        if (item.kind === "theme_action") {
            Quickshell.execDetached(["sh", "-c",
                "python3 \"$HOME/.config/lilzieus/bin/theme.py\" \"$1\"",
                "sh", item.arg
            ]);
            root.close();
            return;
        }
        if (item.kind === "theme_preset") {
            Quickshell.execDetached(["sh", "-c",
                "python3 \"$HOME/.config/lilzieus/bin/theme.py\" preset \"$1\"",
                "sh", item.id
            ]);
            root.close();
            return;
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void    { root.toggleMode("apps"); }
        function open(): void      { root.openMode("apps"); }
        function close(): void     { root.close(); }
        function apps(): void      { root.toggleMode("apps"); }
        function clipboard(): void { root.toggleMode("clipboard"); }
        function theme(): void     { root.toggleMode("theme"); }
    }

    Timer {
        id: unmountTimer
        interval: Theme.animMed + 60
        onTriggered: if (!root.open) root.mounted = false
    }

    Timer {
        id: wipeResetTimer
        interval: 3000
        onTriggered: root.wipeArmed = false
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text);
                    if (Array.isArray(arr)) root.openClients = arr.filter(c => c && c.mapped !== false);
                } catch (e) {}
            }
        }
    }

    Process {
        id: themeListProc
        command: ["sh", "-c", "python3 \"$HOME/.config/lilzieus/bin/theme.py\" list 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const out = [];
                for (const ln of lines) {
                    if (!ln.trim()) continue;
                    const active = ln.charAt(0) === "*";
                    const rest = ln.slice(1).trim();
                    const m = rest.match(/^(\S+)\s*(.*)$/);
                    if (m) out.push({ name: m[1], desc: m[2].trim(), active: active });
                }
                root.themeList = out;
            }
        }
    }

    // Minimal reusable keycap hint badge
    component KeyHint: Row {
        property string keys: ""
        property string label: ""
        spacing: 5
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            height: 19
            width: Math.max(20, khTxt.implicitWidth + 10)
            radius: 5
            color: Theme.alpha(Theme.text, 0.065)
            border.width: 1
            border.color: Theme.alpha(Theme.text, 0.08)
            Text {
                id: khTxt
                anchors.centerIn: parent
                text: keys
                color: Theme.textDim
                font.family: Theme.monoFont
                font.pixelSize: 10
                font.bold: true
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: label
            color: Theme.textFaint
            font.family: Theme.fontFamily
            font.pixelSize: 11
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
            WlrLayershell.namespace: "quickshell"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property var curItem: (root.selectedIdx >= 0 && root.selectedIdx < root.results.length)
                ? root.results[root.selectedIdx] : null
            readonly property bool showClipPreview: root.mode === "clipboard" && curItem && curItem.kind === "clip"

            readonly property string decodedPreviewText: {
                if (!showClipPreview || !curItem || curItem.isImage) return "";
                const dec = clip.fullTextFor(curItem.id);
                if (dec !== "") return dec;
                return (curItem.entry && curItem.entry.fullText) ? curItem.entry.fullText : "";
            }

            readonly property string previewStats: {
                if (!showClipPreview || !curItem) return "";
                if (curItem.isImage) return curItem.entry.meta || curItem.entry.format || "Image";
                const txt = decodedPreviewText;
                const lines = txt === "" ? 0 : txt.split("\n").length;
                return txt.length + " chars" + (lines > 1 ? (" · " + lines + " lines") : "");
            }

            onCurItemChanged: {
                if (curItem && curItem.kind === "clip") {
                    if (curItem.isImage) clip.ensureThumb(curItem.entry);
                    else clip.ensureFullText(curItem.entry);
                }
            }

            // Soft backdrop — click outside dismisses
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.38 : 0.0)
                Behavior on color { ColorAnimation { duration: 150 } }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }
            }

            // Main floating command palette
            Rectangle {
                id: frame
                width: Math.min(win.width - 64, win.showClipPreview ? 920 : 680)
                height: Math.min(win.height - 88, 564)
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.open ? -22 : -8
                radius: root.rShell
                color: Theme.alpha(Theme._bgBase, Math.max(0.94, Theme.bgAlpha))
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.13)
                clip: true
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 0.965

                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                BackgroundImage {
                    anchors.fill: parent
                    radius: parent.radius
                }

                // Subtle top inner light hairline for elevated surface polish
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: root.rShell
                    anchors.rightMargin: root.rShell
                    height: 1
                    color: Theme.alpha(Theme.text, 0.09)
                    z: 2
                }

                // Absorb clicks inside frame
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // ── Integrated Search Header + Segmented Mode Switcher ──
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 14
                            spacing: 12

                            LucidIcon {
                                name: root.mode === "clipboard" ? "content_paste"
                                    : (root.mode === "theme" ? "palette" : "search")
                                size: 20
                                color: Theme.accentSolid
                                Layout.alignment: Qt.AlignVCenter
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                color: Theme.text
                                selectionColor: Theme.alpha(Theme.accentSolid, 0.32)
                                selectedTextColor: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                clip: true
                                focus: true
                                text: root.query

                                onTextEdited: root.handleQueryEdit(text)

                                Component.onCompleted: forceActiveFocus()
                                Connections {
                                    target: root
                                    function onOpenChanged() {
                                        if (root.open) {
                                            searchInput.text = root.query;
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                    function onModeChanged() {
                                        if (searchInput.text !== root.query)
                                            searchInput.text = root.query;
                                        searchInput.forceActiveFocus();
                                    }
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    visible: searchInput.text === ""
                                    text: {
                                        for (const d of root.modeDefs) {
                                            if (d.id === root.mode) return d.hint;
                                        }
                                        return "";
                                    }
                                    color: Theme.textFaint
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    elide: Text.ElideRight
                                }

                                Keys.onPressed: e => {
                                    const ctrl = (e.modifiers & Qt.ControlModifier) !== 0;
                                    const shift = (e.modifiers & Qt.ShiftModifier) !== 0;
                                    const alt = (e.modifiers & Qt.AltModifier) !== 0;

                                    if (e.key === Qt.Key_Escape) {
                                        if (root.wipeArmed) {
                                            root.wipeArmed = false;
                                        } else if (root.query !== "") {
                                            root.query = "";
                                            searchInput.text = "";
                                        } else if (root.mode !== "apps") {
                                            root.switchMode("apps");
                                        } else {
                                            root.close();
                                        }
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Backspace && searchInput.text === "" && root.mode !== "apps") {
                                        root.switchMode("apps");
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Tab) {
                                        root.cycleMode(shift ? -1 : 1);
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Backtab) {
                                        root.cycleMode(-1);
                                        e.accepted = true;
                                        return;
                                    }
                                    if ((ctrl || alt) && e.key >= Qt.Key_1 && e.key <= Qt.Key_3) {
                                        root.switchMode(root.modeDefs[e.key - Qt.Key_1].id);
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Down || (ctrl && e.key === Qt.Key_J) || (ctrl && e.key === Qt.Key_N)) {
                                        if (root.results.length > 0) {
                                            root.selectedIdx = (root.selectedIdx + 1) % root.results.length;
                                            resultList.positionViewAtIndex(root.selectedIdx, ListView.Contain);
                                        }
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Up || (ctrl && e.key === Qt.Key_K) || (ctrl && e.key === Qt.Key_P)) {
                                        if (root.results.length > 0) {
                                            root.selectedIdx = (root.selectedIdx - 1 + root.results.length) % root.results.length;
                                            resultList.positionViewAtIndex(root.selectedIdx, ListView.Contain);
                                        }
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_PageDown) {
                                        if (root.results.length > 0) {
                                            root.selectedIdx = Math.min(root.results.length - 1, root.selectedIdx + 6);
                                            resultList.positionViewAtIndex(root.selectedIdx, ListView.Contain);
                                        }
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_PageUp) {
                                        if (root.results.length > 0) {
                                            root.selectedIdx = Math.max(0, root.selectedIdx - 6);
                                            resultList.positionViewAtIndex(root.selectedIdx, ListView.Contain);
                                        }
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                        if (win.curItem) root.activateItem(win.curItem, shift);
                                        e.accepted = true;
                                        return;
                                    }
                                    if (e.key === Qt.Key_Delete && root.mode === "clipboard") {
                                        if (ctrl && shift) {
                                            if (root.wipeArmed) {
                                                root.wipeArmed = false;
                                                clip.wipeAll();
                                            } else {
                                                root.wipeArmed = true;
                                                wipeResetTimer.restart();
                                            }
                                            e.accepted = true;
                                            return;
                                        }
                                        if (win.curItem && win.curItem.kind === "clip") {
                                            clip.deleteEntry(win.curItem.entry.raw);
                                            e.accepted = true;
                                            return;
                                        }
                                    }
                                }
                            }

                            // Inline clear query icon
                            Rectangle {
                                visible: searchInput.text !== ""
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                radius: 12
                                color: clearMa.containsMouse ? Theme.alpha(Theme.text, 0.1) : "transparent"
                                Behavior on color { ColorAnimation { duration: 100 } }
                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 14
                                    color: clearMa.containsMouse ? Theme.text : Theme.textFaint
                                }
                                MouseArea {
                                    id: clearMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.query = "";
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }

                            // Sleek Segmented Mode Switcher
                            Rectangle {
                                Layout.preferredHeight: 34
                                Layout.preferredWidth: segRow.implicitWidth + 6
                                radius: root.rPill + 2
                                color: Theme.alpha(Theme.text, 0.05)
                                border.width: 1
                                border.color: Theme.alpha(Theme.text, 0.06)

                                Row {
                                    id: segRow
                                    anchors.centerIn: parent
                                    spacing: 2

                                    Repeater {
                                        model: root.modeDefs
                                        delegate: Rectangle {
                                            id: segBtn
                                            required property var modelData
                                            required property int index
                                            readonly property bool active: root.mode === modelData.id

                                            height: 28
                                            width: segInner.implicitWidth + 18
                                            radius: root.rPill
                                            color: active
                                                ? Theme.alpha(Theme.accentSolid, 0.18)
                                                : (segHover.hovered ? Theme.alpha(Theme.text, 0.06) : "transparent")
                                            border.width: active ? 1 : 0
                                            border.color: Theme.alpha(Theme.accentSolid, 0.34)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Row {
                                                id: segInner
                                                anchors.centerIn: parent
                                                spacing: 5

                                                LucidIcon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    name: segBtn.modelData.icon
                                                    fill: segBtn.active ? 1 : 0
                                                    size: 14
                                                    color: segBtn.active ? Theme.accentSolid : Theme.textFaint
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: segBtn.modelData.label
                                                    color: segBtn.active ? Theme.text : Theme.textDim
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 12
                                                    font.bold: segBtn.active
                                                }
                                            }

                                            HoverHandler { id: segHover }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.switchMode(segBtn.modelData.id);
                                                    searchInput.forceActiveFocus();
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Subtle bottom hairline
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Theme.alpha(Theme.text, 0.08)
                        }
                    }

                    // ── Clipboard Filter & Wipe Toolbar (Clips mode only) ──
                    Item {
                        visible: root.mode === "clipboard"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 6

                            Repeater {
                                model: [
                                    { id: "all",   label: "All",    count: root.clipCounts.all },
                                    { id: "text",  label: "Text",   count: root.clipCounts.text },
                                    { id: "image", label: "Images", count: root.clipCounts.image }
                                ]
                                delegate: Rectangle {
                                    id: fChip
                                    required property var modelData
                                    readonly property bool active: root.clipFilter === modelData.id

                                    Layout.preferredHeight: 26
                                    Layout.preferredWidth: fChipRow.implicitWidth + 18
                                    radius: root.rPill
                                    color: active
                                        ? Theme.alpha(Theme.accentSolid, 0.16)
                                        : (fChipMa.containsMouse ? Theme.alpha(Theme.text, 0.06) : "transparent")
                                    border.width: 1
                                    border.color: active ? Theme.alpha(Theme.accentSolid, 0.35) : Theme.alpha(Theme.text, 0.07)
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    Row {
                                        id: fChipRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        Text {
                                            text: fChip.modelData.label
                                            color: fChip.active ? Theme.accentSolid : Theme.textDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            font.bold: fChip.active
                                        }
                                        Text {
                                            text: String(fChip.modelData.count)
                                            color: fChip.active ? Theme.alpha(Theme.accentSolid, 0.8) : Theme.textFaint
                                            font.family: Theme.monoFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    MouseArea {
                                        id: fChipMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.clipFilter = fChip.modelData.id;
                                            root.selectedIdx = 0;
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Inline two-step wipe control (calm, zero giant warning banner)
                            Rectangle {
                                visible: root.clipCounts.all > 0
                                Layout.preferredHeight: 26
                                Layout.preferredWidth: wipeRow.implicitWidth + 16
                                radius: root.rPill
                                color: root.wipeArmed
                                    ? Theme.alpha(Theme.danger, 0.22)
                                    : (wipeMa.containsMouse ? Theme.alpha(Theme.danger, 0.12) : "transparent")
                                border.width: 1
                                border.color: root.wipeArmed
                                    ? Theme.danger
                                    : (wipeMa.containsMouse ? Theme.alpha(Theme.danger, 0.45) : "transparent")
                                Behavior on color { ColorAnimation { duration: 110 } }

                                Row {
                                    id: wipeRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    LucidIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "delete_sweep"
                                        size: 14
                                        color: (root.wipeArmed || wipeMa.containsMouse) ? Theme.danger : Theme.textFaint
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.wipeArmed ? "Click again to clear all" : "Clear all"
                                        color: (root.wipeArmed || wipeMa.containsMouse) ? Theme.danger : Theme.textFaint
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.bold: root.wipeArmed
                                    }
                                }

                                MouseArea {
                                    id: wipeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.wipeArmed) {
                                            root.wipeArmed = false;
                                            wipeResetTimer.stop();
                                            clip.wipeAll();
                                        } else {
                                            root.wipeArmed = true;
                                            wipeResetTimer.restart();
                                        }
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Theme.alpha(Theme.text, 0.06)
                        }
                    }

                    // ── Main Content Stage (Results List + Optional Clipboard Preview) ──
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // Empty State
                        Column {
                            visible: root.results.length === 0
                            anchors.centerIn: parent
                            spacing: 8

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 48; height: 48; radius: 14
                                color: Theme.alpha(Theme.text, 0.05)
                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: root.mode === "clipboard" ? "content_paste" : "search_off"
                                    size: 22
                                    color: Theme.textFaint
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.mode === "clipboard"
                                    ? (root.query !== "" ? "No matching clips" : "Clipboard is empty")
                                    : (root.mode === "theme" ? "No matching themes" : "No matching apps")
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.query !== ""
                                    ? "Try another search term or press Esc to clear"
                                    : (root.mode === "clipboard" ? "Copied text and images will appear here" : "Start typing to filter")
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                        }

                        RowLayout {
                            visible: root.results.length > 0
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 12

                            ListView {
                                id: resultList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 3
                                model: root.results
                                currentIndex: root.selectedIdx
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    implicitWidth: 5
                                    background: Rectangle { color: "transparent" }
                                    contentItem: Rectangle {
                                        implicitWidth: 3
                                        radius: 2
                                        color: Theme.alpha(Theme.text, 0.18)
                                    }
                                }

                                delegate: Rectangle {
                                    id: rowItem
                                    required property var modelData
                                    required property int index

                                    readonly property bool selected: index === root.selectedIdx
                                    readonly property bool isImgClip: modelData.kind === "clip" && modelData.isImage
                                    readonly property bool isColorClip: modelData.kind === "clip" && modelData.contentKind === "color"
                                    readonly property string clipThumb: isImgClip ? clip.thumbFor(modelData.id) : ""
                                    readonly property bool hasOpenWin: modelData.kind === "app" && !!modelData.openWin

                                    width: resultList.width - 4
                                    height: isImgClip ? 60 : 50
                                    radius: root.rRow
                                    color: selected
                                        ? Theme.alpha(Theme.accentSolid, 0.13)
                                        : (rowHover.hovered ? Theme.alpha(Theme.text, 0.05) : "transparent")
                                    Behavior on color { ColorAnimation { duration: 90 } }

                                    // Crisp left active accent pill (minimal, zero full wireframe box)
                                    Rectangle {
                                        visible: rowItem.selected
                                        anchors.left: parent.left
                                        anchors.leftMargin: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3
                                        height: 20
                                        radius: 2
                                        color: Theme.accentSolid
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 13
                                        anchors.rightMargin: 10
                                        spacing: 12

                                        // Leading Visual
                                        Item {
                                            id: leadBox
                                            Layout.preferredWidth: rowItem.isImgClip ? 60 : 34
                                            Layout.preferredHeight: rowItem.isImgClip ? 44 : 34
                                            Layout.alignment: Qt.AlignVCenter

                                            readonly property string tonalSlot: (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window")
                                                ? LucidAppIcons.appSlot(
                                                    rowItem.modelData.id || "",
                                                    rowItem.modelData.appClass || rowItem.modelData.id || "",
                                                    rowItem.modelData.entry ? (rowItem.modelData.entry.icon || "") : "",
                                                    rowItem.modelData.title || "",
                                                    rowItem.modelData.entry ? (rowItem.modelData.entry.categories || []) : []
                                                  )
                                                : ""

                                            // App Tonal Vector Icon
                                            TonalAppIcon {
                                                visible: leadBox.tonalSlot !== "" && valid
                                                anchors.centerIn: parent
                                                slot: leadBox.tonalSlot
                                                size: 32
                                                hovered: rowItem.selected
                                            }

                                            // App System Icon
                                            Image {
                                                visible: leadBox.tonalSlot === "" && (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window") && rowItem.modelData.icon !== ""
                                                anchors.centerIn: parent
                                                width: 30; height: 30
                                                source: leadBox.tonalSlot === "" ? (rowItem.modelData.icon || "") : ""
                                                sourceSize: Qt.size(64, 64)
                                                smooth: true
                                            }

                                            // App Monogram Fallback
                                            Rectangle {
                                                visible: leadBox.tonalSlot === "" && (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window") && !rowItem.modelData.icon
                                                anchors.centerIn: parent
                                                width: 32; height: 32; radius: 9
                                                color: Theme.alpha(Theme.accentSolid, 0.14)
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: (rowItem.modelData.title || "?").charAt(0).toUpperCase()
                                                    color: Theme.accentSolid
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 14
                                                    font.bold: true
                                                }
                                            }

                                            // Image Clipboard Thumbnail
                                            Rectangle {
                                                visible: rowItem.isImgClip
                                                anchors.fill: parent
                                                radius: 7
                                                color: Theme.alpha(Theme.text, 0.06)
                                                border.width: 1
                                                border.color: Theme.alpha(Theme.text, 0.09)
                                                clip: true

                                                Image {
                                                    anchors.fill: parent
                                                    source: rowItem.clipThumb
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    smooth: true
                                                }
                                                LucidIcon {
                                                    visible: rowItem.clipThumb === ""
                                                    anchors.centerIn: parent
                                                    name: "image"
                                                    size: 16
                                                    color: Theme.textFaint
                                                }
                                            }

                                            // Hex Color Clipboard Swatch
                                            Rectangle {
                                                visible: rowItem.isColorClip
                                                anchors.centerIn: parent
                                                width: 30; height: 30; radius: 9
                                                color: rowItem.isColorClip ? rowItem.modelData.title : "transparent"
                                                border.width: 1.5
                                                border.color: Theme.alpha(Theme.text, 0.25)
                                            }

                                            // Text / URL / Code Clip & Theme Icon Tile
                                            Rectangle {
                                                visible: rowItem.modelData.kind === "theme_preset"
                                                    || rowItem.modelData.kind === "theme_action"
                                                    || (rowItem.modelData.kind === "clip" && !rowItem.isImgClip && !rowItem.isColorClip)
                                                anchors.centerIn: parent
                                                width: 32; height: 32; radius: 9
                                                color: rowItem.selected
                                                    ? Theme.alpha(Theme.accentSolid, 0.18)
                                                    : Theme.alpha(Theme.text, 0.055)

                                                LucidIcon {
                                                    anchors.centerIn: parent
                                                    name: rowItem.modelData.kind === "clip"
                                                        ? (rowItem.modelData.contentKind === "url" ? "link"
                                                            : (rowItem.modelData.contentKind === "code" ? "code" : "notes"))
                                                        : (rowItem.modelData.iconName || "palette")
                                                    fill: rowItem.selected ? 1 : 0
                                                    size: 16
                                                    color: rowItem.selected ? Theme.accentSolid : Theme.textDim
                                                }
                                            }
                                        }

                                        // Title + Subtitle
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                text: rowItem.modelData.title || ""
                                                color: rowItem.selected ? Theme.text : Theme.alpha(Theme.text, 0.88)
                                                font.family: (rowItem.isColorClip || (rowItem.modelData.kind === "clip" && rowItem.modelData.contentKind === "code"))
                                                    ? Theme.monoFont : Theme.fontFamily
                                                font.pixelSize: rowItem.isColorClip ? 13 : 14
                                                font.weight: rowItem.selected ? Font.DemiBold : Font.Normal
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                visible: (rowItem.modelData.sub || "") !== ""
                                                text: rowItem.modelData.sub || ""
                                                color: Theme.textFaint
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Running Window Quick-Focus Pill (Apps & Windows)
                                        Rectangle {
                                            visible: (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window")
                                                && (rowItem.modelData.tag || "") !== ""
                                            Layout.preferredHeight: 22
                                            Layout.preferredWidth: wsPillRow.implicitWidth + 14
                                            radius: 11
                                            color: focusPillMa.containsMouse
                                                ? Theme.alpha(Theme.ok, 0.24)
                                                : Theme.alpha(Theme.ok, 0.12)
                                            border.width: 1
                                            border.color: focusPillMa.containsMouse
                                                ? Theme.alpha(Theme.ok, 0.6)
                                                : Theme.alpha(Theme.ok, 0.25)

                                            Row {
                                                id: wsPillRow
                                                anchors.centerIn: parent
                                                spacing: 5
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 5; height: 5; radius: 3
                                                    color: Theme.ok
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: focusPillMa.containsMouse && rowItem.hasOpenWin
                                                        ? "Focus"
                                                        : (rowItem.modelData.tag || "")
                                                    color: Theme.ok
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }

                                            MouseArea {
                                                id: focusPillMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.selectedIdx = rowItem.index;
                                                    root.activateItem(rowItem.modelData, true);
                                                }
                                            }
                                        }

                                        // Active Theme Badge
                                        Row {
                                            visible: rowItem.modelData.kind === "theme_preset" && rowItem.modelData.active === true
                                            spacing: 4
                                            LucidIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                name: "check_circle"
                                                fill: 1
                                                size: 15
                                                color: Theme.accentSolid
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Active"
                                                color: Theme.accentSolid
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.bold: true
                                            }
                                        }

                                        // Subtle type chip for Clips (URL / HEX / PNG)
                                        Rectangle {
                                            visible: rowItem.modelData.kind === "clip" && (rowItem.modelData.tag || "") !== ""
                                            Layout.preferredHeight: 20
                                            Layout.preferredWidth: clipTagTxt.implicitWidth + 10
                                            radius: 6
                                            color: Theme.alpha(Theme.text, 0.06)
                                            Text {
                                                id: clipTagTxt
                                                anchors.centerIn: parent
                                                text: rowItem.modelData.tag || ""
                                                color: Theme.textFaint
                                                font.family: Theme.monoFont
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }

                                        // Quick 1-click delete icon on hovered/selected Clip row
                                        Rectangle {
                                            visible: rowItem.modelData.kind === "clip" && (rowItem.selected || rowHover.hovered)
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26
                                            radius: 7
                                            color: rowDelMa.containsMouse ? Theme.alpha(Theme.danger, 0.2) : "transparent"
                                            Behavior on color { ColorAnimation { duration: 90 } }

                                            LucidIcon {
                                                anchors.centerIn: parent
                                                name: "delete"
                                                size: 15
                                                color: rowDelMa.containsMouse ? Theme.danger : Theme.textFaint
                                            }
                                            MouseArea {
                                                id: rowDelMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: clip.deleteEntry(rowItem.modelData.entry.raw)
                                            }
                                        }

                                        // Subtle Return affordance on selected non-clip row
                                        Rectangle {
                                            visible: rowItem.selected && rowItem.modelData.kind !== "clip"
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 20
                                            radius: 5
                                            color: Theme.alpha(Theme.accentSolid, 0.16)
                                            LucidIcon {
                                                anchors.centerIn: parent
                                                name: "keyboard_return"
                                                size: 13
                                                color: Theme.accentSolid
                                            }
                                        }
                                    }

                                    HoverHandler { id: rowHover }
                                    MouseArea {
                                        anchors.fill: parent
                                        z: -1
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => {
                                            const wasSelected = rowItem.selected;
                                            root.selectedIdx = rowItem.index;
                                            if (rowItem.modelData.kind === "clip") {
                                                // First click selects & previews; second click copies
                                                if (wasSelected)
                                                    root.activateItem(rowItem.modelData, false);
                                            } else {
                                                root.activateItem(rowItem.modelData, (mouse.modifiers & Qt.ShiftModifier) !== 0);
                                            }
                                        }
                                        onDoubleClicked: {
                                            root.selectedIdx = rowItem.index;
                                            root.activateItem(rowItem.modelData, false);
                                        }
                                    }
                                }
                            }

                            // ── Modern Clipboard Preview Card ──
                            Rectangle {
                                visible: win.showClipPreview
                                Layout.preferredWidth: 356
                                Layout.fillHeight: true
                                radius: root.rCard
                                color: Theme.alpha(Theme.bgCard, 0.78)
                                border.width: 1
                                border.color: Theme.alpha(Theme.text, 0.08)
                                clip: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    // Preview Header
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        LucidIcon {
                                            name: win.curItem && win.curItem.isImage ? "image"
                                                : (win.curItem && win.curItem.contentKind === "color" ? "colorize"
                                                : (win.curItem && win.curItem.contentKind === "url" ? "link"
                                                : (win.curItem && win.curItem.contentKind === "code" ? "code" : "notes")))
                                            size: 15
                                            color: Theme.accentSolid
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: win.curItem && win.curItem.isImage ? "Image"
                                                : (win.curItem && win.curItem.contentKind === "color" ? "Color"
                                                : (win.curItem && win.curItem.contentKind === "url" ? "Link"
                                                : (win.curItem && win.curItem.contentKind === "code" ? "Code snippet" : "Text")))
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            Layout.preferredHeight: 20
                                            Layout.preferredWidth: statTxt.implicitWidth + 12
                                            radius: 6
                                            color: Theme.alpha(Theme.text, 0.06)
                                            Text {
                                                id: statTxt
                                                anchors.centerIn: parent
                                                text: win.previewStats
                                                color: Theme.textFaint
                                                font.family: Theme.monoFont
                                                font.pixelSize: 10
                                            }
                                        }
                                    }

                                    // Preview Surface
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 9
                                        color: Theme.alpha(Theme._bgBase, 0.65)
                                        border.width: 1
                                        border.color: Theme.alpha(Theme.text, 0.06)
                                        clip: true

                                        // Image Preview
                                        Image {
                                            visible: !!(win.curItem && win.curItem.isImage)
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            source: (win.curItem && win.curItem.isImage) ? clip.thumbFor(win.curItem.id) : ""
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            asynchronous: true
                                        }

                                        // Hex Color Preview
                                        Column {
                                            visible: !!(win.curItem && win.curItem.contentKind === "color")
                                            anchors.centerIn: parent
                                            spacing: 12
                                            width: parent.width - 32

                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 120; height: 120; radius: 20
                                                color: (win.curItem && win.curItem.contentKind === "color") ? win.curItem.title : "transparent"
                                                border.width: 1
                                                border.color: Theme.alpha(Theme.text, 0.2)
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: (win.curItem && win.curItem.contentKind === "color") ? win.curItem.title.toUpperCase() : ""
                                                color: Theme.text
                                                font.family: Theme.monoFont
                                                font.pixelSize: 16
                                                font.bold: true
                                            }
                                        }

                                        // Full Decoded Text Preview
                                        Flickable {
                                            visible: !!(win.curItem && !win.curItem.isImage && win.curItem.contentKind !== "color")
                                            anchors.fill: parent
                                            anchors.margins: 12
                                            contentWidth: width
                                            contentHeight: clipFullTxt.implicitHeight + 8
                                            boundsBehavior: Flickable.StopAtBounds
                                            clip: true

                                            ScrollBar.vertical: ScrollBar {
                                                policy: ScrollBar.AsNeeded
                                                implicitWidth: 4
                                                background: Rectangle { color: "transparent" }
                                                contentItem: Rectangle {
                                                    implicitWidth: 3
                                                    radius: 2
                                                    color: Theme.alpha(Theme.text, 0.2)
                                                }
                                            }

                                            Text {
                                                id: clipFullTxt
                                                width: parent.width - 4
                                                text: win.decodedPreviewText
                                                color: Theme.textDim
                                                font.family: (win.curItem && (win.curItem.contentKind === "code" || win.curItem.contentKind === "url"))
                                                    ? Theme.monoFont : Theme.fontFamily
                                                font.pixelSize: (win.curItem && win.curItem.contentKind === "code") ? 12 : 13
                                                lineHeight: 1.42
                                                wrapMode: Text.WrapAnywhere
                                            }
                                        }
                                    }

                                    // Preview Actions
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 36
                                            radius: root.rPill
                                            color: copyBtnMa.containsMouse
                                                ? Theme.alpha(Theme.accentSolid, 0.9)
                                                : Theme.accentSolid
                                            Behavior on color { ColorAnimation { duration: 100 } }

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                LucidIcon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    name: "content_copy"
                                                    size: 15
                                                    color: Theme._bgBase
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Copy to clipboard"
                                                    color: Theme._bgBase
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 13
                                                    font.bold: true
                                                }
                                            }
                                            MouseArea {
                                                id: copyBtnMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (win.curItem) root.activateItem(win.curItem, false)
                                            }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 38
                                            height: 36
                                            radius: root.rPill
                                            color: delBtnMa.containsMouse
                                                ? Theme.alpha(Theme.danger, 0.2)
                                                : Theme.alpha(Theme.text, 0.05)
                                            border.width: 1
                                            border.color: delBtnMa.containsMouse
                                                ? Theme.alpha(Theme.danger, 0.55)
                                                : Theme.alpha(Theme.text, 0.08)
                                            Behavior on color { ColorAnimation { duration: 100 } }

                                            LucidIcon {
                                                anchors.centerIn: parent
                                                name: "delete"
                                                size: 16
                                                color: delBtnMa.containsMouse ? Theme.danger : Theme.textDim
                                            }
                                            MouseArea {
                                                id: delBtnMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (win.curItem && win.curItem.kind === "clip")
                                                        clip.deleteEntry(win.curItem.entry.raw);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── Minimal Footer Hints Strip ──
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: Theme.alpha(Theme.text, 0.07)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            spacing: 14

                            KeyHint {
                                keys: "↵"
                                label: root.mode === "clipboard" ? "Copy" : (root.mode === "theme" ? "Apply" : "Open")
                            }
                            KeyHint {
                                visible: root.mode === "apps"
                                keys: "⇧↵"
                                label: "Focus open"
                            }
                            KeyHint {
                                visible: root.mode === "clipboard"
                                keys: "Del"
                                label: "Delete"
                            }
                            KeyHint {
                                keys: "Tab"
                                label: "Switch"
                            }
                            KeyHint {
                                keys: "Esc"
                                label: root.mode === "apps" ? "Close" : "Back"
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.results.length + " "
                                    + (root.mode === "clipboard" ? "clips" : (root.mode === "theme" ? "themes" : "apps"))
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
        }
    }
}
