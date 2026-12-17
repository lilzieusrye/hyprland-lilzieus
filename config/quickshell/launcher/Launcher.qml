// ~/.config/quickshell/launcher/Launcher.qml
// Clean, large cyber-minimal Quickshell Launcher (no tilt):
// APPS (fuzzy + MRU + open windows) | CLIP (cliphist + image thumbs & preview) | THEME (presets + dark/light + matugen)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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
    property string query: ""
    property int selectedIdx: 0
    property bool wipeArmed: false

    property var usageMap: ({})
    property var openClients: []
    property var themeList: []

    readonly property string home: Quickshell.env("HOME")
    readonly property string usagePath: home + "/.config/quickshell/state/launcher-usage.json"

    readonly property var modeDefs: [
        { id: "apps",      label: "APPS",  hint: "Search apps or open windows..." },
        { id: "clipboard", label: "CLIP",  hint: "Search clipboard history (Del removes, Ctrl+Shift+Del wipes)..." },
        { id: "theme",     label: "THEME", hint: "Switch preset theme, dark/light, or Matugen..." }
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
        if (m === "clipboard") clip.refresh();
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
                            : "SCRATCH")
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
                            id: "win:" + c.address,
                            title: wt || wc,
                            sub: "FOCUS OPEN WINDOW  ·  " + wc,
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
                if (ql !== "" && c.text.toLowerCase().indexOf(ql) < 0 && (!c.isImage || "image".indexOf(ql) < 0))
                    continue;
                out.push({
                    kind: "clip",
                    id: c.id,
                    title: c.text,
                    sub: c.isImage ? "IMAGE CLIPBOARD ENTRY" : ("ID #" + c.id),
                    tag: c.isImage ? "IMG" : "TXT",
                    isImage: c.isImage,
                    entry: c
                });
                if (out.length >= 80) break;
            }
            return out;
        }

        if (root.mode === "theme") {
            const specials = [
                { kind: "theme_action", id: "__toggle__", title: "Toggle Dark / Light Mode", sub: "Flip current appearance between dark and light", tag: "MODE", arg: "toggle" },
                { kind: "theme_action", id: "__auto__",   title: "Auto — Matugen From Wallpaper", sub: "Generate palette from current wallpaper", tag: "AUTO", arg: "auto" }
            ];
            const all = specials.concat(root.themeList.map(t => ({
                kind: "theme_preset",
                id: t.name,
                title: t.name,
                sub: t.desc || "Preset theme",
                tag: t.active ? "ACTIVE" : "PRESET",
                active: t.active
            })));
            if (q === "") return all;
            return all.filter(it => fuzzyScore(it.title + " " + it.sub, q) > 0);
        }

        return out;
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
                "T=\"$HOME/.config/lilzieus/bin/theme.py\"; [ -f \"$T\" ] || T=\"$HOME/.config/43pr/bin/theme.py\"; python3 \"$T\" \"$1\"",
                "sh", item.arg
            ]);
            root.close();
            return;
        }
        if (item.kind === "theme_preset") {
            Quickshell.execDetached(["sh", "-c",
                "T=\"$HOME/.config/lilzieus/bin/theme.py\"; [ -f \"$T\" ] || T=\"$HOME/.config/43pr/bin/theme.py\"; python3 \"$T\" preset \"$1\"",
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
        command: ["sh", "-c", "T=\"$HOME/.config/lilzieus/bin/theme.py\"; [ -f \"$T\" ] || T=\"$HOME/.config/43pr/bin/theme.py\"; python3 \"$T\" list 2>/dev/null || true"]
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

            onCurItemChanged: {
                if (curItem && curItem.kind === "clip" && curItem.isImage)
                    clip.ensureThumb(curItem.entry);
            }

            // Backdrop click dismisses
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.42 : 0.0)
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }
            }

            // Flat, rock-steady enlarged panel (no 3D hover tilt)
            Rectangle {
                id: frame
                width: Math.min(win.width - 96, win.showClipPreview ? 1180 : 1040)
                height: Math.min(win.height - 96, 760)
                anchors.centerIn: parent
                radius: Theme.radius + 2
                color: Theme.bg
                border.width: 1
                border.color: Theme.accent
                clip: true
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 0.96

                Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                BackgroundImage {
                    anchors.fill: parent
                    radius: parent.radius
                }

                // Absorb clicks inside frame
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 22
                    spacing: 14

                    // ── Mode Tabs Row (APPS / CLIP / THEME) ──
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: root.modeDefs
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool active: root.mode === modelData.id

                                height: 34
                                Layout.preferredWidth: tabRow.implicitWidth + 24
                                radius: 6
                                color: active
                                    ? Theme.accentSolid
                                    : (tabHover.hovered ? Theme.bgCard : Theme.alpha(Theme.bgPanel, 0.78))
                                border.width: 1
                                border.color: active ? Theme.accentSolid : (tabHover.hovered ? Theme.borderAccent : Theme.border)

                                Row {
                                    id: tabRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: String(index + 1)
                                        color: active ? Theme.alpha(Theme.bgPanel, 0.65) : Theme.textFaint
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                    }
                                    Text {
                                        text: modelData.label
                                        color: active ? Theme.bgPanel : Theme.textDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.bold: active
                                    }
                                }

                                HoverHandler { id: tabHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.switchMode(modelData.id);
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.results.length + " ITEMS"
                            color: Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    // ── Search Input Box ──
                    Rectangle {
                        Layout.fillWidth: true
                        height: 52
                        radius: Math.max(6, Theme.radius - 2)
                        color: Theme.bgCard
                        border.width: 1.5
                        border.color: searchInput.activeFocus ? Theme.accentSolid : Theme.borderAccent

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 12

                            Text {
                                text: root.mode === "clipboard" ? "CLIP" : (root.mode === "theme" ? "THEME" : "/")
                                color: Theme.accentSolid
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                font.bold: true
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                color: Theme.text
                                selectionColor: Theme.alpha(Theme.accentSolid, 0.35)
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
                                    font.pixelSize: 14
                                    elide: Text.ElideRight
                                }

                                Keys.onPressed: e => {
                                    const ctrl = (e.modifiers & Qt.ControlModifier) !== 0;
                                    const shift = (e.modifiers & Qt.ShiftModifier) !== 0;

                                    if (e.key === Qt.Key_Escape) {
                                        if (root.query !== "") {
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
                                    if (ctrl && e.key >= Qt.Key_1 && e.key <= Qt.Key_3) {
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

                            Text {
                                visible: searchInput.text !== ""
                                text: "×"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 20
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.query = "";
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // ── Wipe Confirmation Warning (Clipboard) ──
                    Rectangle {
                        visible: root.wipeArmed && root.mode === "clipboard"
                        Layout.fillWidth: true
                        height: 34
                        radius: 6
                        color: Theme.alpha(Theme.danger, 0.16)
                        border.width: 1
                        border.color: Theme.danger

                        Text {
                            anchors.centerIn: parent
                            text: "PRESS CTRL+SHIFT+DEL AGAIN WITHIN 3s TO WIPE ALL CLIPBOARD HISTORY"
                            color: Theme.danger
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }

                    // ── Results List + Clipboard Preview Pane ──
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 16

                        ListView {
                            id: resultList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 5
                            model: root.results
                            currentIndex: root.selectedIdx
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: rowItem
                                required property var modelData
                                required property int index

                                readonly property bool selected: index === root.selectedIdx
                                readonly property string clipThumb: (modelData.kind === "clip" && modelData.isImage)
                                    ? clip.thumbFor(modelData.id) : ""

                                width: resultList.width
                                height: (modelData.kind === "clip" && modelData.isImage) ? 74 : 58
                                radius: 7
                                color: selected
                                    ? Theme.alpha(Theme.accentSolid, 0.16)
                                    : (rowHover.hovered ? Theme.bgCard : "transparent")
                                border.width: 1
                                border.color: selected ? Theme.accentSolid : (rowHover.hovered ? Theme.borderAccent : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 14

                                    // Leading visual
                                    Item {
                                        id: leadBox
                                        Layout.preferredWidth: (rowItem.modelData.kind === "clip" && rowItem.modelData.isImage) ? 84 : 38
                                        Layout.preferredHeight: (rowItem.modelData.kind === "clip" && rowItem.modelData.isImage) ? 56 : 38
                                        readonly property string tonalSlot: (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window")
                                            ? LucidAppIcons.appSlot(
                                                rowItem.modelData.id || "",
                                                rowItem.modelData.appClass || rowItem.modelData.id || "",
                                                rowItem.modelData.entry ? (rowItem.modelData.entry.icon || "") : "",
                                                rowItem.modelData.title || "",
                                                rowItem.modelData.entry ? (rowItem.modelData.entry.categories || []) : []
                                              )
                                            : ""

                                        TonalAppIcon {
                                            visible: leadBox.tonalSlot !== "" && valid
                                            anchors.centerIn: parent
                                            slot: leadBox.tonalSlot
                                            size: 36
                                            hovered: rowItem.isSelected
                                        }

                                        Image {
                                            visible: leadBox.tonalSlot === "" && (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window") && rowItem.modelData.icon !== ""
                                            anchors.centerIn: parent
                                            width: 36; height: 36
                                            source: leadBox.tonalSlot === "" ? (rowItem.modelData.icon || "") : ""
                                            sourceSize: Qt.size(72, 72)
                                            smooth: true
                                        }

                                        Rectangle {
                                            visible: leadBox.tonalSlot === "" && (rowItem.modelData.kind === "app" || rowItem.modelData.kind === "window") && !rowItem.modelData.icon
                                            anchors.centerIn: parent
                                            width: 36; height: 36; radius: 6
                                            color: Theme.bgCard
                                            border.width: 1; border.color: Theme.borderAccent
                                            Text {
                                                anchors.centerIn: parent
                                                text: (rowItem.modelData.title || "?").charAt(0).toUpperCase()
                                                color: Theme.accentSolid
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 16
                                                font.bold: true
                                            }
                                        }

                                        Rectangle {
                                            visible: rowItem.modelData.kind === "clip" && rowItem.modelData.isImage
                                            anchors.fill: parent
                                            radius: 5
                                            color: Theme.bgPanel
                                            border.width: 1
                                            border.color: Theme.borderAccent
                                            clip: true

                                            Image {
                                                anchors.fill: parent
                                                source: rowItem.clipThumb
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                smooth: true
                                            }
                                            Text {
                                                visible: rowItem.clipThumb === ""
                                                anchors.centerIn: parent
                                                text: "IMG"
                                                color: Theme.textFaint
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                            }
                                        }

                                        Rectangle {
                                            visible: rowItem.modelData.kind === "theme_preset"
                                                || rowItem.modelData.kind === "theme_action"
                                                || (rowItem.modelData.kind === "clip" && !rowItem.modelData.isImage)
                                            anchors.centerIn: parent
                                            width: 36; height: 36; radius: 6
                                            color: Theme.bgPanel
                                            border.width: 1
                                            border.color: rowItem.selected ? Theme.accentSolid : Theme.borderAccent
                                            Text {
                                                anchors.centerIn: parent
                                                text: (rowItem.modelData.kind === "clip") ? "≡" : "◆"
                                                color: rowItem.selected ? Theme.accentSolid : Theme.textDim
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 16
                                                font.bold: true
                                            }
                                        }
                                    }

                                    // Title + subtitle
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: rowItem.modelData.title || ""
                                            color: rowItem.selected ? Theme.text : Theme.textDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                            font.bold: rowItem.selected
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

                                    // Right badge
                                    Rectangle {
                                        visible: (rowItem.modelData.tag || "") !== ""
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: tagTxt.implicitWidth + 14
                                        radius: 4
                                        color: (rowItem.modelData.tag === "ACTIVE" || (rowItem.modelData.tag && rowItem.modelData.tag.indexOf("WS ") === 0))
                                            ? Theme.alpha(Theme.ok, 0.16)
                                            : Theme.bgPanel
                                        border.width: 1
                                        border.color: (rowItem.modelData.tag === "ACTIVE" || (rowItem.modelData.tag && rowItem.modelData.tag.indexOf("WS ") === 0))
                                            ? Theme.ok
                                            : Theme.borderAccent

                                        Text {
                                            id: tagTxt
                                            anchors.centerIn: parent
                                            text: rowItem.modelData.tag || ""
                                            color: (rowItem.modelData.tag === "ACTIVE" || (rowItem.modelData.tag && rowItem.modelData.tag.indexOf("WS ") === 0))
                                                ? Theme.ok
                                                : Theme.textDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                        }
                                    }
                                }

                                HoverHandler { id: rowHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        root.selectedIdx = rowItem.index;
                                        root.activateItem(rowItem.modelData, (mouse.modifiers & Qt.ShiftModifier) !== 0);
                                    }
                                }
                            }
                        }

                        // ── Large Clipboard Preview Pane ──
                        Rectangle {
                            visible: win.showClipPreview
                            Layout.preferredWidth: 380
                            Layout.fillHeight: true
                            radius: 7
                            color: Theme.bgPanel
                            border.width: 1
                            border.color: Theme.borderAccent
                            clip: true

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 10

                                Text {
                                    text: win.curItem && win.curItem.isImage ? "IMAGE PREVIEW" : "CLIPBOARD PREVIEW"
                                    color: Theme.accentSolid
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Image {
                                        visible: !!(win.curItem && win.curItem.isImage)
                                        anchors.fill: parent
                                        source: (win.curItem && win.curItem.isImage) ? clip.thumbFor(win.curItem.id) : ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        asynchronous: true
                                    }

                                    Flickable {
                                        visible: !!(win.curItem && !win.curItem.isImage)
                                        anchors.fill: parent
                                        contentHeight: clipFullTxt.implicitHeight
                                        clip: true
                                        Text {
                                            id: clipFullTxt
                                            width: parent.width
                                            text: (win.curItem && win.curItem.kind === "clip" && win.curItem.entry) ? (win.curItem.entry.fullText || "") : ""
                                            color: Theme.textDim
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            wrapMode: Text.WrapAnywhere
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 34
                                        radius: 5
                                        color: Theme.accentSolid
                                        Text {
                                            anchors.centerIn: parent
                                            text: "COPY"
                                            color: Theme.bgPanel
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (win.curItem) root.activateItem(win.curItem, false)
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 78
                                        height: 34
                                        radius: 5
                                        color: Theme.bgCard
                                        border.width: 1
                                        border.color: Theme.danger
                                        Text {
                                            anchors.centerIn: parent
                                            text: "DEL"
                                            color: Theme.danger
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                        }
                                        MouseArea {
                                            anchors.fill: parent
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

                    // ── Footer Hints Bar ──
                    Text {
                        Layout.fillWidth: true
                        text: root.mode === "clipboard"
                            ? "[ENTER] COPY   [DEL] REMOVE   [CTRL+SHIFT+DEL] WIPE ALL   [TAB / CTRL+1-3] MODE   [ESC] BACK"
                            : "[ENTER] SELECT   [SHIFT+ENTER] FOCUS OPEN   [TAB / CTRL+1-3] APPS · CLIP · THEME   [ESC] CLOSE"
                        color: Theme.textFaint
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
