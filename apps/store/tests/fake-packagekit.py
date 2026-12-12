#!/usr/bin/env python3
"""
A made-up PackageKit on the private system bus of a test session
(DBUS_SYSTEM_BUS_ADDRESS, never the real one): a handful of system updates,
one for each kind of restart (the restart enum of GetUpdateDetail, or a
name the store knows: kernel, desktop), their details, an offline update
that can be "triggered", and a transaction history for the settings page.
Nothing is installed: changing calls are only written to the log.

    fake-packagekit.py LOG [--metered N]

--metered N also stands in for NetworkManager's Metered property (1 yes,
2 no, 3 guessed yes, 4 guessed no).

SPDX-License-Identifier: GPL-2.0-or-later
"""
import os
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

LOG = open(sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else "/dev/null", "a", buffering=1)
METERED = None
if "--metered" in sys.argv:
    METERED = int(sys.argv[sys.argv.index("--metered") + 1])

PK = "org.freedesktop.PackageKit"
TR = "org.freedesktop.PackageKit.Transaction"
OFFLINE = "org.freedesktop.PackageKit.Offline"
PROPS = "org.freedesktop.DBus.Properties"

# id, info (8 security, 7 important, 6 bug fix, 4 enhancement), summary,
# restart (0 unknown, 1 none, 2 application, 3 session, 4 system, 6 security system)
UPDATES = [
    ("kernel-core;6.99.1-100.fc45;x86_64;updates", 7, "The Linux kernel (made up)", 4),
    ("plasma-workspace;6.9.0-1.fc45;x86_64;updates", 6, "Plasma workspace (made up)", 0),
    ("rebreeze-fake-viewer;3.1-1.fc45;x86_64;updates", 6, "A viewer app (made up)", 2),
    ("rebreeze-fake-docs;1.2-1.fc45;noarch;updates", 4, "Documentation (made up)", 1),
    ("rebreeze-fake-lib;2.0-1.fc45;x86_64;updates", 8, "A core library with a security fix (made up)", 6),
]

# the history: path, when, ok, role (22 update, 11 install, 14 remove), ms, data
HISTORY = [
    ("2026-12-10T09:12:00Z", True, 22, 61000,
     "updating\tkernel-core;6.98.4-200.fc45;x86_64;updates\nupdating\tfirefox;146.0-1.fc45;x86_64;updates\n"),
    ("2026-12-08T18:40:00Z", True, 11, 9000, "installing\trebreeze-fake-viewer;3.0-1.fc45;x86_64;fedora\n"),
    ("2026-12-05T07:30:00Z", False, 22, 4000, "updating\tmesa-dri-drivers;26.0.1-1.fc45;x86_64;updates\n"),
    ("2026-12-01T12:00:00Z", True, 13, 2000, ""),
]

state = {"triggered": False, "prepared": [], "n": 0}


def later(f, ms=60):
    GLib.timeout_add(ms, lambda: (f(), False)[1])


class Transaction(dbus.service.Object):
    def __init__(self, bus, path):
        super().__init__(bus, path)
        self.path = path

    def finish(self, ok=True, ms=80):
        def go():
            if not ok:
                self.ErrorCode(dbus.UInt32(1), "made up error")
            self.Finished(dbus.UInt32(1 if ok else 2), dbus.UInt32(10))
        later(go, ms)

    # ---- signals ----
    @dbus.service.signal(TR, signature="uss")
    def Package(self, info, pid, summary): pass

    @dbus.service.signal(TR, signature="sasasasasasussuss")
    def UpdateDetail(self, pid, updates, obsoletes, vendor, bugs, cves, restart, text, changelog, st, issued, updated): pass

    @dbus.service.signal(TR, signature="a{sv}")
    def Details(self, values): pass

    @dbus.service.signal(TR, signature="uu")
    def Finished(self, exit, runtime): pass

    @dbus.service.signal(TR, signature="us")
    def ErrorCode(self, code, details): pass

    @dbus.service.signal(TR, signature="osbuusus")
    def Transaction(self, path, when, ok, role, duration, data, uid, cmdline): pass

    # ---- methods ----
    @dbus.service.method(TR, in_signature="as")
    def SetHints(self, hints): pass

    @dbus.service.method(TR, in_signature="t")
    def GetUpdates(self, flt):
        LOG.write("CALL GetUpdates\n")

        def go():
            for pid, info, summary, _ in UPDATES:
                self.Package(dbus.UInt32(info), pid, summary)
        later(go, 30)
        self.finish()

    @dbus.service.method(TR, in_signature="as")
    def GetUpdateDetail(self, ids):
        LOG.write(f"CALL GetUpdateDetail {len(ids)}\n")

        def go():
            for pid in ids:
                u = next((u for u in UPDATES if u[0] == pid), None)
                if not u:
                    continue
                name, version = pid.split(";")[0:2]
                cves = ["https://www.cve.org/CVERecord?id=CVE-2026-0002"] if u[1] == 8 else []
                self.UpdateDetail(pid, dbus.Array([f"{name};1.0-1.fc45;x86_64;installed"], "s"), dbus.Array([], "s"),
                                  dbus.Array(["https://bodhi.fedoraproject.org/updates/FEDORA-2026-fake"], "s"),
                                  dbus.Array([], "s"), dbus.Array(cves, "s"), dbus.UInt32(u[3]),
                                  f"Made-up update of {name}.", f"* Tue Dec 01 2026 Tester - {version}\n- made up",
                                  dbus.UInt32(1), "2026-12-01T10:00:00Z", "2026-12-01T10:00:00Z")
        later(go, 30)
        self.finish()

    @dbus.service.method(TR, in_signature="as")
    def GetDetails(self, ids):
        LOG.write(f"CALL GetDetails {len(ids)}\n")

        def go():
            for pid in ids:
                self.Details({"package-id": pid, "download-size": dbus.UInt64(1430000), "size": dbus.UInt64(4790000),
                              "url": "https://example.org/"})
        later(go, 30)
        self.finish()

    @dbus.service.method(TR, in_signature="tas")
    def Resolve(self, flt, names):
        LOG.write(f"CALL Resolve {list(names)}\n")
        self.finish(False)

    @dbus.service.method(TR, in_signature="b")
    def RefreshCache(self, force):
        LOG.write("CALL RefreshCache\n")
        self.finish()

    @dbus.service.method(TR, in_signature="tas")
    def UpdatePackages(self, flags, ids):
        # never installs anything: only remembers what an offline update would do
        LOG.write(f"CALL UpdatePackages {int(flags)} {list(ids)}\n")
        if flags & (1 << 3):
            state["prepared"] = list(ids)
        self.finish()

    @dbus.service.method(TR, in_signature="u")
    def GetOldTransactions(self, number):
        LOG.write(f"CALL GetOldTransactions {int(number)}\n")

        def go():
            for i, (when, ok, role, ms, data) in enumerate(HISTORY[:number or len(HISTORY)]):
                self.Transaction(dbus.ObjectPath(f"/{i + 1}_fake"), when, ok, dbus.UInt32(role), dbus.UInt32(ms), data,
                                 dbus.UInt32(1000), "/usr/bin/fake")
        later(go, 30)
        self.finish()


class Root(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, "/org/freedesktop/PackageKit")
        self.bus = bus
        self.keep = []

    @dbus.service.method(PK, out_signature="o")
    def CreateTransaction(self):
        state["n"] += 1
        path = f"/{state['n']}_fake"
        t = Transaction(self.bus, path)
        self.keep.append(t)
        return dbus.ObjectPath(path)

    @dbus.service.method(PK, in_signature="u", out_signature="u")
    def GetTimeSinceAction(self, role):
        return dbus.UInt32(3600)

    @dbus.service.signal(PK)
    def UpdatesChanged(self): pass

    @dbus.service.method(OFFLINE, in_signature="s")
    def Trigger(self, action):
        LOG.write(f"CALL Offline.Trigger {action}\n")
        state["triggered"] = True

    @dbus.service.method(OFFLINE)
    def Cancel(self):
        LOG.write("CALL Offline.Cancel\n")
        state["triggered"] = False

    @dbus.service.method(OFFLINE)
    def ClearResults(self): pass

    @dbus.service.method(OFFLINE, out_signature="as")
    def GetPrepared(self):
        return dbus.Array(state["prepared"], "s")

    def props(self, iface):
        if iface == OFFLINE:
            return {"UpdateTriggered": dbus.Boolean(state["triggered"]), "UpdatePrepared": dbus.Boolean(bool(state["prepared"])),
                    "TriggerAction": "reboot" if state["triggered"] else "unset"}
        return {"VersionMajor": dbus.UInt32(1), "Locked": dbus.Boolean(False), "NetworkState": dbus.UInt32(2)}

    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, name):
        return self.props(iface)[name]

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return self.props(iface)


class NetworkManager(dbus.service.Object):
    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, name):
        if name == "Metered":
            return dbus.UInt32(METERED)
        raise dbus.exceptions.DBusException("org.freedesktop.DBus.Error.UnknownProperty", name)

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return {"Metered": dbus.UInt32(METERED)}


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.bus.BusConnection(os.environ["DBUS_SYSTEM_BUS_ADDRESS"])
names = [dbus.service.BusName(PK, bus)]
root = Root(bus)
if METERED is not None:
    names.append(dbus.service.BusName("org.freedesktop.NetworkManager", bus))
    nm = NetworkManager(bus, "/org/freedesktop/NetworkManager")
LOG.write("READY packagekit\n")
GLib.MainLoop().run()
