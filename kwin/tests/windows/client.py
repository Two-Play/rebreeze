#!/usr/bin/env python3
"""The helper of kwin/tests/windows/run.sh: test windows, made-up pointer
and keyboard input for the nested KWin, and screenshots of it. It only ever
talks to the compositor and the session bus of the test session
(WAYLAND_DISPLAY in XDG_RUNTIME_DIR, DBUS_SESSION_BUS_ADDRESS) and needs
nothing but Python (and python3-dbus for the screenshots): it speaks the
Wayland wire protocol itself.

    client.py window <title> <#rrggbb> <width> <height> [app id]
        a plain window in one colour, decorated by KWin (xdg-decoration)
    client.py panel <#rrggbb> <height>
        a panel along the bottom edge that keeps its strip free
        (wlr-layer-shell, exclusive zone): what a task bar is to KWin
    client.py input
        reads lines from standard input and sends them to KWin
        (org_kde_kwin_fake_input):
          move <x> <y>          the pointer to a place (logical pixels)
          button <code> <0|1>   a mouse button (272 = left) up or down
          key <code> <0|1>      a key (Linux key code) up or down
          wait <ms>
        and answers every line with "ok" once KWin has it
    client.py shot <file.png>
        a screenshot of all screens (org.kde.KWin.ScreenShot2)
    client.py pixel <file.png> <x> <y>
        "r g b" of one pixel of a screenshot made by "shot"
    client.py count <file.png> <x> <y> <w> <h> <#rrggbb> [tolerance]
        how many pixels of an area have about that colour
    client.py find <file.png> <#rrggbb> [tolerance]
        "x y w h" of the box around all pixels of about that colour

SPDX-License-Identifier: GPL-2.0-or-later
"""
import mmap
import os
import socket
import struct
import sys
import time
import zlib


class Wayland:
    """Just enough of a Wayland client: requests out, events in."""

    def __init__(self):
        path = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
        if not path.startswith("/"):
            path = os.path.join(os.environ["XDG_RUNTIME_DIR"], path)
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(path)
        self.next_id = 2
        self.buffer = b""
        self.handlers = {}      # object id -> function(opcode, payload)
        self.globals = {}       # interface -> (name, version)
        self.registry = self.new_id()
        self.handlers[1] = self._display_event
        self.handlers[self.registry] = self._registry_event
        self.send(1, 1, struct.pack("<I", self.registry))   # wl_display.get_registry
        self.roundtrip()

    def new_id(self):
        self.next_id += 1
        return self.next_id - 1

    @staticmethod
    def string(text):
        data = text.encode() + b"\0"
        return struct.pack("<I", len(data)) + data + b"\0" * (-len(data) % 4)

    def send(self, obj, opcode, payload=b"", fds=()):
        message = struct.pack("<IHH", obj, opcode, 8 + len(payload)) + payload
        if fds:
            socket.send_fds(self.sock, [message], list(fds))
        else:
            self.sock.sendall(message)

    def bind(self, interface, version):
        name, offered = self.globals[interface]
        obj = self.new_id()
        self.send(self.registry, 0, struct.pack("<I", name) + self.string(interface)
                  + struct.pack("<II", min(version, offered), obj))
        return obj

    def _display_event(self, opcode, payload):
        if opcode == 0:     # error
            obj, code, length = struct.unpack_from("<III", payload)
            text = payload[12:12 + length - 1].decode(errors="replace")
            sys.exit(f"Wayland error on object {obj}: {code} {text}")

    def _registry_event(self, opcode, payload):
        if opcode == 0:     # global
            name, length = struct.unpack_from("<II", payload)
            interface = payload[8:8 + length - 1].decode()
            version, = struct.unpack_from("<I", payload, 8 + length + (-length % 4))
            self.globals[interface] = (name, version)

    def dispatch(self, timeout=None):
        """Read what is there (waiting up to timeout) and handle whole messages."""
        self.sock.settimeout(timeout)
        try:
            data = self.sock.recv(65536)
        except (socket.timeout, BlockingIOError):
            return True
        if not data:
            return False
        self.buffer += data
        while len(self.buffer) >= 8:
            obj, opcode, size = struct.unpack_from("<IHH", self.buffer)
            if len(self.buffer) < size:
                break
            payload = self.buffer[8:size]
            self.buffer = self.buffer[size:]
            handler = self.handlers.get(obj)
            if handler:
                handler(opcode, payload)
        return True

    def roundtrip(self):
        callback = self.new_id()
        done = []
        self.handlers[callback] = lambda opcode, payload: done.append(1)
        self.send(1, 0, struct.pack("<I", callback))        # wl_display.sync
        while not done:
            if not self.dispatch(5):
                sys.exit("the compositor closed the connection")
        del self.handlers[callback]


def window(title, colour, width, height, app_id):
    w = Wayland()
    for needed in ("wl_compositor", "wl_shm", "xdg_wm_base"):
        if needed not in w.globals:
            sys.exit(f"the compositor does not offer {needed}")
    compositor = w.bind("wl_compositor", 4)
    shm = w.bind("wl_shm", 1)
    wm_base = w.bind("xdg_wm_base", 2)
    w.handlers[wm_base] = lambda opcode, payload: w.send(wm_base, 3, payload) if opcode == 0 else None  # ping -> pong

    surface = w.new_id()
    w.send(compositor, 0, struct.pack("<I", surface))                   # create_surface
    xdg_surface = w.new_id()
    w.send(wm_base, 2, struct.pack("<II", xdg_surface, surface))        # get_xdg_surface
    toplevel = w.new_id()
    w.send(xdg_surface, 1, struct.pack("<I", toplevel))                 # get_toplevel
    w.send(toplevel, 2, w.string(title))                                # set_title
    w.send(toplevel, 3, w.string(app_id))                               # set_app_id
    w.send(toplevel, 8, struct.pack("<ii", 160, 120))                   # set_min_size
    if "zxdg_decoration_manager_v1" in w.globals:
        manager = w.bind("zxdg_decoration_manager_v1", 1)
        decoration = w.new_id()
        w.send(manager, 1, struct.pack("<II", decoration, toplevel))    # get_toplevel_decoration
        w.send(decoration, 1, struct.pack("<I", 2))                     # set_mode(server_side)

    rgb = bytes.fromhex(colour.lstrip("#"))
    pixel = bytes((rgb[2], rgb[1], rgb[0], 255))                        # XRGB8888, little endian
    state = {"size": (width, height), "pending": (0, 0), "closed": False, "old": []}

    def draw():
        wd, ht = state["size"]
        size = wd * ht * 4
        fd = os.memfd_create("rebreeze-test-window")
        os.ftruncate(fd, size)
        with mmap.mmap(fd, size) as m:
            m[:] = pixel * (wd * ht)
        pool, buffer = w.new_id(), w.new_id()
        w.send(shm, 0, struct.pack("<I", pool) + struct.pack("<i", size), fds=[fd])   # create_pool
        os.close(fd)
        w.send(pool, 0, struct.pack("<Iiiiii", buffer, 0, wd, ht, wd * 4, 1))       # create_buffer, XRGB8888
        w.send(pool, 1)                                                              # destroy (the buffer keeps it)
        w.send(surface, 1, struct.pack("<Iii", buffer, 0, 0))                       # attach
        w.send(surface, 2, struct.pack("<iiii", 0, 0, wd, ht))                      # damage
        w.send(surface, 6)                                                           # commit
        state["old"].append(buffer)
        while len(state["old"]) > 2:
            w.send(state["old"].pop(0), 0)                                           # wl_buffer.destroy

    def toplevel_event(opcode, payload):
        if opcode == 0:     # configure(width, height, states)
            state["pending"] = struct.unpack_from("<ii", payload)
        elif opcode == 1:   # close
            state["closed"] = True

    def surface_event(opcode, payload):
        if opcode == 0:     # configure(serial)
            pw, ph = state["pending"]
            if pw > 0 and ph > 0:
                state["size"] = (pw, ph)
            w.send(xdg_surface, 4, payload[:4])                                      # ack_configure
            draw()

    w.handlers[toplevel] = toplevel_event
    w.handlers[xdg_surface] = surface_event
    w.send(surface, 6)                                                               # commit: ask for the first configure
    while not state["closed"]:
        if not w.dispatch(None):
            break


def panel(colour, height):
    w = Wayland()
    for needed in ("wl_compositor", "wl_shm", "zwlr_layer_shell_v1"):
        if needed not in w.globals:
            sys.exit(f"the compositor does not offer {needed}")
    compositor = w.bind("wl_compositor", 4)
    shm = w.bind("wl_shm", 1)
    shell = w.bind("zwlr_layer_shell_v1", 1)
    surface = w.new_id()
    w.send(compositor, 0, struct.pack("<I", surface))                                # create_surface
    layer = w.new_id()
    # get_layer_surface(id, surface, no output, layer "top", namespace)
    w.send(shell, 0, struct.pack("<IIII", layer, surface, 0, 2) + w.string("rebreeze-test-panel"))
    w.send(layer, 0, struct.pack("<II", 0, height))                                  # set_size: full width
    w.send(layer, 1, struct.pack("<I", 2 | 4 | 8))                                   # set_anchor: bottom, left, right
    w.send(layer, 2, struct.pack("<i", height))                                      # set_exclusive_zone
    rgb = bytes.fromhex(colour.lstrip("#"))
    pixel = bytes((rgb[2], rgb[1], rgb[0], 255))
    state = {"closed": False}

    def layer_event(opcode, payload):
        if opcode == 0:     # configure(serial, width, height)
            serial, wd, ht = struct.unpack_from("<III", payload)
            w.send(layer, 6, struct.pack("<I", serial))                              # ack_configure
            size = wd * ht * 4
            fd = os.memfd_create("rebreeze-test-panel")
            os.ftruncate(fd, size)
            with mmap.mmap(fd, size) as m:
                m[:] = pixel * (wd * ht)
            pool, buffer = w.new_id(), w.new_id()
            w.send(shm, 0, struct.pack("<I", pool) + struct.pack("<i", size), fds=[fd])
            os.close(fd)
            w.send(pool, 0, struct.pack("<Iiiiii", buffer, 0, wd, ht, wd * 4, 1))
            w.send(pool, 1)
            w.send(surface, 1, struct.pack("<Iii", buffer, 0, 0))
            w.send(surface, 2, struct.pack("<iiii", 0, 0, wd, ht))
            w.send(surface, 6)
        elif opcode == 1:   # closed
            state["closed"] = True

    w.handlers[layer] = layer_event
    w.send(surface, 6)
    while not state["closed"]:
        if not w.dispatch(None):
            break


def fake_input():
    w = Wayland()
    if "org_kde_kwin_fake_input" not in w.globals:
        sys.exit("the compositor does not offer org_kde_kwin_fake_input")
    fake = w.bind("org_kde_kwin_fake_input", 4)
    w.send(fake, 0, w.string("rebreeze window tests") + w.string("tests in a nested session"))   # authenticate
    w.roundtrip()
    print("ready", flush=True)
    fixed = lambda v: struct.pack("<i", int(round(float(v) * 256)))
    for line in sys.stdin:
        part = line.split()
        if not part:
            continue
        if part[0] == "move" and len(part) == 3:
            w.send(fake, 9, fixed(part[1]) + fixed(part[2]))                 # pointer_motion_absolute
        elif part[0] == "button" and len(part) == 3:
            w.send(fake, 2, struct.pack("<II", int(part[1]), int(part[2])))  # button
        elif part[0] == "key" and len(part) == 3:
            w.send(fake, 10, struct.pack("<II", int(part[1]), int(part[2]))) # keyboard_key
        elif part[0] == "wait" and len(part) == 2:
            w.roundtrip()
            time.sleep(float(part[1]) / 1000)
        else:
            print(f"input: not understood: {line.strip()}", file=sys.stderr)
        w.roundtrip()
        print("ok", flush=True)     # one answer per line: the caller can wait for it
    w.roundtrip()


def write_png(path, width, height, rgb):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    stride = width * 3
    rows = b"".join(b"\0" + rgb[y * stride:(y + 1) * stride] for y in range(height))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))


def read_png(path):
    """Only the pictures write_png makes: 8 bit RGB, no filter."""
    data = open(path, "rb").read()
    pos, idat, width, height = 8, b"", 0, 0
    while pos < len(data):
        length, kind = struct.unpack_from(">I4s", data, pos)
        body = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            width, height = struct.unpack_from(">II", body)
        elif kind == b"IDAT":
            idat += body
        pos += 12 + length
    raw = zlib.decompress(idat)
    stride = width * 3 + 1
    return width, height, [raw[y * stride + 1:(y + 1) * stride] for y in range(height)]


def shot(path):
    import dbus
    bus = dbus.SessionBus()
    screenshot = dbus.Interface(bus.get_object("org.kde.KWin.ScreenShot2", "/org/kde/KWin/ScreenShot2"),
                                "org.kde.KWin.ScreenShot2")
    read_end, write_end = os.pipe()
    info = screenshot.CaptureWorkspace({"native-resolution": dbus.Boolean(True)}, dbus.types.UnixFd(write_end), timeout=20)
    os.close(write_end)
    width, height, stride, fmt = int(info["width"]), int(info["height"]), int(info["stride"]), int(info["format"])
    data = bytearray()
    while True:
        part = os.read(read_end, 1 << 20)
        if not part:
            break
        data += part
    os.close(read_end)
    if width <= 0 or height <= 0 or len(data) < stride * height:
        sys.exit(f"screenshot failed: {len(data)} bytes for {width}x{height}")
    if stride != width * 4:
        data = bytearray(b"".join(data[y * stride:y * stride + width * 4] for y in range(height)))
    rgb = bytearray(width * height * 3)
    # QImage formats: 4-6 are (A)RGB32, in memory B G R A; 17-19 are RGB(A/X)8888
    first, last = (2, 0) if fmt in (4, 5, 6) else (0, 2)
    rgb[0::3] = data[first:width * height * 4:4]
    rgb[1::3] = data[1:width * height * 4:4]
    rgb[2::3] = data[last:width * height * 4:4]
    write_png(path, width, height, bytes(rgb))


def main(argv):
    if len(argv) >= 6 and argv[1] == "window":
        window(argv[2], argv[3], int(argv[4]), int(argv[5]), argv[6] if len(argv) > 6 else "org.rebreeze.testwindow")
    elif len(argv) == 4 and argv[1] == "panel":
        panel(argv[2], int(argv[3]))
    elif len(argv) >= 4 and argv[1] == "find":
        width, height, rows = read_png(argv[2])
        want = bytes.fromhex(argv[3].lstrip("#"))
        tolerance = int(argv[4]) if len(argv) > 4 else 12
        box = None
        for y, row in enumerate(rows):
            for x in range(width):
                i = x * 3
                if (abs(row[i] - want[0]) <= tolerance and abs(row[i + 1] - want[1]) <= tolerance
                        and abs(row[i + 2] - want[2]) <= tolerance):
                    box = (x, y, x, y) if box is None else (min(box[0], x), min(box[1], y), max(box[2], x), max(box[3], y))
        if box is None:
            sys.exit(1)
        print(box[0], box[1], box[2] - box[0] + 1, box[3] - box[1] + 1)
    elif len(argv) == 2 and argv[1] == "input":
        fake_input()
    elif len(argv) == 3 and argv[1] == "shot":
        shot(argv[2])
    elif len(argv) == 5 and argv[1] == "pixel":
        width, height, rows = read_png(argv[2])
        x, y = int(argv[3]), int(argv[4])
        if not (0 <= x < width and 0 <= y < height):
            sys.exit(1)
        print(*rows[y][x * 3:x * 3 + 3])
    elif len(argv) >= 8 and argv[1] == "count":
        width, height, rows = read_png(argv[2])
        x, y, w, h = (int(v) for v in argv[3:7])
        want = bytes.fromhex(argv[7].lstrip("#"))
        tolerance = int(argv[8]) if len(argv) > 8 else 24
        n = 0
        for row in rows[max(0, y):min(height, y + h)]:
            part = row[max(0, x) * 3:min(width, x + w) * 3]
            for i in range(0, len(part), 3):
                if (abs(part[i] - want[0]) <= tolerance and abs(part[i + 1] - want[1]) <= tolerance
                        and abs(part[i + 2] - want[2]) <= tolerance):
                    n += 1
        print(n)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    try:
        main(sys.argv)
    except (BrokenPipeError, ConnectionResetError, KeyboardInterrupt):
        pass
