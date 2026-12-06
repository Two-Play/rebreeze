#!/usr/bin/env python3
"""Compares what tests/walk.qml changed with what KDE's modules can change.

    walk-compare.py OUT[,OUT…] [settable.json]

OUT is the folder of a run (REBREEZE_TEST_OUT; several, comma-separated,
are taken together, e.g. the walk and tests/targeted.qml): config.before,
config.after, session.log, sysbus.log, blocked.log (programs that were
called but not run), app.log (the ARGS lines: what pages handed to the
system helper; the PROOF lines: a setting tests/targeted.qml set through
its control and read back) and helper.log (properties set on the stand-in input
devices, "SET device property value"). Reads the settings of KDE's modules
from their schemas (/usr/share/config.kcfg) and, if given, the settings
their own interface sets (settable.json, module → names). Where KDE's name
differs from what this app writes, walk-aliases.json says what to look
for. Prints every KDE setting that the walk reached (a key written, a
file changed, a property set or a method called), the names that are no
setting, and every one it did not reach.

SPDX-License-Identifier: GPL-2.0-or-later
"""
import glob
import os
import re
import sys
import json
import xml.etree.ElementTree as ET


def json_load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)

OUTS = sys.argv[1].split(",")
SETTABLE = sys.argv[2] if len(sys.argv) > 2 else None


def read_ini(path):
    """KConfig file → {(group, key): value}; nested groups joined with /"""
    out = {}
    group = ""
    try:
        text = open(path, encoding="utf-8", errors="ignore").read()
    except OSError:
        return out
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("["):
            group = "/".join(re.findall(r"\[([^\]]*)\]", line))
            continue
        if "=" in line:
            k, v = line.split("=", 1)
            k = re.sub(r"\[\$[a-z]+\]$", "", k.strip())
            out[(group, k)] = v.strip()
    return out


def snapshot(root):
    snap = {}
    for p in glob.glob(root + "/**/*", recursive=True):
        if os.path.isfile(p):
            rel = os.path.relpath(p, root)
            for (g, k), v in read_ini(p).items():
                snap[(rel, g, k)] = v
    return snap


written = set()
for OUT in OUTS:
    before = snapshot(OUT + "/config.before")
    after = snapshot(OUT + "/config.after")
    written |= {k for k in set(before) | set(after) if before.get(k) != after.get(k)}
written_keys = {k.lower() for (_, _, k) in written}
written_full = {(f.lower(), g.lower(), k.lower()) for (f, g, k) in written}


def file_bytes(root):
    out = {}
    for p in glob.glob(root + "/**/*", recursive=True):
        if os.path.isfile(p):
            out[os.path.relpath(p, root)] = open(p, "rb").read()
    return out


changed_files = set()
for OUT in OUTS:
    fb, fa = file_bytes(OUT + "/config.before"), file_bytes(OUT + "/config.after")
    changed_files |= {f.lower() for f in set(fb) | set(fa) if fb.get(f) != fa.get(f)}


def calls(log):
    """method calls of a dbus-monitor log: member names and property names set"""
    names = set()
    try:
        lines = open(log, encoding="utf-8", errors="ignore").read().splitlines()
    except OSError:
        return names
    for i, l in enumerate(lines):
        m = re.search(r"method call .*member=(\w+)", l)
        if not m:
            continue
        member = m.group(1)
        names.add(member.lower())
        if member == "Set":
            # interface, property name, value follow as string lines
            strs = [re.search(r'string "([^"]*)"', x) for x in lines[i + 1:i + 4]]
            strs = [s.group(1) for s in strs if s]
            if len(strs) >= 2:
                names.add(strs[1].lower())
        if member in ("setShortcut", "setShortcutKeys", "setForeignShortcutKeys"):
            names.add("shortcut")
        if member == "performAction":
            # KAuth: the helper action comes first
            a = re.search(r'string "([^"]*)"', lines[i + 1]) if i + 1 < len(lines) else None
            if a:
                names.add(a.group(1).lower())
    return names


session, system = set(), set()
for OUT in OUTS:
    session |= calls(OUT + "/session.log")
    system |= calls(OUT + "/sysbus.log")
bus = session | system
# programs called (and not run) in the cut-off session
for OUT in OUTS:
    try:
        for l in open(OUT + "/blocked.log", encoding="utf-8", errors="ignore"):
            if l.split():
                bus.add(l.split()[0].lower())
    except OSError:
        pass
# what pages handed to the system helper (walk.qml: "ARGS page json"): the
# key names in it, e.g. Autologin/Relogin → relogin
for OUT in OUTS:
    try:
        for l in open(OUT + "/app.log", encoding="utf-8", errors="ignore"):
            m = re.search(r"ARGS (\S+) (.*)$", l)
            if m:
                for w in re.findall(r"[A-Za-z][A-Za-z0-9_]*", m.group(2).replace("\\n", " ")):
                    bus.add(w.lower())
            m = re.search(r"PROOF (.*)$", l)
            if m:
                bus.add("proof:" + m.group(1).strip().lower())
    except OSError:
        pass
# properties set on the stand-in input devices
for OUT in OUTS:
    try:
        for l in open(OUT + "/helper.log", encoding="utf-8", errors="ignore"):
            w = l.split()
            if len(w) >= 3 and w[0] == "SET":
                bus.add(w[2].lower())
    except OSError:
        pass

HERE = os.path.dirname(os.path.abspath(__file__))
ALIASES = {k.lower(): v for k, v in json_load(os.path.join(HERE, "walk-aliases.json")).items() if k != "_"}


def evidence(token):
    """one alias: 'file|group|key' with * as wildcard, a changed file, a key or a bus name"""
    t = token.lower()
    if "|" in t:
        f, g, k = t.split("|")
        def m(pat, v):
            return pat == "*" or pat == v or (pat.endswith("*") and v.startswith(pat[:-1]))
        return any(m(f, a) and m(g, b) and m(k, c) for (a, b, c) in written_full)
    if "/" in t or t.endswith(".conf"):
        return t in changed_files
    return t in written_keys or t in bus


def aliased(name):
    """True/False when walk-aliases.json knows the name, a reason string when it is no setting"""
    a = ALIASES.get(name.lower())
    if a is None:
        return None
    if isinstance(a, str):
        return a
    return any(evidence(x) for x in a)

# ---- KDE's settings -----------------------------------------------------
kde = []  # (module or schema, setting, (file, group, key) or None)
# the schemas of settings modules (not of apps such as KMail or Dolphin)
MODULE_SCHEMAS = """baloosettings bluedevilglobalsettings colorssettings cursorthemesettings desktopthemesettings discoversettings-kcm
feedbacksettings fontssettings freespacenotifier gamecontrolleremulationsettings iconssettingsbase kactivitymanagerd_plugins_settings
kcmaccessibilitybell kcmaccessibilitycolorblindnesscorrection kcmaccessibilityinvert kcmaccessibilitykeyboard kcmaccessibilitymouse
kcmaccessibilityscreenreader kcmaccessibilityshakecursor kcmaccessibilityzoommagnifier keyboardmiscsettings keyboardsettings
krdpserversettings krunnersettingsbase kscreenlockersettings kwalletsettings kwindecorationsettings landingpage_kdeglobalssettings
launchfeedbacksettings libkcddb5 lookandfeelsettings nightlightsettings nighttimesettings notifications_badgesettings
notifications_behaviorsettings notifications_donotdisturbsettings notificationsettings notifications_jobsettings plasmakeyboardsettings
plasmapa plasma-renderersettings smserversettings soundthemesettings splashscreensettings stylesettings virtualdesktopssettings
workspaceoptions_kdeglobalssettings workspaceoptions_kwinsettings workspaceoptions_plasmasettings audiocd_flac_encoder
audiocd_lame_encoder audiocd_opus_encoder audiocd_vorbis_encoder regionandlangsettingsbase klassy-decoration breeze-decoration""".split()
kcfgkey = {}
for f in sorted(glob.glob("/usr/share/config.kcfg/*.kcfg")):
    if os.path.basename(f)[:-5] not in MODULE_SCHEMAS:
        continue
    try:
        root = ET.parse(f).getroot()
    except ET.ParseError:
        continue
    kf = next((e for e in root.iter() if e.tag.endswith("kcfgfile")), None)
    if kf is None or kf.get("arg") == "true" or not kf.get("name"):
        continue
    for grp in root.iter():
        if not grp.tag.endswith("group"):
            continue
        for e in grp:
            if e.tag.endswith("entry"):
                key = e.get("key") or e.get("name")
                if e.get("name"):
                    kcfgkey.setdefault(e.get("name").lower(), set()).add(key.lower() if key else "")
                if key and "$(" not in key and "$(" not in (grp.get("name") or ""):
                    kde.append((os.path.basename(f), key, (kf.get("name"), grp.get("name") or "", key)))

reached, missed, nosetting = [], [], []


def sort(label, hit, alias):
    if isinstance(alias, str):
        nosetting.append(f"{label} ({alias})")
    elif hit or alias:
        reached.append(label)
    else:
        missed.append(label)


for mod, key, (file, group, k) in kde:
    hit = (file.lower(), group.lower(), k.lower()) in written_full or k.lower() in written_keys or k.lower() in bus
    sort(f"{mod}: [{file}] {group}/{k}", hit, aliased(f"{mod}/{k}"))

if SETTABLE:
    for mod, names in json_load(SETTABLE).items():
        for n in names:
            names_ = {n.lower()} | kcfgkey.get(n.lower(), set())
            hit = any(x in written_keys or x in bus for x in names_ if x)
            sort(f"{mod}: {n}", hit, aliased(f"{mod}/{n}"))

print(f"written keys: {len(written)}, files changed: {len(changed_files)}, bus calls: {len(session)} session / {len(system)} system names")
print(f"KDE settings reached: {len(reached)}, not reached: {len(missed)}, no setting: {len(nosetting)}")
for m in nosetting:
    print("NO SETTING", m)
for m in missed:
    print("NOT", m)
