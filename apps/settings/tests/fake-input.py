#!/usr/bin/env python3
"""A stand-in for KWin's input devices on the test session bus.

    fake-input.py LOG

Offers org.rebreeze.FakeInput with /org/kde/KWin/InputDevice (the
manager) and one object per device, with the properties KWin's
org.kde.KWin.InputDevice has: a mouse, a touchpad, a tablet pen, a tablet
pad (buttons, ring, strip, dial) and a touch screen. Every property set is
written to LOG ("SET device property value"). tests/run.sh starts it with
REBREEZE_TEST_INPUT=1 and points the app at it (REBREEZE_INPUT_SERVICE), so
the mouse, touchpad, tablet and touch screen pages can be worked without
the hardware and without touching the real KWin.

SPDX-License-Identifier: GPL-2.0-or-later
"""
import json, sys
import dbus, dbus.service, dbus.mainloop.glib
from gi.repository import GLib

# the properties of a mouse, as KWin 6 reports them (type, value)
MOUSE = json.loads('''{"alphaNumericKeyboard":["b",false],"calibrationMatrix":["s","1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1"],"clickMethodAreas":["b",false],"clickMethodClickfinger":["b",false],"currentModes":["au",[]],"defaultCalibrationMatrix":["s","1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1"],"defaultClickMethodAreas":["b",false],"defaultClickMethodClickfinger":["b",false],"defaultInputArea":["(dddd)",[0.0,0.0,1.0,1.0]],"defaultMapToWorkspace":["b",false],"defaultOutputArea":["(dddd)",[0.0,0.0,1.0,1.0]],"defaultPointerAcceleration":["d",0.0],"defaultPointerAccelerationProfileAdaptive":["b",true],"defaultPointerAccelerationProfileFlat":["b",false],"defaultPressureCurve":["s","0,0;1,1;"],"defaultPressureRangeMax":["d",1.0],"defaultPressureRangeMin":["d",0.0],"defaultRotation":["u",0],"defaultScrollButton":["u",274],"defaultScrollButtonLock":["u",0],"deviceGroupId":["s","rbtest_mouse"],"disableEventsOnExternalMouse":["b",false],"disableEventsOnExternalMouseEnabledByDefault":["b",false],"disableWhileTyping":["b",false],"disableWhileTypingEnabledByDefault":["b",false],"enabled":["b",true],"enabledByDefault":["b",true],"gestureSupport":["b",false],"inputArea":["(dddd)",[0.0,0.0,1.0,1.0]],"isVirtual":["b",false],"keyboard":["b",false],"leftHanded":["b",false],"leftHandedEnabledByDefault":["b",false],"lidSwitch":["b",false],"lmrTapButtonMap":["b",false],"lmrTapButtonMapEnabledByDefault":["b",false],"mapToWorkspace":["b",false],"middleEmulation":["b",false],"middleEmulationEnabledByDefault":["b",false],"name":["s","Test Mouse"],"naturalScroll":["b",false],"naturalScrollEnabledByDefault":["b",false],"numModes":["au",[]],"orientationDBus":["i",0],"outputArea":["(dddd)",[0.0,0.0,1.0,1.0]],"outputName":["s",""],"pointer":["b",true],"pointerAcceleration":["d",0.0],"pointerAccelerationProfileAdaptive":["b",true],"pointerAccelerationProfileFlat":["b",false],"pressureCurve":["s","0,0;1,1;"],"pressureRangeMax":["d",1.0],"pressureRangeMin":["d",0.0],"product":["u",1],"rotation":["u",0],"scrollButton":["u",274],"scrollButtonLock":["b",false],"scrollButtonLockEnabledByDefault":["b",false],"scrollEdge":["b",false],"scrollEdgeEnabledByDefault":["b",false],"scrollFactor":["d",1.0],"scrollOnButtonDown":["b",false],"scrollOnButtonDownEnabledByDefault":["b",false],"scrollTwoFinger":["b",false],"scrollTwoFingerEnabledByDefault":["b",false],"size":["(dd)",[-1.0,-1.0]],"supportedButtons":["i",65535],"supportsCalibrationMatrix":["b",false],"supportsClickMethodAreas":["b",false],"supportsClickMethodClickfinger":["b",false],"supportsDisableEvents":["b",true],"supportsDisableEventsOnExternalMouse":["b",false],"supportsDisableWhileTyping":["b",false],"supportsInputArea":["b",false],"supportsLeftHanded":["b",true],"supportsLmrTapButtonMap":["b",false],"supportsMiddleEmulation":["b",true],"supportsNaturalScroll":["b",true],"supportsOutputArea":["b",false],"supportsPointerAcceleration":["b",true],"supportsPointerAccelerationProfileAdaptive":["b",true],"supportsPointerAccelerationProfileFlat":["b",true],"supportsPressureRange":["b",false],"supportsRotation":["b",true],"supportsScrollEdge":["b",false],"supportsScrollOnButtonDown":["b",true],"supportsScrollTwoFinger":["b",false],"switchDevice":["b",false],"tabletModeSwitch":["b",false],"tabletPad":["b",false],"tabletPadButtonCount":["u",4294967295],"tabletPadDialCount":["u",4294967295],"tabletPadRingCount":["u",4294967295],"tabletPadStripCount":["u",4294967295],"tabletTool":["b",false],"tabletToolIsRelative":["b",false],"tapAndDrag":["b",false],"tapAndDragEnabledByDefault":["b",true],"tapDragLock":["b",false],"tapDragLockEnabledByDefault":["b",false],"tapFingerCount":["i",0],"tapToClick":["b",false],"tapToClickEnabledByDefault":["b",true],"touch":["b",false],"touchpad":["b",false],"vendor":["u",1]}''')
LOG = open(sys.argv[1], "a", buffering=1)
IFACE = "org.kde.KWin.InputDevice"
PROPS = "org.freedesktop.DBus.Properties"
DEV = {"rbtest_mouse": MOUSE}
base = MOUSE
def made_up(name, **flags):
    d = {k: list(v) for k, v in base.items()}
    for k in list(d):
        if k.startswith("supports") and d[k][0] == "b":
            d[k][1] = True
        if k in ("pointer", "keyboard", "touchpad", "touch", "tabletTool", "tabletPad", "isVirtual", "lidSwitch", "switchDevice", "alphaNumericKeyboard"):
            d[k][1] = False
    d["name"] = ["s", name]
    for k, v in flags.items():
        d[k] = [d.get(k, ["b"])[0], v]
    return d
DEV["fake_touchpad"] = made_up("Test Touchpad", touchpad=True, pointer=True, tapFingerCount=3)
DEV["fake_pen"] = made_up("Test Tablet Pen", tabletTool=True, pointer=True)
DEV["fake_pad"] = made_up("Test Tablet Pad", tabletPad=True, tabletPadButtonCount=4, tabletPadRingCount=1, tabletPadStripCount=1, tabletPadDialCount=1)
DEV["fake_touch"] = made_up("Test Touch Screen", touch=True)
for n, d in DEV.items():
    d["sysName"] = ["s", n]

def typed(sig, v):
    if sig == "b": return dbus.Boolean(v)
    if sig == "d": return dbus.Double(v)
    if sig == "u": return dbus.UInt32(max(0, int(v)))
    if sig == "i": return dbus.Int32(int(v))
    if sig.startswith("a"): return dbus.Array([typed(sig[1:], x) for x in v], signature=sig[1:] or "s")
    if sig.startswith("("): return dbus.Struct([dbus.Double(x) for x in v], signature=sig[1:-1])
    return dbus.String(v)

class Device(dbus.service.Object):
    def __init__(self, bus, name):
        super().__init__(bus, "/org/kde/KWin/InputDevice/" + name)
        self.name = name
    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, prop):
        s, v = DEV[self.name][prop]
        return typed(s, v)
    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return {k: typed(s, v) for k, (s, v) in DEV[self.name].items()}
    @dbus.service.method(PROPS, in_signature="ssv")
    def Set(self, iface, prop, value):
        LOG.write(f"SET {self.name} {prop} {value!r}\n")
        if prop in DEV[self.name]:
            DEV[self.name][prop][1] = value

MANAGER_XML = """<!DOCTYPE node PUBLIC "-//freedesktop//DTD D-BUS Object Introspection 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/introspect.dtd">
<node>
 <interface name="org.kde.KWin.InputDeviceManager">
  <property name="devicesSysNames" type="as" access="read"/>
  <signal name="deviceAdded"><arg name="sysName" type="s"/></signal>
  <signal name="deviceRemoved"><arg name="sysName" type="s"/></signal>
 </interface>
 <interface name="org.freedesktop.DBus.Properties">
  <method name="Get"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
  <method name="GetAll"><arg type="s" direction="in"/><arg type="a{sv}" direction="out"/></method>
 </interface>
""" + "".join(f' <node name="{n}"/>\n' for n in DEV) + "</node>"

class Manager(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.Introspectable", out_signature="s")
    def Introspect(self):
        return MANAGER_XML
    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, prop):
        if prop == "devicesSysNames":
            return dbus.Array(list(DEV), signature="s")
        raise dbus.exceptions.DBusException("no such property")
    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return {"devicesSysNames": dbus.Array(list(DEV), signature="s")}
    @dbus.service.signal("org.kde.KWin.InputDeviceManager", signature="s")
    def deviceAdded(self, name): pass

dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.rebreeze.FakeInput", bus)
Manager(bus, "/org/kde/KWin/InputDevice")
devs = [Device(bus, n) for n in DEV]
LOG.write(f"READY {len(DEV)}\n")
GLib.MainLoop().run()
