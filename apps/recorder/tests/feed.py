#!/usr/bin/python3 -I
# The test microphone's sound: 16 kHz mono 16-bit to stdout, in real time,
# for pw-cat into the virtual source of the test session. What it plays is
# read from a control file every 20 ms: "tone" (a 330 Hz tone with a slow
# swell, like a voice) or "silence".
#
#   feed.py <control file> | pw-cat --playback --target test-mic --raw …
#
# SPDX-License-Identifier: GPL-2.0-or-later
import math, os, struct, sys, time

control = sys.argv[1]
rate, chunk = 16000, 320          # 20 ms
out = sys.stdout.buffer
n = 0
start = time.monotonic()
mode = "tone"
while True:
    try:
        with open(control) as f:
            mode = f.read().strip() or mode
    except OSError:
        pass
    if mode == "quit":
        break
    if mode == "tone":
        samples = []
        for i in range(chunk):
            t = (n + i) / rate
            amp = 0.35 + 0.25 * math.sin(2 * math.pi * 0.7 * t)
            samples.append(int(32767 * amp * math.sin(2 * math.pi * 330 * t)))
        data = struct.pack("<%dh" % chunk, *samples)
    else:
        data = bytes(chunk * 2)
    try:
        out.write(data)
        out.flush()
    except BrokenPipeError:
        break
    n += chunk
    # stay at most 60 ms ahead of the clock
    ahead = n / rate - (time.monotonic() - start)
    if ahead > 0.06:
        time.sleep(ahead - 0.06)
