// ~/.config/quickshell/sounds/Sounds.qml
// Port of lucid's synthesized sound engine (28 OGA tones) running natively on PipeWire (pw-play).
// Persists all user preferences to ~/.config/quickshell/state/sounds.json.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/sounds/assets"
    readonly property string statePath: Quickshell.env("HOME") + "/.config/quickshell/state/sounds.json"

    // 8 Lucid notification tones
    readonly property var notifSounds: [
        { key: "glint",  label: "Glint" },
        { key: "pulse",  label: "Pulse" },
        { key: "chime",  label: "Chime" },
        { key: "tap",    label: "Tap" },
        { key: "orbit",  label: "Orbit" },
        { key: "halo",   label: "Halo" },
        { key: "beacon", label: "Beacon" },
        { key: "alert",  label: "Alert" }
    ]

    readonly property var systemSounds: [
        "usb-in", "usb-out", "bt-in", "bt-out",
        "power-in", "power-out", "charged", "battery-low", "battery-critical",
        "camera-on", "camera-off", "capture", "alarm", "reminder",
        "volume", "brightness", "caps-on", "caps-off", "mic-on", "mic-off"
    ]

    // ---- Persisted settings ----
    property bool enabled: true
    property real volume: 0.75
    property bool notifEnabled: true
    property string notifSound: "glint"

    property bool usb: true
    property bool bluetooth: true
    property bool charger: true
    property bool battery: true
    property bool camera: true
    property bool capture: true
    property bool volumeTick: true
    property bool brightnessTick: true
    property bool mic: true
    property bool caps: true

    // Live DND flag synced from SidePanel.qml
    property bool dnd: false

    property var lastPlayed: ({})
    property var pending: []
    property real pendingVolume: 0.75

    readonly property var optKeys: [
        "enabled", "volume", "notifEnabled", "notifSound",
        "usb", "bluetooth", "charger", "battery", "camera",
        "capture", "volumeTick", "brightnessTick", "mic", "caps"
    ]

    function validNotifKey(name) {
        for (let i = 0; i < root.notifSounds.length; i++) {
            if (root.notifSounds[i].key === name) return name;
        }
        return "glint";
    }

    function setOpt(key, val) {
        if (root.optKeys.indexOf(key) < 0) return;
        root[key] = val;
        saveTimer.restart();
    }

    function resetAll() {
        root.enabled = true;
        root.volume = 0.75;
        root.notifEnabled = true;
        root.notifSound = "glint";
        root.usb = true;
        root.bluetooth = true;
        root.charger = true;
        root.battery = true;
        root.camera = true;
        root.capture = true;
        root.volumeTick = true;
        root.brightnessTick = true;
        root.mic = true;
        root.caps = true;
        saveTimer.restart();
    }

    function save() {
        const out = {};
        for (let i = 0; i < root.optKeys.length; i++) {
            const k = root.optKeys[i];
            out[k] = root[k];
        }
        stateFile.setText(JSON.stringify(out, null, 2) + "\n");
    }

    function play(key, vol, gap) {
        if (!key || key === "") return;
        const now = Date.now();
        const minGap = gap !== undefined ? gap : 150;
        if (now - (root.lastPlayed[key] || 0) < minGap) return;
        root.lastPlayed[key] = now;

        const v = Math.max(0.05, Math.min(1.0, vol !== undefined ? Number(vol) : root.volume));
        Quickshell.execDetached([
            "pw-play",
            "--media-role=Event",
            "-P", "node.name=quickshell-sound",
            "--volume=" + v.toFixed(2),
            root.dir + "/" + key + ".oga"
        ]);
    }

    // System event sound (respects master switch, category toggle, and DND unless warning=true)
    function event(key, category, warning) {
        if (!root.enabled) return;
        if (category && root[category] === false) return;
        if (root.dnd && warning !== true) return;
        root.play(key, root.volume, 160);
    }

    // Tactile feedback for a key / slider you directly interacted with (plays even in DND)
    function feedback(key, category, gap) {
        if (!root.enabled) return;
        if (category && root[category] === false) return;
        root.play(key, root.volume, gap !== undefined ? gap : 80);
    }

    // Notification / Reminder / Alarm sound
    function playNotif(kind) {
        if (!root.notifEnabled) return;
        if (kind === "alarm") {
            root.play("alarm", root.volume, 500);
        } else if (kind === "reminder") {
            root.play("reminder", root.volume, 500);
        } else if (kind === "critical") {
            root.play("alert", root.volume, 500);
        } else {
            root.play(root.validNotifKey(root.notifSound), root.volume, 600);
        }
    }

    // Preview a pair/sequence (e.g. ["usb-in", "usb-out"]) spaced 780ms apart
    function sequence(keys, vol) {
        if (!keys || keys.length === 0) return;
        const v = vol !== undefined ? vol : root.volume;
        root.pending = keys.slice(1);
        root.pendingVolume = v;
        root.play(keys[0], v, 40);
        if (root.pending.length > 0) sequenceTimer.restart();
        else sequenceTimer.stop();
    }

    Timer {
        id: sequenceTimer
        interval: 780
        onTriggered: {
            if (root.pending.length === 0) return;
            const k = root.pending[0];
            root.pending = root.pending.slice(1);
            root.play(k, root.pendingVolume, 40);
            if (root.pending.length > 0) sequenceTimer.restart();
        }
    }

    Timer {
        id: saveTimer
        interval: 220
        onTriggered: root.save()
    }

    FileView {
        id: stateFile
        path: root.statePath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text());
                if (typeof s.enabled === "boolean") root.enabled = s.enabled;
                if (typeof s.volume === "number") root.volume = Math.max(0.1, Math.min(1.0, s.volume));
                if (typeof s.notifEnabled === "boolean") root.notifEnabled = s.notifEnabled;
                if (typeof s.notifSound === "string") root.notifSound = root.validNotifKey(s.notifSound);
                for (const k of ["usb", "bluetooth", "charger", "battery", "camera", "capture", "volumeTick", "brightnessTick", "mic", "caps"]) {
                    if (typeof s[k] === "boolean") root[k] = s[k];
                }
            } catch (e) {
                console.warn("Sounds.qml: malformed sounds.json:", e);
            }
        }
    }

    IpcHandler {
        target: "sounds"
        function play(key: string): void {
            root.play(key, root.volume, 40);
        }
        function event(key: string, category: string): void {
            root.event(key, category || "", false);
        }
        function feedback(key: string, category: string): void {
            root.feedback(key, category || "", 80);
        }
        function toggle(): void {
            root.setOpt("enabled", !root.enabled);
        }
        function list(): string {
            return root.notifSounds.map(s => s.key).concat(root.systemSounds).join(" ");
        }
    }
}
