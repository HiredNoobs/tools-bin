#!/usr/bin/env python3
"""Bluetooth pairing agent for Quickshell (services/BluetoothAgent.qml starts it).

BlueZ asks its agent to confirm pairing codes, enter PINs and allow incoming pairing; without
one, phones and keyboards can't pair. Each request goes to the shell as a JSON line on stdout,
and the shell answers on stdin with "<id> accept [value]" or "<id> reject". Devices you accept
are trusted, so they reconnect without asking (allowing a single service doesn't trust). Exits
when the shell does (stdin closes).
"""

import json
import os
import sys
from collections import namedtuple

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

BLUEZ = "org.bluez"
AGENT_PATH = "/org/quickshell/bluetooth_agent"
CAPABILITY = "KeyboardDisplay"


class Rejected(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Rejected"


class Canceled(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Canceled"


# A request waiting for the shell's answer; `trusts`: whether accepting trusts the device
Request = namedtuple("Request", "kind device reply error trusts")

bus = None
loop = None
# The requests waiting, by id
pending = {}
next_id = 0
# Answers read so far that don't end in a newline yet
unread = b""


def send(message):
    print(json.dumps(message), flush=True)


def device_props(path):
    return dbus.Interface(bus.get_object(BLUEZ, path), "org.freedesktop.DBus.Properties")


def device_property(path, name, default=None):
    try:
        return device_props(path).Get("org.bluez.Device1", name)
    except dbus.DBusException:
        return default


def device_name(path):
    return str(device_property(path, "Alias", str(path).rsplit("/", 1)[-1]))


def trust(path):
    try:
        device_props(path).Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
    except dbus.DBusException:
        pass


def ask(kind, device, reply, error, trusts=True, **extra):
    """Passes a request to the shell; BlueZ gets its answer when the shell replies."""
    global next_id
    next_id += 1
    pending[next_id] = Request(kind, device, reply, error, trusts)
    send({"id": next_id, "type": kind, "device": device_name(device), "path": str(device), **extra})


class Agent(dbus.service.Object):
    @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
    def Release(self):
        pass

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="s",
                         async_callbacks=("reply", "error"))
    def RequestPinCode(self, device, reply, error):
        ask("pin", device, reply, error)

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="u",
                         async_callbacks=("reply", "error"))
    def RequestPasskey(self, device, reply, error):
        ask("passkey", device, reply, error)

    # The device (e.g. a keyboard) needs this typed on it; nothing to answer
    @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
    def DisplayPinCode(self, device, pincode):
        send({"id": 0, "type": "display", "device": device_name(device), "path": str(device),
              "code": str(pincode)})

    @dbus.service.method("org.bluez.Agent1", in_signature="ouq", out_signature="")
    def DisplayPasskey(self, device, passkey, entered):
        send({"id": 0, "type": "display", "device": device_name(device), "path": str(device),
              "code": f"{int(passkey):06d}", "entered": int(entered)})

    @dbus.service.method("org.bluez.Agent1", in_signature="ou", out_signature="",
                         async_callbacks=("reply", "error"))
    def RequestConfirmation(self, device, passkey, reply, error):
        ask("confirm", device, reply, error, code=f"{int(passkey):06d}")

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="",
                         async_callbacks=("reply", "error"))
    def RequestAuthorization(self, device, reply, error):
        ask("authorize", device, reply, error)

    # A device using a service (audio, file transfer…): a trusted one needs no asking (BlueZ
    # rarely asks then); anything else, paired or not, is asked about each time
    @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="",
                         async_callbacks=("reply", "error"))
    def AuthorizeService(self, device, uuid, reply, error):
        if device_property(device, "Trusted", False):
            reply()
        else:
            ask("service", device, reply, error, trusts=False)

    @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
    def Cancel(self):
        for request in pending.values():
            request.error(Canceled("Canceled"))
        pending.clear()
        send({"id": 0, "type": "cancel"})


# Several answers can come at once (closing the window rejects everything waiting), so read
# what's there and answer each complete line; Python's own buffered readline would leave the
# rest unread until more arrives
def on_answer(source, condition):
    global unread
    chunk = os.read(sys.stdin.fileno(), 4096)
    if not chunk:
        loop.quit()
        return False
    unread += chunk
    *lines, unread = unread.split(b"\n")
    for line in lines:
        answer(line.decode(errors="replace"))
    return True


def answer(line):
    parts = line.split(maxsplit=2)
    if len(parts) < 2 or not parts[0].isdigit():
        return
    request = pending.pop(int(parts[0]), None)
    if request is None:
        return
    value = parts[2].strip() if len(parts) > 2 else ""
    if parts[1] != "accept":
        request.error(Rejected("Rejected"))
        return
    if request.kind == "passkey" and not (value.isdigit() and int(value) <= 999999):
        request.error(Rejected("Not a passkey"))
        return
    if request.kind == "pin":
        request.reply(value)
    elif request.kind == "passkey":
        request.reply(dbus.UInt32(int(value)))
    else:
        request.reply()
    if request.trusts:
        trust(request.device)


def register(*_):
    """Registers as the default agent; again whenever bluetoothd (re)starts."""
    try:
        manager = dbus.Interface(bus.get_object(BLUEZ, "/org/bluez"), "org.bluez.AgentManager1")
        manager.RegisterAgent(AGENT_PATH, CAPABILITY)
        manager.RequestDefaultAgent(AGENT_PATH)
        send({"id": 0, "type": "ready"})
    except dbus.DBusException as e:
        send({"id": 0, "type": "error", "message": e.get_dbus_message()})


def main():
    global bus, loop
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    Agent(bus, AGENT_PATH)
    bus.watch_name_owner(BLUEZ, lambda owner: owner and register())
    GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, on_answer)
    loop = GLib.MainLoop()
    loop.run()


if __name__ == "__main__":
    main()
