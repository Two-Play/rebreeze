#!/usr/bin/env python3
"""A stand-in for Klipper's D-Bus interface on the private test bus
(org.kde.klipper, /klipper, org.kde.klipper.klipper), with a few test
texts. For the run without the bridge plasmoid: the popup then lists the
texts Klipper's interface gives out. Every call is written to the log file.

    fake-klipper.py <log file>

SPDX-License-Identifier: GPL-2.0-or-later
"""
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

IFACE = "org.kde.klipper.klipper"
LOG = sys.argv[1]


def log(line):
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n")


class Klipper(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, "/klipper")
        self.items = ["newest test text", "a second test text", "the oldest test text"]
        self.contents = self.items[0]

    @dbus.service.method(IFACE, out_signature="as")
    def getClipboardHistoryMenu(self):
        log("menu")
        return dbus.Array(self.items, signature="s")

    @dbus.service.method(IFACE, in_signature="i", out_signature="s")
    def getClipboardHistoryItem(self, i):
        log("item %d" % i)
        return self.items[i] if 0 <= i < len(self.items) else ""

    @dbus.service.method(IFACE, in_signature="s")
    def setClipboardContents(self, text):
        log("set " + text)
        self.contents = str(text)

    @dbus.service.method(IFACE, out_signature="s")
    def getClipboardContents(self):
        return self.contents

    @dbus.service.method(IFACE)
    def clearClipboardHistory(self):
        log("clear")
        self.items = []


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.kde.klipper", bus)
Klipper(bus)
log("ready")
GLib.MainLoop().run()
