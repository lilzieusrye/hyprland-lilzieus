pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter ? adapter.enabled : false
    readonly property string stateDir: Quickshell.env("HOME") + "/.config/quickshell/state"
    readonly property string statePath: stateDir + "/bluetooth-state.json"
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool btSink: !!(sink && sink.name && sink.name.indexOf("bluez") >= 0)

    property var removingDevices: ({})
    property int removalHideDurationMs: 10000
    property var rememberedDevices: []
    property var deviceVolumes: ({})
    property var reconnectBackoff: ({})   // address -> { next: ms timestamp, delay: ms, tries: n }
    property var pendingConnect: ({})     // address -> { name, startedAt, phase: "pair"|"connect", connectAt }
    property bool stateLoaded: false
    property bool reconnectPaused: false
    property string trackedSink: ""
    property real settleUntil: 0
    property int settleMs: 6000
    property int reconnectMaxTries: 2

    signal deviceStatusChanged(string address, string kind, string message)

    // ---- persisted power state (single source of truth) -------------------
    property string wantPower: ""         // "on" | "off" | "" (unknown / never set)
    property bool powerRestored: false

    onBtSinkChanged: if (!btSink) trackedSink = ""
    onAdapterChanged: restorePower()

    // Referenced from QuickActions at shell startup so this singleton
    // (and its timers) exist before any settings page is opened.
    function init() {}

    Process {
        command: ["mkdir", "-p", root.stateDir]
        running: true
    }

    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    FileView {
        id: stateFile
        path: root.statePath
        printErrors: false
        onLoaded: root.loadState()
        onLoadFailed: error => {
            root.stateLoaded = true
            root.restorePower()
        }
    }

    function deviceList() {
        if (!root.adapter || !root.adapter.devices)
            return []
        var d = root.adapter.devices
        return d.values !== undefined ? d.values : d
    }

    function loadState() {
        var text = stateFile.text()
        if (text) {
            try {
                var s = JSON.parse(text)
                if (s && typeof s === "object") {
                    if (s.removing && typeof s.removing === "object")
                        root.removingDevices = s.removing
                    if (Array.isArray(s.devices))
                        root.rememberedDevices = s.devices.filter(function (a) { return typeof a === "string" })
                    if (s.volumes && typeof s.volumes === "object")
                        root.deviceVolumes = s.volumes
                    if (s.power === "on" || s.power === "off")
                        root.wantPower = s.power
                }
            } catch (error) {
                console.warn("bluetooth: could not read saved state:", error)
            }
        }
        root.stateLoaded = true
        root.pruneRemovingDevices()
        root.restorePower()
    }

    function saveState() {
        if (!root.stateLoaded)
            return
        saveTimer.restart()
    }

    Timer {
        id: saveTimer
        interval: 400
        onTriggered: stateFile.setText(JSON.stringify({
            removing: root.removingDevices,
            devices: root.rememberedDevices,
            volumes: root.deviceVolumes,
            power: root.wantPower
        }))
    }

    // ---- power: used by BOTH the quick actions menu and the settings page --
    function restorePower() {
        if (root.powerRestored || !root.stateLoaded || !root.adapter)
            return
        root.powerRestored = true

        if (root.wantPower === "off") {
            root.reconnectPaused = true
            root.adapter.enabled = false
        } else if (root.wantPower === "on") {
            root.reconnectPaused = false
            root.adapter.enabled = true
        }
    }

    function setPower(on) {
        root.wantPower = on ? "on" : "off"
        root.reconnectPaused = !on
        root.saveState()

        if (on) {
            powerOffTimer.stop()
            Quickshell.execDetached(["rfkill", "unblock", "bluetooth"])
            if (root.adapter)
                root.adapter.enabled = true
            powerOnRetryTimer.restart()
            return
        }

        if (!root.adapter)
            return

        root.adapter.discovering = false

        // disconnect devices first, then power off
        var devs = root.deviceList()
        for (var i = 0; i < devs.length; i++) {
            var s = devs[i].state
            if (s === BluetoothDeviceState.Connected || s === BluetoothDeviceState.Connecting)
                devs[i].disconnect()
        }
        powerOffTimer.restart()
    }

    function togglePower() {
        if (root.adapter)
            root.setPower(!root.adapter.enabled)
        else
            root.setPower(true)
    }

    Timer {
        id: powerOnRetryTimer
        interval: 450
        onTriggered: {
            if (root.adapter && root.wantPower === "on" && !root.adapter.enabled)
                root.adapter.enabled = true
        }
    }

    function findDevice(address) {
        if (!address) return null
        var devs = root.deviceList()
        for (var i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].address === address) return devs[i]
        }
        return null
    }

    function connectDevice(dev) {
        if (!dev) return "none"
        var addr = dev.address || ""
        var name = dev.name || dev.deviceName || addr || "thiết bị"

        if (dev.state === BluetoothDeviceState.Connected) {
            root.forget(addr)
            if (addr && root.pendingConnect[addr]) {
                var pc0 = Object.assign({}, root.pendingConnect)
                delete pc0[addr]
                root.pendingConnect = pc0
            }
            dev.disconnect()
            root.deviceStatusChanged(addr, "info", "Đang ngắt " + name + "...")
            return "disconnecting"
        }

        if (dev.pairing || dev.state === BluetoothDeviceState.Connecting || dev.state === BluetoothDeviceState.Disconnecting)
            return "busy"

        var wasDiscovering = !!(root.adapter && root.adapter.discovering)
        if (wasDiscovering)
            root.adapter.discovering = false

        if (addr) delete root.reconnectBackoff[addr]
        dev.trusted = true

        var now = Date.now()
        var pc = Object.assign({}, root.pendingConnect)
        if (!dev.paired) {
            pc[addr] = { name: name, startedAt: now, phase: "pair", triggerAt: now + (wasDiscovering ? 200 : 0), triggered: false }
            root.pendingConnect = pc
            root.deviceStatusChanged(addr, "info", "Đang ghép nối " + name + "...")
            if (!wasDiscovering) {
                pc[addr].triggered = true
                dev.pair()
            }
            pendingConnectTimer.restart()
            return "pairing"
        }

        pc[addr] = { name: name, startedAt: now, phase: "connect", triggerAt: now + (wasDiscovering ? 180 : 0), triggered: false }
        root.pendingConnect = pc
        root.deviceStatusChanged(addr, "info", "Đang kết nối " + name + "...")
        if (!wasDiscovering) {
            pc[addr].triggered = true
            dev.connect()
        }
        pendingConnectTimer.restart()
        return "connecting"
    }

    function tickPendingConnect() {
        var keys = Object.keys(root.pendingConnect)
        if (keys.length === 0) return
        var now = Date.now()
        var next = Object.assign({}, root.pendingConnect)
        var changed = false

        for (var i = 0; i < keys.length; i++) {
            var addr = keys[i]
            var entry = next[addr]
            var dev = root.findDevice(addr)
            if (!dev) {
                delete next[addr]
                changed = true
                continue
            }

            if (dev.state === BluetoothDeviceState.Connected) {
                root.remember(addr)
                delete next[addr]
                changed = true
                root.deviceStatusChanged(addr, "ok", "Đã kết nối " + entry.name)
                continue
            }

            // Deferred start after stopping discovery
            if (!entry.triggered && now >= entry.triggerAt) {
                entry.triggered = true
                dev.trusted = true
                if (entry.phase === "pair" && !dev.paired)
                    dev.pair()
                else
                    dev.connect()
                changed = true
                continue
            }

            // Transition from pair -> connect once pairing completes
            if (entry.phase === "pair" && dev.paired && !dev.pairing) {
                entry.phase = "connect"
                entry.triggerAt = now
                entry.triggered = true
                dev.trusted = true
                dev.connect()
                root.deviceStatusChanged(addr, "info", "Đã ghép nối · Đang kết nối " + entry.name + "...")
                changed = true
                continue
            }

            var elapsed = now - entry.startedAt
            var settled = entry.triggered && (now - entry.triggerAt) > 3500
            if (elapsed > 20000 || (settled && !dev.pairing && dev.state === BluetoothDeviceState.Disconnected)) {
                delete next[addr]
                changed = true
                root.deviceStatusChanged(addr, "error", "Không kết nối được " + entry.name)
            }
        }

        if (changed) root.pendingConnect = next
    }

    Timer {
        id: pendingConnectTimer
        interval: 450
        repeat: true
        running: Object.keys(root.pendingConnect).length > 0
        onTriggered: root.tickPendingConnect()
    }

    Timer {
        id: powerOffTimer
        interval: 800
        onTriggered: {
            if (root.adapter && root.wantPower === "off")
                root.adapter.enabled = false
        }
    }

    // ---- remembered devices ------------------------------------------------
    function remember(address) {
        if (!address || root.rememberedDevices.indexOf(address) >= 0)
            return
        var list = root.rememberedDevices.slice()
        list.push(address)
        root.rememberedDevices = list
        root.saveState()
    }

    function forget(address) {
        var i = root.rememberedDevices.indexOf(address)
        if (i < 0)
            return
        var list = root.rememberedDevices.slice()
        list.splice(i, 1)
        root.rememberedDevices = list
        root.saveState()
    }

    function markRemoved(dev) {
        if (!dev)
            return
        var key = dev.address || dev.name || ""
        if (!key)
            return
        var updated = Object.assign({}, root.removingDevices)
        updated[key] = Date.now()
        root.removingDevices = updated
        root.forget(dev.address)
        if (dev.address && root.deviceVolumes[dev.address] !== undefined) {
            var vols = Object.assign({}, root.deviceVolumes)
            delete vols[dev.address]
            root.deviceVolumes = vols
        }
        root.saveState()
    }

    function syncConnected() {
        if (!root.stateLoaded)
            return
        var devs = root.deviceList()
        for (var i = 0; i < devs.length; i++) {
            if (devs[i].state === BluetoothDeviceState.Connected && devs[i].address)
                root.remember(devs[i].address)
        }
    }

    function reconnectRemembered() {
        if (!root.stateLoaded || !root.adapter || !root.powered || root.reconnectPaused)
            return
        if (root.adapter.discovering || Object.keys(root.pendingConnect).length > 0)
            return
        var now = Date.now()
        var devs = root.deviceList()
        for (var j = 0; j < devs.length; j++) {
            if (devs[j] && (devs[j].pairing || devs[j].state === BluetoothDeviceState.Connecting))
                return
        }
        for (var i = 0; i < devs.length; i++) {
            var d = devs[i]
            if (!d.address || root.rememberedDevices.indexOf(d.address) < 0)
                continue
            if (d.state === BluetoothDeviceState.Connected) {
                delete root.reconnectBackoff[d.address]
                continue
            }
            if (root.removingDevices[d.address])
                continue
            if (d.pairing)
                continue
            if (d.state !== BluetoothDeviceState.Disconnected)
                continue
            var b = root.reconnectBackoff[d.address]
            if (b && b.tries >= root.reconnectMaxTries)
                continue                      // gave up; wait for manual connect / adapter toggle
            if (b && now < b.next)
                continue
            var delay = b ? Math.min(b.delay * 2, 60000) : 15000
            root.reconnectBackoff[d.address] = {
                next: now + delay,
                delay: delay,
                tries: (b ? b.tries : 0) + 1
            }
            d.trusted = true
            d.connect()
            return                            // one pending page attempt at a time so HCI isn't congested
        }
    }

    function pruneRemovingDevices() {
        var now = Date.now()
        var present = ({})
        var devs = root.deviceList()

        for (var i = 0; i < devs.length; i++) {
            var key = devs[i].address || devs[i].name || ""
            if (key) present[key] = true
        }

        var updated = {}
        var changed = false

        for (var k in root.removingDevices) {
            var ts = root.removingDevices[k]
            if (present[k] && (now - ts) <= root.removalHideDurationMs)
                updated[k] = ts
            else
                changed = true
        }

        if (changed) {
            root.removingDevices = updated
            root.saveState()
        }
    }

    // ---- per-device volume memory -----------------------------------------
    function sinkAddressFor(node) {
        if (!node || !node.name || node.name.indexOf("bluez") < 0)
            return ""
        var name = node.name.toUpperCase()
        var devs = root.deviceList()
        for (var i = 0; i < devs.length; i++) {
            var a = devs[i].address
            if (a && name.indexOf(a.toUpperCase().replace(/:/g, "_")) >= 0)
                return a
        }
        return ""
    }

    function volumeTick() {
        if (!root.stateLoaded)
            return

        var node = root.sink
        var addr = root.sinkAddressFor(node)

        if (!node || !node.audio || addr === "") {
            root.trackedSink = ""
            return
        }

        if (root.trackedSink !== node.name) {
            root.trackedSink = node.name
            root.settleUntil = Date.now() + root.settleMs
        }

        var saved = root.deviceVolumes[addr]
        var current = node.audio.volume

        if (Date.now() < root.settleUntil) {
            if (typeof saved === "number" && Math.abs(current - saved) > 0.005)
                node.audio.volume = Math.max(0, Math.min(1.0, saved))
            return
        }

        var v = Math.round(current * 100) / 100
        if (saved === v)
            return

        var updated = Object.assign({}, root.deviceVolumes)
        updated[addr] = v
        root.deviceVolumes = updated
        root.saveState()
    }

    Timer {
        interval: 250
        running: root.stateLoaded && root.btSink
        repeat: true
        onTriggered: root.volumeTick()
    }

    Timer {
        interval: 5000
        running: root.stateLoaded && root.powered && !root.reconnectPaused && root.rememberedDevices.length > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root.reconnectRemembered()
    }

    Timer {
        interval: 5000
        running: root.stateLoaded && (root.powered || Object.keys(root.removingDevices).length > 0)
        repeat: true
        onTriggered: {
            if (Object.keys(root.removingDevices).length > 0)
                root.pruneRemovingDevices()
            if (root.powered)
                root.syncConnected()
        }
    }

    Connections {
        target: root.adapter
        function onEnabledChanged() {
            root.reconnectBackoff = ({})
            if (root.adapter && root.adapter.enabled)
                root.reconnectPaused = false
            root.reconnectRemembered()
        }
    }
}