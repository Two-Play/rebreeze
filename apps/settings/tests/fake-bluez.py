#!/usr/bin/env python3
"""
A made-up BlueZ for the cut-off test session (tests/run.sh with
REBREEZE_TEST_BLUEZ=1): org.bluez on the private system bus with one adapter
and one paired device, enough for BluezQt to see Bluetooth as running. Every
property a page sets is written to the log ("SET path property value") and
kept, so the page reads it back like from the real service.

Only the BlueZ service is made up: switching Bluetooth itself on or off goes
through the kernel's /dev/rfkill (BluezQt::Manager::setBluetoothBlocked),
which is the real hardware; tests must not use that switch.

    fake-bluez.py LOG        (DBUS_SYSTEM_BUS_ADDRESS is the private bus)

SPDX-License-Identifier: GPL-2.0-or-later
"""
import os
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

LOG = open(sys.argv[1] if len(sys.argv) > 1 else "/dev/null", "a", buffering=1)
PROPS = "org.freedesktop.DBus.Properties"
ADAPTER = "/org/bluez/hci0"
DEVICE = ADAPTER + "/dev_AA_BB_CC_DD_EE_01"

OBJECTS = {
    "/org/bluez": {
        "org.bluez.AgentManager1": {},
        "org.bluez.ProfileManager1": {},
    },
    ADAPTER: {
        "org.bluez.Adapter1": {
            "Address": dbus.String("AA:BB:CC:DD:EE:00"), "AddressType": dbus.String("public"),
            "Name": dbus.String("rbtest"), "Alias": dbus.String("rbtest"), "Class": dbus.UInt32(0x6c010c),
            "Powered": dbus.Boolean(True), "PowerState": dbus.String("on"),
            "Discoverable": dbus.Boolean(False), "DiscoverableTimeout": dbus.UInt32(180),
            "Pairable": dbus.Boolean(True), "PairableTimeout": dbus.UInt32(0), "Discovering": dbus.Boolean(False),
            "UUIDs": dbus.Array([], signature="s"), "Modalias": dbus.String("usb:v1D6Bp0246d0540"),
        },
    },
    DEVICE: {
        "org.bluez.Device1": {
            "Address": dbus.String("AA:BB:CC:DD:EE:01"), "AddressType": dbus.String("public"),
            "Name": dbus.String("Test Headphones"), "Alias": dbus.String("Test Headphones"),
            "Icon": dbus.String("audio-headphones"), "Class": dbus.UInt32(0x240404), "Appearance": dbus.UInt16(0),
            "Paired": dbus.Boolean(True), "Bonded": dbus.Boolean(True), "Trusted": dbus.Boolean(False),
            "Blocked": dbus.Boolean(False), "LegacyPairing": dbus.Boolean(False), "Connected": dbus.Boolean(False),
            "ServicesResolved": dbus.Boolean(False), "WakeAllowed": dbus.Boolean(False),
            "UUIDs": dbus.Array(["0000110b-0000-1000-8000-00805f9b34fb"], signature="s"),
            "Adapter": dbus.ObjectPath(ADAPTER), "Modalias": dbus.String(""),
        },
    },
}


class Root(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.ObjectManager", out_signature="a{oa{sa{sv}}}")
    def GetManagedObjects(self):
        return {dbus.ObjectPath(p): {i: dbus.Dictionary(v, signature="sv") for i, v in ifaces.items()}
                for p, ifaces in OBJECTS.items()}

    @dbus.service.signal("org.freedesktop.DBus.ObjectManager", signature="oa{sa{sv}}")
    def InterfacesAdded(self, path, ifaces): pass

    @dbus.service.signal("org.freedesktop.DBus.ObjectManager", signature="oas")
    def InterfacesRemoved(self, path, ifaces): pass


class Obj(dbus.service.Object):
    def __init__(self, bus, path):
        super().__init__(bus, path)
        self.path = path

    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, prop):
        return OBJECTS[self.path][iface][prop]

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return dbus.Dictionary(OBJECTS[self.path].get(iface, {}), signature="sv")

    @dbus.service.method(PROPS, in_signature="ssv")
    def Set(self, iface, prop, value):
        LOG.write(f"SET {self.path} {prop} {value!r}\n")
        OBJECTS[self.path][iface][prop] = value
        self.PropertiesChanged(iface, {prop: value}, [])

    @dbus.service.signal(PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, iface, changed, invalidated): pass

    # org.bluez.AgentManager1 / ProfileManager1 (on /org/bluez)
    @dbus.service.method("org.bluez.AgentManager1", in_signature="os")
    def RegisterAgent(self, agent, capability): LOG.write(f"CALL RegisterAgent {capability}\n")

    @dbus.service.method("org.bluez.AgentManager1", in_signature="o")
    def UnregisterAgent(self, agent): pass

    @dbus.service.method("org.bluez.AgentManager1", in_signature="o")
    def RequestDefaultAgent(self, agent): pass

    @dbus.service.method("org.bluez.ProfileManager1", in_signature="osa{sv}")
    def RegisterProfile(self, profile, uuid, options): pass

    @dbus.service.method("org.bluez.ProfileManager1", in_signature="o")
    def UnregisterProfile(self, profile): pass

    # org.bluez.Adapter1 / Device1: answered, nothing happens
    @dbus.service.method("org.bluez.Adapter1")
    def StartDiscovery(self): LOG.write("CALL StartDiscovery\n")

    @dbus.service.method("org.bluez.Adapter1")
    def StopDiscovery(self): pass

    @dbus.service.method("org.bluez.Adapter1", in_signature="a{sv}")
    def SetDiscoveryFilter(self, f): pass

    @dbus.service.method("org.bluez.Adapter1", in_signature="o")
    def RemoveDevice(self, device): LOG.write(f"CALL RemoveDevice {device}\n")

    @dbus.service.method("org.bluez.Device1")
    def Connect(self): LOG.write("CALL Connect\n")

    @dbus.service.method("org.bluez.Device1")
    def Disconnect(self): LOG.write("CALL Disconnect\n")


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.bus.BusConnection(os.environ["DBUS_SYSTEM_BUS_ADDRESS"])
name = dbus.service.BusName("org.bluez", bus)
Root(bus, "/")
objs = [Obj(bus, p) for p in OBJECTS]
LOG.write("READY bluez\n")
GLib.MainLoop().run()
