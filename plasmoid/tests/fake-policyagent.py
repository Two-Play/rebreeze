#!/usr/bin/env python3
"""A stand-in for PowerDevil's PolicyAgent, for the private bus of panel.sh.

It owns the names Plasma's InhibitionControl talks to (seen with dbus-monitor
on Plasma 6.8): org.freedesktop.PowerManagement.Inhibit and
org.freedesktop.ScreenSaver take and release the manual block (Inhibit,
UnInhibit), org.kde.Solid.PowerManagement(.PolicyAgent) lists who blocks
(RequestedInhibitions, HasInhibition). Like the real ones it lets go of what
a caller held when that caller leaves the bus. Its state goes as one line per
change to the file given as argument:

    sleep=<n> screen=<n> apps=<name,…>

(n: what callers on the bus hold, without the built-in example app)

Nothing here can reach the real session: it only runs under dbus-run-session.
"""
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

LOG = sys.argv[1]
IFACE = "org.kde.Solid.PowerManagement.PolicyAgent"
PATH = "/org/kde/Solid/PowerManagement/PolicyAgent"
FDO = "org.freedesktop.PowerManagement.Inhibit"
FDO_PATHS = ("/org/freedesktop/PowerManagement/Inhibit", "/org/freedesktop/PowerManagement")
SAVER = "org.freedesktop.ScreenSaver"


class Agent(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, PATH)
        self.bus = bus
        self.cookie = 0
        # cookie -> (sender, types, app, reason)
        self.held = {}
        # an app that blocks sleep already, like a video player would
        self.held[self.next_cookie()] = (None, 1, "org.example.player", "Playing a video")
        bus.add_signal_receiver(self.owner_changed, "NameOwnerChanged", "org.freedesktop.DBus")
        self.write()

    def next_cookie(self):
        self.cookie += 1
        return self.cookie

    def write(self):
        apps = ",".join(sorted(v[2] for v in self.held.values()))
        # held: what callers on the bus took (not the built-in example)
        sleep = sum(1 for v in self.held.values() if v[0] is not None and v[1] & 1)
        screen = sum(1 for v in self.held.values() if v[0] is not None and v[1] & 2)
        with open(LOG, "a") as f:
            f.write(f"sleep={sleep} screen={screen} apps={apps}\n")

    def listed(self):
        out = []
        for _, types, app, reason in self.held.values():
            if types & 1:
                out.append(("sleep", app, reason, "block", dbus.UInt32(3)))
            if types & 2:
                out.append(("idle", app, reason, "block", dbus.UInt32(3)))
        return dbus.Array(out, signature="(ssssu)")

    def changed(self):
        self.write()
        lst = self.listed()
        self.PropertiesChanged(IFACE, {"RequestedInhibitions": lst, "ActiveInhibitions": lst}, [])
        self.InhibitionsChanged({}, [])
        for f in fdos:
            f.HasInhibitChanged(bool(self.held))

    def owner_changed(self, name, old, new):
        if new == "":
            gone = [c for c, v in self.held.items() if v[0] == name]
            for c in gone:
                del self.held[c]
            if gone:
                self.changed()

    @dbus.service.method(IFACE, in_signature="uss", out_signature="u", sender_keyword="sender")
    def AddInhibition(self, types, app, reason, sender=None):
        c = self.next_cookie()
        self.held[c] = (sender, int(types), str(app), str(reason))
        self.changed()
        return dbus.UInt32(c)

    @dbus.service.method(IFACE, in_signature="u")
    def ReleaseInhibition(self, cookie):
        if self.held.pop(int(cookie), None) is not None:
            self.changed()

    @dbus.service.method(IFACE, in_signature="u", out_signature="b")
    def HasInhibition(self, types):
        return any(v[1] & int(types) for v in self.held.values())

    @dbus.service.method(IFACE, in_signature="ssb")
    def SetInhibitionAllowed(self, who, why, allowed):
        with open(LOG, "a") as f:
            f.write(f"allowed who={who} allowed={bool(allowed)}\n")
        self.write()

    @dbus.service.method(IFACE, out_signature="a(ss)")
    def ListInhibitions(self):
        return dbus.Array([(v[2], v[3]) for v in self.held.values()], signature="(ss)")

    @dbus.service.signal(IFACE, signature="a(ss)as")
    def InhibitionsChanged(self, added, removed):
        pass

    @dbus.service.signal(dbus.PROPERTIES_IFACE, signature="sa{sv}as")
    def PropertiesChanged(self, interface, changed, invalidated):
        pass

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature="ss", out_signature="v")
    def Get(self, interface, prop):
        return self.listed()

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        lst = self.listed()
        return {"RequestedInhibitions": lst, "ActiveInhibitions": lst}


class Fdo(dbus.service.Object):
    """org.freedesktop.PowerManagement.Inhibit: blocks sleep."""

    def __init__(self, bus, path, agent):
        super().__init__(bus, path)
        self.agent = agent

    @dbus.service.method(FDO, in_signature="ss", out_signature="u", sender_keyword="sender")
    def Inhibit(self, app, reason, sender=None):
        return self.agent.AddInhibition(1, app, reason, sender=sender)

    @dbus.service.method(FDO, in_signature="u")
    def UnInhibit(self, cookie):
        self.agent.ReleaseInhibition(cookie)

    @dbus.service.method(FDO, out_signature="b")
    def HasInhibit(self):
        return bool(self.agent.held)

    @dbus.service.signal(FDO, signature="b")
    def HasInhibitChanged(self, has):
        pass


class Saver(dbus.service.Object):
    """org.freedesktop.ScreenSaver: blocks screen locking."""

    def __init__(self, bus, agent):
        super().__init__(bus, "/ScreenSaver")
        self.agent = agent

    @dbus.service.method(SAVER, in_signature="ss", out_signature="u", sender_keyword="sender")
    def Inhibit(self, app, reason, sender=None):
        return self.agent.AddInhibition(2, app, reason, sender=sender)

    @dbus.service.method(SAVER, in_signature="u")
    def UnInhibit(self, cookie):
        self.agent.ReleaseInhibition(cookie)


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
session = dbus.SessionBus()
names = [dbus.service.BusName(n, session) for n in
         ("org.kde.Solid.PowerManagement", IFACE, "org.freedesktop.PowerManagement", FDO, SAVER)]
fdos = []
agent = Agent(session)
fdos += [Fdo(session, p, agent) for p in FDO_PATHS]
saver = Saver(session, agent)
GLib.MainLoop().run()
