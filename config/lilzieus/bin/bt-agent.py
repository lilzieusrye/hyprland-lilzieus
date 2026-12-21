#!/usr/bin/env python3
"""Minimal BlueZ Agent1 daemon for Hyprland/Quickshell.

Registers a default DisplayYesNo agent on org.bluez so pairing & connecting
audio devices, mice, keyboards, and phones from Quickshell succeeds cleanly
(and re-registers automatically if bluetoothd restarts).
"""

import fcntl
import os
import shutil
import subprocess
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

AGENT_INTERFACE = "org.bluez.Agent1"
AGENT_MANAGER_INTERFACE = "org.bluez.AgentManager1"
AGENT_PATH = "/org/lilzieus/bt_agent"
CAPABILITY = "DisplayYesNo"


def notify(title: str, body: str) -> None:
    if not shutil.which("notify-send"):
        return
    try:
        subprocess.Popen(
            ["notify-send", "-a", "Bluetooth", "-i", "bluetooth", title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


def device_name(bus: dbus.SystemBus, device_path: str) -> str:
    try:
        props = dbus.Interface(
            bus.get_object("org.bluez", device_path),
            "org.freedesktop.DBus.Properties",
        )
        return str(props.Get("org.bluez.Device1", "Alias"))
    except Exception:
        return device_path.split("/")[-1]


def trust_device(bus: dbus.SystemBus, device_path: str) -> None:
    try:
        props = dbus.Interface(
            bus.get_object("org.bluez", device_path),
            "org.freedesktop.DBus.Properties",
        )
        props.Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
    except Exception:
        pass


class LilzieusBluetoothAgent(dbus.service.Object):
    def __init__(self, bus: dbus.SystemBus):
        super().__init__(bus, AGENT_PATH)
        self.bus = bus

    @dbus.service.method(AGENT_INTERFACE, in_signature="", out_signature="")
    def Release(self):
        pass

    @dbus.service.method(AGENT_INTERFACE, in_signature="os", out_signature="")
    def AuthorizeService(self, device, uuid):
        trust_device(self.bus, device)

    @dbus.service.method(AGENT_INTERFACE, in_signature="o", out_signature="s")
    def RequestPinCode(self, device):
        trust_device(self.bus, device)
        name = device_name(self.bus, device)
        notify("Bluetooth PIN", f"Auto-entering PIN 0000 for {name}")
        return "0000"

    @dbus.service.method(AGENT_INTERFACE, in_signature="o", out_signature="u")
    def RequestPasskey(self, device):
        trust_device(self.bus, device)
        return dbus.UInt32(0)

    @dbus.service.method(AGENT_INTERFACE, in_signature="ouq", out_signature="")
    def DisplayPasskey(self, device, passkey, entered):
        name = device_name(self.bus, device)
        notify("Bluetooth Passkey", f"Enter {passkey:06d} on {name}")

    @dbus.service.method(AGENT_INTERFACE, in_signature="os", out_signature="")
    def DisplayPinCode(self, device, pincode):
        name = device_name(self.bus, device)
        notify("Bluetooth PIN", f"Enter {pincode} on {name}")

    @dbus.service.method(AGENT_INTERFACE, in_signature="ou", out_signature="")
    def RequestConfirmation(self, device, passkey):
        trust_device(self.bus, device)
        name = device_name(self.bus, device)
        notify("Bluetooth Pairing", f"Paired with {name} (code {passkey:06d})")

    @dbus.service.method(AGENT_INTERFACE, in_signature="o", out_signature="")
    def RequestAuthorization(self, device):
        trust_device(self.bus, device)

    @dbus.service.method(AGENT_INTERFACE, in_signature="", out_signature="")
    def Cancel(self):
        pass


def acquire_singleton_lock():
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    lock_path = os.path.join(runtime_dir, "lilzieus-bt-agent.lock")
    fp = open(lock_path, "w")
    try:
        fcntl.flock(fp.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit(0)
    return fp


def main():
    _lock = acquire_singleton_lock()
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    _agent = LilzieusBluetoothAgent(bus)

    def register_agent():
        try:
            mgr = dbus.Interface(
                bus.get_object("org.bluez", "/org/bluez"),
                AGENT_MANAGER_INTERFACE,
            )
            try:
                mgr.UnregisterAgent(AGENT_PATH)
            except dbus.DBusException:
                pass
            mgr.RegisterAgent(AGENT_PATH, CAPABILITY)
            mgr.RequestDefaultAgent(AGENT_PATH)
        except dbus.DBusException:
            return True  # retry on timer if bluetoothd is still starting
        return False

    def on_name_owner_changed(name, _old_owner, new_owner):
        if name == "org.bluez" and new_owner:
            GLib.timeout_add(500, register_agent)

    bus.add_signal_receiver(
        on_name_owner_changed,
        dbus_interface="org.freedesktop.DBus",
        signal_name="NameOwnerChanged",
        arg0="org.bluez",
    )

    if register_agent():
        GLib.timeout_add_seconds(3, register_agent)

    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
