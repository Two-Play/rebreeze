#!/usr/bin/env python3
"""Drive the VM's serial console (a unix socket of QEMU) from a script.

  serial.py <socket> <step> [<step> ...]

Steps, in order:
  expect:<regex>[@seconds]   wait until the output matches (default 300 s)
  send:<text>                send the text and a newline

Everything the console prints goes to stdout. Used only to get the live
system of the Fedora image to a point where SSH works (tools/vm/vm.sh).
"""
import re
import socket
import sys
import time


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 1
    sock = socket.socket(socket.AF_UNIX)
    sock.connect(argv[1])
    seen = ""
    for step in argv[2:]:
        kind, _, rest = step.partition(":")
        if kind == "send":
            sock.sendall(rest.encode() + b"\n")
            continue
        if kind != "expect":
            raise SystemExit("unknown step: " + step)
        pattern, _, secs = rest.rpartition("@") if re.search(r"@\d+$", rest) else (rest, "", "300")
        end = time.time() + int(secs)
        while not re.search(pattern, seen):
            left = end - time.time()
            if left <= 0:
                sys.stdout.write("\n[serial.py] timed out waiting for %s\n" % pattern)
                return 2
            sock.settimeout(left)
            try:
                data = sock.recv(4096)
            except socket.timeout:
                continue
            if not data:
                sys.stdout.write("\n[serial.py] console closed\n")
                return 3
            text = data.decode(errors="replace")
            sys.stdout.write(text)
            sys.stdout.flush()
            seen = (seen + text)[-20000:]
        seen = ""
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
