#!/usr/bin/env python3
"""Interactive BlueZ Agent1 daemon for Hyprland/Quickshell.

Registers a default DisplayYesNo agent on org.bluez and prompts the user via
Quickshell's org.freedesktop.Notifications action buttons (with zenity fallback)
before approving pairing, passkey confirmation, or service authorization.

Security properties:
- Never auto-approves RequestConfirmation, RequestAuthorization, or AuthorizeService.
- Never sets Trusted=True automatically; devices are only trusted when the user
  explicitly initiates pairing/connect from Bluetooth Settings or bluetoothctl.
- Rejects cleanly on user denial, toast dismissal, timeout (30s), or BlueZ Cancel().
"""

import fcntl
import os
import shutil
import subprocess
import sys
import threading

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

AGENT_INTERFACE = "org.bluez.Agent1"
AGENT_MANAGER_INTERFACE = "org.bluez.AgentManager1"
AGENT_PATH = "/org/lilzieus/bt_agent"
CAPABILITY = "DisplayYesNo"

NOTIF_BUS_NAME = "org.freedesktop.Notifications"
NOTIF_OBJ_PATH = "/org/freedesktop/Notifications"
NOTIF_IFACE = "org.freedesktop.Notifications"

PROMPT_TIMEOUT_SEC = 30

SERVICE_NAMES = {
    "0000110b": "Audio Sink (A2DP)",
    "0000110a": "Audio Source (A2DP)",
    "0000110c": "A/V Remote Control",
    "0000110e": "A/V Remote Control",
    "0000111e": "Handsfree (HFP)",
    "0000111f": "Handsfree Audio Gateway",
    "00001108": "Headset (HSP)",
    "00001124": "HID Input (Mouse/Keyboard)",
    "00001812": "BLE HID Input",
    "00001105": "OBEX Object Push (File Transfer)",
    "00001106": "OBEX File Transfer",
    "00001115": "PAN Network",
    "00001116": "PAN Network Access",
    "00001101": "Serial Port (SPP)",
}


class RejectedError(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Rejected"


class CanceledError(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Canceled"


def notify_info(title: str, body: str) -> None:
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


def device_label(sys_bus: dbus.SystemBus, device_path: str) -> str:
    try:
        props = dbus.Interface(
            sys_bus.get_object("org.bluez", device_path),
            "org.freedesktop.DBus.Properties",
        )
        alias = str(props.Get("org.bluez.Device1", "Alias"))
        addr = str(props.Get("org.bluez.Device1", "Address"))
        if alias and addr and alias.upper() != addr.upper():
            return f"{alias} ({addr})"
        return alias or addr or device_path.split("/")[-1]
    except Exception:
        return device_path.split("/")[-1]


def friendly_uuid(uuid: str) -> str:
    prefix = (uuid or "").lower().split("-")[0]
    return SERVICE_NAMES.get(prefix, uuid or "unknown service")


class LilzieusBluetoothAgent(dbus.service.Object):
    def __init__(self, sys_bus: dbus.SystemBus, session_bus: dbus.SessionBus | None):
        super().__init__(sys_bus, AGENT_PATH)
        self.sys_bus = sys_bus
        self.session_bus = session_bus
        # Active interactive request (BlueZ only runs one agent prompt at a time)
        self._pending = None  # dict: {nid, timer_id, proc, reply_cb, error_cb, resolved}

        if self.session_bus is not None:
            self.session_bus.add_signal_receiver(
                self._on_action_invoked,
                dbus_interface=NOTIF_IFACE,
                signal_name="ActionInvoked",
                path=NOTIF_OBJ_PATH,
            )
            self.session_bus.add_signal_receiver(
                self._on_notification_closed,
                dbus_interface=NOTIF_IFACE,
                signal_name="NotificationClosed",
                path=NOTIF_OBJ_PATH,
            )

    def _close_notification(self, nid: int | None) -> None:
        if not nid or self.session_bus is None:
            return
        try:
            notif = dbus.Interface(
                self.session_bus.get_object(NOTIF_BUS_NAME, NOTIF_OBJ_PATH),
                NOTIF_IFACE,
            )
            notif.CloseNotification(dbus.UInt32(nid))
        except Exception:
            pass

    def _finish_pending(self, req: dict, accepted: bool, value=None, canceled: bool = False) -> None:
        if req["resolved"]:
            return
        req["resolved"] = True
        if self._pending is req:
            self._pending = None
        if req.get("timer_id"):
            try:
                GLib.source_remove(req["timer_id"])
            except Exception:
                pass
            req["timer_id"] = None
        proc = req.get("proc")
        if proc is not None and proc.poll() is None:
            try:
                proc.terminate()
            except Exception:
                pass
        if req.get("nid") is not None:
            self._close_notification(req["nid"])
            req["nid"] = None

        if accepted:
            if value is None:
                req["reply_cb"]()
            else:
                req["reply_cb"](value)
        elif canceled:
            req["error_cb"](CanceledError("Pairing canceled"))
        else:
            req["error_cb"](RejectedError("Request rejected by user"))

    def _cancel_existing(self) -> None:
        if self._pending is not None:
            self._finish_pending(self._pending, accepted=False, canceled=True)

    def _on_action_invoked(self, nid, action_key) -> None:
        req = self._pending
        if req is None or req.get("nid") != int(nid):
            return
        self._finish_pending(req, accepted=(str(action_key) == "accept"))

    def _on_notification_closed(self, nid, _reason) -> None:
        req = self._pending
        if req is None or req.get("nid") != int(nid):
            return
        # Toast dismissed or expired without pressing "Đồng ý" -> reject cleanly
        req["nid"] = None
        self._finish_pending(req, accepted=False)

    def _prompt_confirm(self, title: str, body: str, reply_cb, error_cb) -> None:
        self._cancel_existing()
        req = {
            "nid": None,
            "timer_id": None,
            "proc": None,
            "reply_cb": reply_cb,
            "error_cb": error_cb,
            "resolved": False,
        }
        self._pending = req

        def on_timeout():
            req["timer_id"] = None
            self._finish_pending(req, accepted=False)
            return False

        # Prefer Quickshell's org.freedesktop.Notifications interactive toast
        if self.session_bus is not None:
            try:
                notif = dbus.Interface(
                    self.session_bus.get_object(NOTIF_BUS_NAME, NOTIF_OBJ_PATH),
                    NOTIF_IFACE,
                )
                nid = notif.Notify(
                    "Bluetooth",
                    dbus.UInt32(0),
                    "bluetooth",
                    title,
                    body,
                    dbus.Array(["accept", "Đồng ý", "reject", "Từ chối"], signature="s"),
                    dbus.Dictionary(
                        {
                            "urgency": dbus.Byte(2),
                            "category": dbus.String("device"),
                        },
                        signature="sv",
                    ),
                    dbus.Int32(PROMPT_TIMEOUT_SEC * 1000),
                )
                req["nid"] = int(nid)
                req["timer_id"] = GLib.timeout_add_seconds(PROMPT_TIMEOUT_SEC + 2, on_timeout)
                return
            except Exception:
                pass

        # Fallback: zenity confirmation dialog (never auto-accept if unavailable)
        if not shutil.which("zenity"):
            self._finish_pending(req, accepted=False)
            return

        def run_zenity():
            try:
                proc = subprocess.Popen(
                    [
                        "zenity",
                        "--question",
                        "--title",
                        title,
                        "--text",
                        body,
                        "--ok-label=Đồng ý",
                        "--cancel-label=Từ chối",
                        f"--timeout={PROMPT_TIMEOUT_SEC}",
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                req["proc"] = proc
                rc = proc.wait()
                GLib.idle_add(self._finish_pending, req, rc == 0)
            except Exception:
                GLib.idle_add(self._finish_pending, req, False)

        threading.Thread(target=run_zenity, daemon=True).start()

    def _prompt_entry(self, title: str, body: str, numeric: bool, reply_cb, error_cb) -> None:
        self._cancel_existing()
        req = {
            "nid": None,
            "timer_id": None,
            "proc": None,
            "reply_cb": reply_cb,
            "error_cb": error_cb,
            "resolved": False,
        }
        self._pending = req

        if not shutil.which("zenity"):
            notify_info(title, f"{body} (từ chối: thiếu hộp thoại nhập mã)")
            self._finish_pending(req, accepted=False)
            return

        def run_entry():
            try:
                proc = subprocess.Popen(
                    [
                        "zenity",
                        "--entry",
                        "--title",
                        title,
                        "--text",
                        body,
                        "--ok-label=Đồng ý",
                        "--cancel-label=Từ chối",
                        f"--timeout={PROMPT_TIMEOUT_SEC}",
                    ],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                )
                req["proc"] = proc
                out, _ = proc.communicate()
                val = (out or "").strip()
                if proc.returncode == 0 and val:
                    if numeric:
                        if val.isdigit():
                            GLib.idle_add(self._finish_pending, req, True, dbus.UInt32(int(val)))
                            return
                    else:
                        GLib.idle_add(self._finish_pending, req, True, dbus.String(val))
                        return
                GLib.idle_add(self._finish_pending, req, False)
            except Exception:
                GLib.idle_add(self._finish_pending, req, False)

        threading.Thread(target=run_entry, daemon=True).start()

    @dbus.service.method(AGENT_INTERFACE, in_signature="", out_signature="")
    def Release(self):
        self._cancel_existing()

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="os",
        out_signature="",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def AuthorizeService(self, device, uuid, reply_cb, error_cb):
        name = device_label(self.sys_bus, device)
        svc = friendly_uuid(str(uuid))
        self._prompt_confirm(
            "Bluetooth — Cho phép dịch vụ?",
            f"{name} muốn dùng dịch vụ {svc}. Bạn có đồng ý không?",
            reply_cb,
            error_cb,
        )

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="o",
        out_signature="s",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestPinCode(self, device, reply_cb, error_cb):
        name = device_label(self.sys_bus, device)
        self._prompt_entry(
            "Bluetooth — Nhập mã PIN",
            f"Nhập mã PIN để ghép đôi với {name}:",
            numeric=False,
            reply_cb=reply_cb,
            error_cb=error_cb,
        )

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="o",
        out_signature="u",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestPasskey(self, device, reply_cb, error_cb):
        name = device_label(self.sys_bus, device)
        self._prompt_entry(
            "Bluetooth — Nhập Passkey",
            f"Nhập mã số 6 chữ số để ghép đôi với {name}:",
            numeric=True,
            reply_cb=reply_cb,
            error_cb=error_cb,
        )

    @dbus.service.method(AGENT_INTERFACE, in_signature="ouq", out_signature="")
    def DisplayPasskey(self, device, passkey, entered):
        name = device_label(self.sys_bus, device)
        notify_info("Bluetooth Passkey", f"Nhập mã {passkey:06d} trên {name}")

    @dbus.service.method(AGENT_INTERFACE, in_signature="os", out_signature="")
    def DisplayPinCode(self, device, pincode):
        name = device_label(self.sys_bus, device)
        notify_info("Bluetooth PIN", f"Nhập mã {pincode} trên {name}")

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="ou",
        out_signature="",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestConfirmation(self, device, passkey, reply_cb, error_cb):
        name = device_label(self.sys_bus, device)
        self._prompt_confirm(
            "Bluetooth — Xác nhận ghép đôi",
            f"Ghép đôi với {name}?\nMã xác nhận: {passkey:06d}",
            reply_cb,
            error_cb,
        )

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="o",
        out_signature="",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestAuthorization(self, device, reply_cb, error_cb):
        name = device_label(self.sys_bus, device)
        self._prompt_confirm(
            "Bluetooth — Yêu cầu ghép đôi",
            f"Cho phép {name} ghép đôi với máy này?",
            reply_cb,
            error_cb,
        )

    @dbus.service.method(AGENT_INTERFACE, in_signature="", out_signature="")
    def Cancel(self):
        self._cancel_existing()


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
    sys_bus = dbus.SystemBus()
    try:
        session_bus = dbus.SessionBus()
    except Exception:
        session_bus = None

    _agent = LilzieusBluetoothAgent(sys_bus, session_bus)

    def register_agent():
        try:
            mgr = dbus.Interface(
                sys_bus.get_object("org.bluez", "/org/bluez"),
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

    sys_bus.add_signal_receiver(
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
