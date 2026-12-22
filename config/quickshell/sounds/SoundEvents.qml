// ~/.config/quickshell/sounds/SoundEvents.qml
// Event-driven system sound watcher (USB, Bluetooth, Charger, Battery, Camera,
// Volume tick, Microphone mute/unmute, Caps Lock) using Lucid's synthesized tones.
// Waits 3.5s after shell startup before arming so reloads stay completely silent.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

Scope {
    id: root

    property bool armed: false

    // Wait for hardware & PipeWire objects to settle before enabling sounds
    Timer {
        interval: 3500
        running: true
        onTriggered: {
            root.seed();
            root.armed = true;
        }
    }

    function seed() {
        root.chargerState = root.hasBattery ? (UPower.onBattery ? 0 : 1) : -1;
        root.lowWarned = (root.hasBattery && UPower.onBattery) ? root.thresholdFor(root.batteryPct) : 101;
        root.fullAnnounced = root.batteryFull;
        root.btLast = root.liveBtConnected;
        root.lastVolPct = root.liveVolPct;
        root.lastMicMuted = root.liveMicMuted;
    }

    // ───────────────────────── 1. Charger & Battery ─────────────────────────
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: !!root.battery && root.battery.isPresent
    readonly property int batteryPct: root.hasBattery ? Math.round(root.battery.percentage * 100) : -1
    readonly property bool unplugged: UPower.onBattery
    readonly property bool batteryFull: root.hasBattery && root.battery.state === UPowerDeviceState.FullyCharged
    property int chargerState: -1
    property int lowWarned: 101
    property bool fullAnnounced: false

    function thresholdFor(pct) {
        if (pct <= 5) return 5;
        if (pct <= 10) return 10;
        return pct <= 20 ? 20 : 101;
    }

    function checkLow() {
        if (!root.armed || !root.hasBattery || !root.unplugged) return;
        const t = root.thresholdFor(root.batteryPct);
        if (t >= root.lowWarned) return;
        root.lowWarned = t;
        Sounds.event(t === 5 ? "battery-critical" : "battery-low", "battery", true);
    }

    onBatteryPctChanged: root.checkLow()
    onUnpluggedChanged: chargerSettle.restart()
    onBatteryFullChanged: {
        if (!root.armed || !root.batteryFull || root.fullAnnounced || root.unplugged) return;
        root.fullAnnounced = true;
        Sounds.event("charged", "charger", false);
    }

    Timer {
        id: chargerSettle
        interval: 700
        onTriggered: {
            if (!root.armed || !root.hasBattery) return;
            const s = root.unplugged ? 0 : 1;
            if (s === root.chargerState) return;
            root.chargerState = s;
            const full = s === 1 && (root.batteryFull || root.batteryPct >= 100);
            if (s === 1) root.lowWarned = 101;
            else root.fullAnnounced = false;
            if (full) root.fullAnnounced = true;
            Sounds.event(s === 1 ? "power-in" : "power-out", "charger", false);
            root.checkLow();
        }
    }

    // ───────────────────────── 2. Bluetooth Connect/Disconnect ──────────────
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btPowered: !!root.btAdapter && root.btAdapter.enabled
    readonly property var liveBtConnected: {
        const a = root.btAdapter;
        if (!a || !a.devices) return [];
        const devs = a.devices.values !== undefined ? a.devices.values : a.devices;
        const out = [];
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].state === BluetoothDeviceState.Connected)
                out.push(devs[i].address);
        }
        return out;
    }
    property var btLast: []

    onLiveBtConnectedChanged: btSettle.restart()

    Timer {
        id: btSettle
        interval: 1200
        onTriggered: {
            const now = root.liveBtConnected;
            const before = root.btLast;
            root.btLast = now;
            if (!root.armed) return;
            const joined = now.filter(a => before.indexOf(a) < 0);
            const left = root.btPowered ? before.filter(a => now.indexOf(a) < 0) : [];
            if (joined.length > 0) Sounds.event("bt-in", "bluetooth", false);
            else if (left.length > 0) Sounds.event("bt-out", "bluetooth", false);
        }
    }

    // ───────────────────────── 3. USB Hotplug (udevadm, 0% idle CPU) ────────
    property var usbKnown: ({})
    property var usbBatch: []
    property bool usbFlushPending: false

    function usbScanned(text) {
        const found = {};
        for (const line of text.split("\n")) {
            const m = line.match(/^([^/]+)\/(\w+):(.*)$/);
            if (!m) continue;
            const sys = m[1].split(":")[0];
            if (sys.indexOf("-") < 0) continue;
            if (!found[sys]) found[sys] = { fixed: false, device: false };
            if (m[2] === "removable") {
                found[sys].device = true;
                found[sys].fixed = m[3].trim() === "fixed";
            }
        }
        for (const sys in found) {
            if (found[sys].device) root.usbKnown[sys] = { fixed: found[sys].fixed };
        }
        if (root.usbFlushPending) {
            root.usbFlushPending = false;
            root.usbFlush();
        }
    }

    function usbEventIn(action, sys) {
        if (sys.indexOf("-") < 0 || (action !== "add" && action !== "remove")) return;
        root.usbBatch = root.usbBatch.concat([{
            sys: sys,
            added: action === "add",
            info: root.usbKnown[sys] || null
        }]);
        usbSettle.restart();
    }

    function usbFlush() {
        if (root.usbBatch.length > 0) {
            if (Sounds.enabled && Sounds.camera) camRewatch();
            if (Sounds.enabled && Sounds.caps) capsDiscover.running = true;
        }
        const net = {};
        for (const e of root.usbBatch) {
            if (net[e.sys] && net[e.sys].added !== e.added) delete net[e.sys];
            else net[e.sys] = e;
        }
        root.usbBatch = [];
        let added = 0, removed = 0;
        for (const sys in net) {
            const e = net[sys];
            const info = e.added ? root.usbKnown[sys] : (e.info || { fixed: false });
            if (!info || info.fixed) continue;
            if (e.added) added++;
            else removed++;
        }
        if (!root.armed) return;
        if (added > 0) Sounds.event("usb-in", "usb", false);
        else if (removed > 0) Sounds.event("usb-out", "usb", false);
    }

    Timer {
        id: usbSettle
        interval: 850
        onTriggered: {
            if (!root.usbBatch.some(e => e.added)) {
                root.usbFlush();
                return;
            }
            root.usbFlushPending = true;
            if (!usbScan.running) usbScan.running = true;
        }
    }

    Process {
        id: usbScan
        command: ["sh", "-c", "cd /sys/bus/usb/devices && grep -H . */removable 2>/dev/null"]
        running: Sounds.enabled && Sounds.usb
        stdout: StdioCollector {
            onStreamFinished: root.usbScanned(text)
        }
    }

    Process {
        id: usbMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--subsystem-match=usb/usb_device"]
        running: Sounds.enabled && Sounds.usb
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/UDEV\s+\[[\d.]+\]\s+(\w+)\s+(\S+)/);
                if (m) root.usbEventIn(m[1], m[2].split("/").pop());
            }
        }
    }

    // ───────────────────────── 4. Camera On/Off (kernel inotify via Python) ─
    property int camState: -1
    property int camPending: -1

    function camRewatch() {
        if (!Sounds.enabled || !Sounds.camera) return;
        camWatch.running = false;
        camWatch.running = true;
        camSettle.restart();
    }

    function camScanned(text) {
        const comms = text.split("\n").map(c => c.trim()).filter(c => c !== "");
        const on = comms.length > 0 ? 1 : 0;
        if (on === root.camState) {
            root.camPending = -1;
            camConfirm.stop();
            return;
        }
        if (on === root.camPending) return;
        root.camPending = on;
        camConfirm.restart();
    }

    Timer {
        id: camConfirm
        interval: 1400
        onTriggered: {
            const on = root.camPending;
            if (on === -1) return;
            const known = root.camState !== -1;
            root.camState = on;
            root.camPending = -1;
            if (!known || !root.armed) return;
            Sounds.event(on ? "camera-on" : "camera-off", "camera", false);
        }
    }

    Timer {
        id: camSettle
        interval: 400
        onTriggered: {
            if (camScan.running) camSettle.restart();
            else camScan.running = true;
        }
    }

    Process {
        id: camScan
        command: ["sh", "-c", "for d in $(find /proc/[0-9]*/fd -maxdepth 1 -lname '/dev/video*' -printf '%h\\n' 2>/dev/null | sort -u); do cat \"${d%/fd}/comm\" 2>/dev/null; done"]
        running: Sounds.enabled && Sounds.camera
        stdout: StdioCollector {
            onStreamFinished: root.camScanned(text)
        }
    }

    // Zero-polling Linux kernel inotify watcher on /dev/video* (IN_OPEN | IN_CLOSE)
    Process {
        id: camWatch
        command: [
            "python3", "-u", "-c",
            "import ctypes, glob, os, sys\n"
            + "devs = sorted(glob.glob('/dev/video*'))\n"
            + "if not devs: sys.exit(0)\n"
            + "libc = ctypes.CDLL('libc.so.6')\n"
            + "fd = libc.inotify_init1(0x80000)\n"
            + "if fd < 0: sys.exit(1)\n"
            + "for d in devs: libc.inotify_add_watch(fd, d.encode(), 0x38)\n"
            + "while True:\n"
            + "    if not os.read(fd, 4096): break\n"
            + "    print('ev', flush=True)\n"
        ]
        running: Sounds.enabled && Sounds.camera
        stdout: SplitParser {
            onRead: camSettle.restart()
        }
    }

    // ───────────────────────── 5. Volume Tick & Mic Mute/Unmute ─────────────
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: [root.sink, root.source].filter(Boolean)
    }

    readonly property int liveVolPct: (root.sink && root.sink.audio)
        ? Math.round(root.sink.audio.volume * 100) : -1
    readonly property bool liveSinkMuted: (root.sink && root.sink.audio)
        ? !!root.sink.audio.muted : false
    readonly property bool liveMicMuted: (root.source && root.source.audio)
        ? !!root.source.audio.muted : false

    property int lastVolPct: -1
    property bool lastMicMuted: false

    onLiveVolPctChanged: {
        const cur = root.liveVolPct;
        if (cur < 0) return;
        const prev = root.lastVolPct;
        root.lastVolPct = cur;
        if (!root.armed || prev < 0 || cur === prev || root.liveSinkMuted) return;
        Sounds.feedback("volume", "volumeTick", 160);
    }

    onLiveMicMutedChanged: {
        const cur = root.liveMicMuted;
        const prev = root.lastMicMuted;
        root.lastMicMuted = cur;
        if (!root.armed || cur === prev) return;
        Sounds.feedback(cur ? "mic-off" : "mic-on", "mic", 120);
    }

    // ───────────────────────── 6. Caps Lock Feedback ────────────────────────
    property var capsPaths: []
    property bool capsInitialized: false
    property bool capsOn: false

    Process {
        id: capsDiscover
        command: ["sh", "-c", "ls /sys/class/leds/*::capslock/brightness 2>/dev/null || true"]
        running: Sounds.enabled && Sounds.caps
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.trim().split("\n").map(s => s.trim()).filter(s => s !== "");
                root.capsPaths = list;
            }
        }
    }

    Instantiator {
        id: capsFiles
        model: root.capsPaths
        delegate: FileView {
            required property string modelData
            path: modelData
            blockLoading: true
            printErrors: false
        }
    }

    Timer {
        interval: 260
        repeat: true
        running: Sounds.enabled && Sounds.caps && root.capsPaths.length > 0
        onTriggered: {
            let on = false;
            const n = capsFiles.count;
            for (let i = 0; i < n; i++) {
                const fv = capsFiles.objectAt(i);
                if (!fv) continue;
                fv.reload();
                if (parseInt(fv.text()) > 0) on = true;
            }
            if (root.capsInitialized && root.armed && on !== root.capsOn) {
                root.capsOn = on;
                Sounds.feedback(on ? "caps-on" : "caps-off", "caps", 120);
            } else {
                root.capsOn = on;
            }
            root.capsInitialized = true;
        }
    }
}
