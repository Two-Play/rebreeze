#!/usr/bin/env python3
"""Another program that holds Meta+V at KGlobalAccel on the private test
bus, as Klipper does in a real session (tests/shortcuts.sh).

SPDX-License-Identifier: GPL-2.0-or-later
"""
import dbus
import dbus.mainloop.glib
from gi.repository import GLib

dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
accel = dbus.Interface(bus.get_object("org.kde.kglobalaccel", "/kglobalaccel"), "org.kde.KGlobalAccel")
action = dbus.Array(["rbtest-other", "show", "Other program", "Show"], signature="s")
accel.doRegister(action)
# Meta+V; flags: SetPresent (2) | NoAutoloading (4)
accel.setShortcut(action, dbus.Array([0x10000000 | 0x56], signature="i"), dbus.UInt32(6))
print("ready", flush=True)
GLib.MainLoop().run()
