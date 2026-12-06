#!/usr/bin/env python3
"""
cups-pk-helper for the cut-off test session (tests/run.sh with
REBREEZE_TEST_CUPS=1): org.opensuse.CupsPkHelper.Mechanism on the private
system bus. It does what the real helper does for adding and removing
printers, through lpadmin, on the private CUPS server of the session
(CUPS_SERVER), so a printer added by a page really exists afterwards, with
its driver, on that server and nowhere else. Every call goes to the log.

    fake-cups-pk-helper.py LOG

SPDX-License-Identifier: GPL-2.0-or-later
"""
import os
import subprocess
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

LOG = open(sys.argv[1] if len(sys.argv) > 1 else "/dev/null", "a", buffering=1)
IFACE = "org.opensuse.CupsPkHelper.Mechanism"


def lpadmin(args):
    r = subprocess.run(["lpadmin"] + args, capture_output=True, text=True)
    LOG.write(f"RUN lpadmin {' '.join(args)} -> {r.returncode} {r.stderr.strip()}\n")
    # cups-pk-helper answers an error text, empty when it worked
    return "" if r.returncode == 0 else (r.stderr.strip() or "lpadmin failed")


class Helper(dbus.service.Object):
    def add(self, name, uri, ppd, info, location, file_ppd):
        args = ["-p", name, "-E", "-v", uri, "-P" if file_ppd else "-m", ppd]
        if info:
            args += ["-D", info]
        if location:
            args += ["-L", location]
        return lpadmin(args)

    @dbus.service.method(IFACE, in_signature="sssss", out_signature="s")
    def PrinterAdd(self, name, uri, ppd, info, location):
        LOG.write(f"CALL PrinterAdd {name} {uri} {ppd}\n")
        return self.add(name, uri, ppd, info, location, False)

    @dbus.service.method(IFACE, in_signature="sssss", out_signature="s")
    def PrinterAddWithPpdFile(self, name, uri, ppd, info, location):
        LOG.write(f"CALL PrinterAddWithPpdFile {name} {uri} {ppd}\n")
        return self.add(name, uri, ppd, info, location, True)

    @dbus.service.method(IFACE, in_signature="s", out_signature="s")
    def PrinterDelete(self, name):
        LOG.write(f"CALL PrinterDelete {name}\n")
        return lpadmin(["-x", name])


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.bus.BusConnection(os.environ["DBUS_SYSTEM_BUS_ADDRESS"])
name = dbus.service.BusName("org.opensuse.CupsPkHelper.Mechanism", bus)
Helper(bus, "/")
LOG.write("READY cups\n")
GLib.MainLoop().run()
