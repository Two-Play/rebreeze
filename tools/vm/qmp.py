#!/usr/bin/env python3
"""Talk to the trial VM through QEMU's QMP socket (tools/vm/vm.sh uses this).

  qmp.py <socket> shot <file.png>        a picture of the guest's screen
  qmp.py <socket> size                   the guest's resolution
  qmp.py <socket> move <x> <y>           pointer to a pixel of the screen
  qmp.py <socket> click <x> <y> [left|right|middle] [count]
  qmp.py <socket> press <x> <y>          button down, kept down (for the pressed look)
  qmp.py <socket> release                button up
  qmp.py <socket> wheel <x> <y> <steps>  wheel, negative is down
  qmp.py <socket> key <combo> [...]      e.g. ret, spc, meta_l, ctrl-alt-t, alt-f4
  qmp.py <socket> type <text>            types the text (US layout)
  qmp.py <socket> quit                   asks the guest to power off (ACPI)
  qmp.py <socket> raw '<json command>'

Coordinates are pixels of the picture "shot" gives. Needs the usb-tablet
device vm.sh adds (absolute pointer).
"""
import json
import os
import socket
import struct
import sys
import tempfile
import time

KEYS = {
    " ": "spc", "\n": "ret", "\t": "tab", "-": "minus", "=": "equal", ",": "comma",
    ".": "dot", "/": "slash", ";": "semicolon", "'": "apostrophe", "[": "bracket_left",
    "]": "bracket_right", "\\": "backslash", "`": "grave_accent",
}
SHIFTED = {
    "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8",
    "(": "9", ")": "0", "_": "minus", "+": "equal", "<": "comma", ">": "dot",
    "?": "slash", ":": "semicolon", '"': "apostrophe", "{": "bracket_left",
    "}": "bracket_right", "|": "backslash", "~": "grave_accent",
}


class Qmp:
    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.connect(path)
        self.file = self.sock.makefile("rw")
        self.file.readline()  # greeting
        self.cmd("qmp_capabilities")

    def cmd(self, name, **args):
        msg = {"execute": name}
        if args:
            msg["arguments"] = args
        self.file.write(json.dumps(msg) + "\n")
        self.file.flush()
        while True:
            line = self.file.readline()
            if not line:
                raise SystemExit("QMP: connection closed")
            answer = json.loads(line)
            if "event" in answer:
                continue
            if "error" in answer:
                raise SystemExit("QMP: " + answer["error"].get("desc", str(answer)))
            return answer.get("return")

    def shot(self, path):
        self.cmd("screendump", filename=os.path.abspath(path), format="png")

    def size(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "s.png")
            self.shot(path)
            with open(path, "rb") as f:
                head = f.read(24)
        return struct.unpack(">II", head[16:24])

    def events(self, *events):
        self.cmd("input-send-event", events=list(events))

    def move(self, x, y):
        w, h = self.size()
        self.events(
            {"type": "abs", "data": {"axis": "x", "value": int(x * 32767 / max(w - 1, 1))}},
            {"type": "abs", "data": {"axis": "y", "value": int(y * 32767 / max(h - 1, 1))}},
        )
        time.sleep(0.15)

    def button(self, name, down):
        self.events({"type": "btn", "data": {"down": down, "button": name}})
        time.sleep(0.06)

    def key(self, combo):
        keys = [{"type": "qcode", "data": k} for k in combo.split("-")] if combo != "minus" else [
            {"type": "qcode", "data": "minus"}]
        self.cmd("send-key", keys=keys, **{"hold-time": 60})
        time.sleep(0.12)

    def type(self, text):
        for ch in text:
            if ch in KEYS:
                self.key(KEYS[ch])
            elif ch in SHIFTED:
                self.key("shift-" + SHIFTED[ch])
            elif ch.isupper():
                self.key("shift-" + ch.lower())
            elif ch.isalnum() and ch.isascii():
                self.key(ch)
            else:
                raise SystemExit("cannot type %r" % ch)


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 1
    q = Qmp(argv[1])
    what, args = argv[2], argv[3:]
    if what == "shot":
        q.shot(args[0])
    elif what == "size":
        print("%d %d" % q.size())
    elif what == "move":
        q.move(float(args[0]), float(args[1]))
    elif what == "click":
        name = args[2] if len(args) > 2 else "left"
        q.move(float(args[0]), float(args[1]))
        for _ in range(int(args[3]) if len(args) > 3 else 1):
            q.button(name, True)
            q.button(name, False)
    elif what == "press":
        q.move(float(args[0]), float(args[1]))
        q.button("left", True)
    elif what == "release":
        q.button("left", False)
    elif what == "wheel":
        q.move(float(args[0]), float(args[1]))
        steps = int(args[2])
        for _ in range(abs(steps)):
            name = "wheel-up" if steps > 0 else "wheel-down"
            q.button(name, True)
            q.button(name, False)
    elif what == "key":
        for combo in args:
            q.key(combo)
    elif what == "type":
        q.type(" ".join(args))
    elif what == "quit":
        q.cmd("system_powerdown")
    elif what == "raw":
        print(json.dumps(q.cmd(**{"name": json.loads(args[0])["execute"],
                                  **json.loads(args[0]).get("arguments", {})})))
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
