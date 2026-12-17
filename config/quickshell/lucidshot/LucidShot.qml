// ~/.config/quickshell/lucidshot/LucidShot.qml
// Clean LucidShot capture suite: SHOT (Freeze, Region/Window/Screen, Markup, PinBoard) & RECORD (+ GIF export).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../sounds"

Scope {
    id: root

    property bool overlayOpen: false
    property bool freezing: false
    property int freezeSerial: 0
    property string mode: "shot"           // "shot" | "record"
    property string target: "region"       // "region" | "window" | "screen"
    property string curScreen: ""
    property string focusScreen: ""

    property var windowRectsByScreen: ({})
    property var monitorGeomByScreen: ({})

    property bool recording: false
    property bool recordAudio: true
    property int recordElapsed: 0
    property string recordFile: ""
    property string recordScreen: ""

    readonly property string home: Quickshell.env("HOME")

    function focusedMonitorName() {
        const fm = Hyprland.focusedMonitor;
        if (fm && fm.name) return fm.name;
        return Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }

    function begin(wantMode, wantTarget) {
        if (root.freezing || root.overlayOpen) return;
        const m = (wantMode === "record") ? "record" : "shot";
        if (root.recording && m === "record") {
            root.stopRecord();
            return;
        }
        root.mode = m;
        root.target = wantTarget || "region";
        root.focusScreen = root.curScreen = focusedMonitorName();
        root.freezing = true;

        const cmds = [];
        for (let i = 0; i < Quickshell.screens.length; i++) {
            const n = Quickshell.screens[i].name;
            cmds.push("grim -l 0 -o '" + n.replace(/'/g, "'\\''") + "' '/tmp/qs-lucidshot-" + n.replace(/'/g, "'\\''") + ".png'");
        }
        freezeProc.command = ["sh", "-c", cmds.join(" & ") + " & wait"];
        freezeProc.running = true;
        geomProc.running = true;
    }

    function cancelOverlay() {
        root.overlayOpen = false;
        root.freezing = false;
    }

    function toggle(wantMode) {
        if (root.overlayOpen) root.cancelOverlay();
        else root.begin(wantMode || "shot", "region");
    }

    function copyImage(file) {
        Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < \"$1\"", "sh", String(file)]);
    }

    function openPath(file) {
        Quickshell.execDetached(["xdg-open", String(file)]);
    }

    function timestamp() {
        const d = new Date();
        function p(n) { return n < 10 ? "0" + n : String(n); }
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
            + "_" + p(d.getHours()) + "-" + p(d.getMinutes()) + "-" + p(d.getSeconds());
    }

    function finishShot(screenName, physX, physY, physW, physH, logX, logY, logW, logH, annotTmp, andPin) {
        root.overlayOpen = false;
        const src = "/tmp/qs-lucidshot-" + screenName + ".png";
        const dir = root.home + "/Pictures/Screenshots";
        const out = dir + "/shot_" + timestamp() + ".png";

        shotSaveProc._out = out;
        shotSaveProc._screen = screenName;
        shotSaveProc._logX = logX;
        shotSaveProc._logY = logY;
        shotSaveProc._logW = Math.max(40, Math.round(logW));
        shotSaveProc._logH = Math.max(30, Math.round(logH));
        shotSaveProc._physW = physW;
        shotSaveProc._physH = physH;
        shotSaveProc._andPin = !!andPin;

        const cropGeom = physW + "x" + physH + "+" + physX + "+" + physY;
        const script = annotTmp !== ""
            ? "mkdir -p \"$1\" && magick \"$2\" -crop \"$3\" +repage \\( \"$4\" -resize \"$5!\" \\) -composite \"$6\" && wl-copy --type image/png < \"$6\" && echo ok"
            : "mkdir -p \"$1\" && magick \"$2\" -crop \"$3\" +repage \"$6\" && wl-copy --type image/png < \"$6\" && echo ok";

        shotSaveProc.command = [
            "sh", "-c", script, "sh",
            dir, src, cropGeom, annotTmp, (physW + "x" + physH), out
        ];
        shotSaveProc.running = true;
    }

    function startRegionRecord(screenName, geomStr) {
        root.overlayOpen = false;
        _launchRecorder(screenName, geomStr);
    }

    function startMonitorRecord(screenName) {
        root.overlayOpen = false;
        _launchRecorder(screenName, "");
    }

    function _launchRecorder(screenName, geomStr) {
        if (root.recording) return;
        const dir = root.home + "/Videos/Recordings";
        const out = dir + "/rec_" + timestamp() + ".mp4";
        root.recordFile = out;
        root.recordScreen = screenName || focusedMonitorName();
        root.recordElapsed = 0;

        let script = "mkdir -p \"$1\" && ";
        if (root.recordAudio) {
            script += "SINK=$(pactl get-default-sink 2>/dev/null); ";
            script += "if [ -n \"$SINK\" ]; then AUD=\"-a=${SINK}.monitor\"; else AUD=\"-a\"; fi; ";
        } else {
            script += "AUD=''; ";
        }
        script += "exec wf-recorder ";
        if (geomStr !== "") script += "-g \"$2\" ";
        else if (screenName !== "") script += "-o \"$3\" ";
        script += "$AUD -f \"$4\"";

        recProc.command = ["sh", "-c", script, "sh", dir, geomStr, screenName, out];
        root.recording = true;
        recProc.running = true;
    }

    function stopRecord() {
        if (!root.recording) return;
        Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]);
    }

    function makeGif(videoPath) {
        const gifPath = String(videoPath).replace(/\.mp4$/i, ".gif");
        gifProc._gifPath = gifPath;
        gifProc.command = [
            "sh", "-c",
            "ffmpeg -y -i \"$1\" -vf 'fps=15,scale=960:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse' \"$2\" >/dev/null 2>&1 && echo ok",
            "sh", String(videoPath), gifPath
        ];
        gifProc.running = true;
    }

    IpcHandler {
        target: "lucidshot"
        function toggle(): void     { root.toggle("shot"); }
        function open(): void       { root.begin("shot", "region"); }
        function shot(): void       { root.begin("shot", "region"); }
        function window(): void     { root.begin("shot", "window"); }
        function full(): void       { root.begin("shot", "screen"); }
        function record(): void     { root.recording ? root.stopRecord() : root.begin("record", "region"); }
        function stopRecord(): void { root.stopRecord(); }
        function clearPins(): void  { pinBoard.clear(); }
    }

    Process {
        id: freezeProc
        onExited: {
            root.freezing = false;
            root.freezeSerial++;
            root.overlayOpen = true;
        }
    }

    Process {
        id: geomProc
        command: ["sh", "-c", "printf '%s\\n---SPLIT---\\n%s' \"$(hyprctl monitors -j)\" \"$(hyprctl clients -j)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parts = text.split("\n---SPLIT---\n");
                    const mons = JSON.parse(parts[0] || "[]");
                    const cls = JSON.parse(parts[1] || "[]");
                    const monById = ({});
                    const monGeom = ({});
                    const rects = ({});
                    for (const m of mons) {
                        const sc = m.scale || 1;
                        const rot = (m.transform === 1 || m.transform === 3 || m.transform === 5 || m.transform === 7);
                        const info = {
                            id: m.id,
                            name: m.name,
                            x: m.x || 0,
                            y: m.y || 0,
                            w: (rot ? m.height : m.width) / sc,
                            h: (rot ? m.width : m.height) / sc,
                            activeWs: m.activeWorkspace ? m.activeWorkspace.id : -1
                        };
                        monById[m.id] = info;
                        monGeom[m.name] = info;
                        rects[m.name] = [];
                    }
                    cls.sort((a, b) => (a.focusHistoryID ?? 999) - (b.focusHistoryID ?? 999));
                    for (const c of cls) {
                        if (!c || c.mapped === false || c.hidden) continue;
                        const m = monById[c.monitor];
                        if (!m || !c.workspace || c.workspace.id !== m.activeWs) continue;
                        const lx = Math.max(0, (c.at ? c.at[0] : 0) - m.x);
                        const ly = Math.max(0, (c.at ? c.at[1] : 0) - m.y);
                        const lw = Math.min(m.w - lx, c.size ? c.size[0] : 0);
                        const lh = Math.min(m.h - ly, c.size ? c.size[1] : 0);
                        if (lw > 8 && lh > 8) {
                            rects[m.name].push({ x: lx, y: ly, w: lw, h: lh, title: c.title || c["class"] || "" });
                        }
                    }
                    root.monitorGeomByScreen = monGeom;
                    root.windowRectsByScreen = rects;
                } catch (e) {}
            }
        }
    }

    Process {
        id: shotSaveProc
        property string _out: ""
        property string _screen: ""
        property real _logX: 40
        property real _logY: 40
        property int _logW: 320
        property int _logH: 200
        property int _physW: 320
        property int _physH: 200
        property bool _andPin: false

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "ok") return;
                Sounds.event("capture", "capture", false);
                if (shotSaveProc._andPin) {
                    pinBoard.add(shotSaveProc._out, shotSaveProc._screen,
                        shotSaveProc._logX, shotSaveProc._logY,
                        shotSaveProc._logW, shotSaveProc._logH);
                } else {
                    const name = shotSaveProc._out.split("/").pop();
                    cards.pushCard({
                        kind: "shot",
                        title: name,
                        sub: shotSaveProc._physW + "×" + shotSaveProc._physH + "  ·  SAVED & COPIED",
                        file: shotSaveProc._out,
                        imgW: shotSaveProc._logW,
                        imgH: shotSaveProc._logH
                    });
                }
            }
        }
    }

    Process {
        id: recProc
        onExited: {
            const file = root.recordFile;
            const dur = root.recordElapsed;
            root.recording = false;
            root.recordElapsed = 0;
            if (file !== "") {
                const mm = Math.floor(dur / 60);
                const ss = dur % 60;
                const durStr = (mm < 10 ? "0" : "") + mm + ":" + (ss < 10 ? "0" : "") + ss;
                cards.pushCard({
                    kind: "video",
                    title: file.split("/").pop(),
                    sub: "RECORDED " + durStr + "  ·  ~/Videos/Recordings",
                    file: file,
                    ttl: 14
                });
            }
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root.recordElapsed++
    }

    Process {
        id: gifProc
        property string _gifPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "ok") {
                    cards.pushCard({
                        kind: "info",
                        title: "GIF EXPORTED",
                        sub: gifProc._gifPath,
                        file: gifProc._gifPath,
                        ttl: 8
                    });
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens
        ShotOverlay {
            required property var modelData
            screen: modelData
            ctl: root
        }
    }

    // ── Enlarged Floating Recording Indicator Pill ──
    PanelWindow {
        id: recPillWin
        visible: root.recording
        screen: {
            for (const s of Quickshell.screens) {
                if (s.name === root.recordScreen) return s;
            }
            return Quickshell.screens[0];
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "lucidshot-rec"
        anchors { top: true; bottom: true; left: true; right: true }

        Rectangle {
            id: recPill
            anchors.top: parent.top
            anchors.topMargin: 16
            anchors.horizontalCenter: parent.horizontalCenter
            height: 44
            width: recRow.implicitWidth + 28
            radius: Theme.radius
            color: Theme.bg
            border.width: 1.5
            border.color: Theme.danger

            Row {
                id: recRow
                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    width: 10; height: 10; radius: 5
                    color: Theme.danger
                    anchors.verticalCenter: parent.verticalCenter
                    SequentialAnimation on opacity {
                        running: root.recording
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 600 }
                        NumberAnimation { to: 1.0; duration: 600 }
                    }
                }

                Text {
                    readonly property int mm: Math.floor(root.recordElapsed / 60)
                    readonly property int ss: root.recordElapsed % 60
                    text: "REC  " + (mm < 10 ? "0" : "") + mm + ":" + (ss < 10 ? "0" : "") + ss
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    height: 28; width: 60; radius: 5
                    color: stopHov.hovered ? Theme.text : Theme.danger
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent
                        text: "STOP"
                        color: Theme.bgPanel
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
                    }
                    HoverHandler { id: stopHov }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.stopRecord()
                    }
                }
            }
        }

        mask: Region {
            Region { item: recPill }
        }
    }

    ShotCards {
        id: cards
        onPinRequested: (file, w, h) => {
            pinBoard.add(file, root.focusedMonitorName(), 80, 80, w, h);
        }
        onCopyImageRequested: file => root.copyImage(file)
        onOpenPathRequested: file => root.openPath(file)
        onMakeGifRequested: videoPath => root.makeGif(videoPath)
    }

    PinBoard {
        id: pinBoard
        onCopyRequested: file => root.copyImage(file)
    }
}
