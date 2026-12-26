#!/usr/bin/env python3
"""List i18n/i18nc/i18np/i18ncp strings of an app that the German .po lacks
(also i18nd…, where the first argument names the catalog).

Usage: tools/check-translations.py <app> [<app> ...]   (e.g. clock, or a plasmoid: quicksettings)
Reads apps/<app>/{qml,src}, compares with translations/de/LC_MESSAGES/rebreeze-<app>.po.
"windows" is the window management: kwin/rebreeze-snap, kwin/tabbox/rebreeze and
kwin/rebreeze-desktops against rebreeze-windows.po.
Another name without apps/<app> is a plasmoid: plasmoid/org.kde.rebreeze.<name>/contents against
plasma_applet_org.kde.rebreeze.<name>.po; "lockscreen" is the shell package
shell/org.kde.rebreeze.lockscreen/contents against rebreeze-lockscreen.po.
Prints missing entries as ready-to-paste .po stubs; exit 1 if any are missing.
"""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CALL = re.compile(r'\bi18n(d?)(c?p?)\s*\(')   # i18nd…: the first argument is the catalog
STR = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'')

def skip_ws(s, i):
    while i < len(s) and s[i] in ' \t\r\n':
        i += 1
    return i

def read_str(s, i):
    """Read a literal (possibly joined by +/adjacent) at i; return (text, end) or None."""
    parts = []
    while True:
        i = skip_ws(s, i)
        m = STR.match(s, i)
        if not m:
            return (''.join(parts), i) if parts else None
        parts.append(m.group(1) if m.group(1) is not None else m.group(2))
        i = skip_ws(m.end(), 0) if False else skip_ws(s, m.end())
        if i < len(s) and s[i] == '+':
            j = skip_ws(s, i + 1)
            if STR.match(s, j):
                i = j
                continue
        # adjacent literal (C++)
        j = skip_ws(s, i)
        if STR.match(s, j) and j != i:
            i = j
            continue
        return ''.join(parts), i

def unescape(t):
    return (t.replace('\\n', '\n').replace('\\"', '"').replace("\\'", "'")
             .replace('\\\\', '\\'))

def extract(path):
    s = open(path, encoding='utf-8').read()
    out = []
    for m in CALL.finditer(s):
        kind = m.group(2)
        i = m.end()
        if m.group(1):          # i18nd…: the catalog's name comes first
            r = read_str(s, i)
            if r and not r[0].startswith('rebreeze'):
                continue                      # another catalog (KWin's own texts)
            i = s.find(',', i) + 1
            if i == 0:
                continue
        args = []
        need = {'': 1, 'c': 2, 'p': 2, 'cp': 3}[kind]
        for n in range(need):
            r = read_str(s, i)
            if not r:
                break
            args.append(unescape(r[0]))
            i = skip_ws(s, r[1])
            if n < need - 1:
                if i < len(s) and s[i] == ',':
                    i += 1
                else:
                    break
        if len(args) != need:
            continue
        line = s.count('\n', 0, m.start()) + 1
        if kind == '':   out.append((None, args[0], None, line))
        elif kind == 'c': out.append((args[0], args[1], None, line))
        elif kind == 'p': out.append((None, args[0], args[1], line))
        else:            out.append((args[0], args[1], args[2], line))
    return out

def po_keys(path):
    keys, ctx, cur = set(), None, None
    def lit(l): return unescape(''.join(re.findall(r'"((?:[^"\\]|\\.)*)"', l)))
    field, buf = None, {}
    for line in open(path, encoding='utf-8').read().split('\n') + ['']:
        if line.startswith('#~'):
            continue
        m = re.match(r'(msgctxt|msgid|msgid_plural|msgstr(?:\[\d\])?)\s+(".*)', line)
        if m:
            field = m.group(1)
            if field == 'msgctxt' and 'msgid' in buf:
                keys.add((buf.get('msgctxt'), buf['msgid'])); buf = {}
            buf[field] = lit(m.group(2))
        elif line.startswith('"') and field:
            buf[field] = buf.get(field, '') + lit(line)
        elif not line.strip():
            if 'msgid' in buf and buf['msgid'] != '':
                keys.add((buf.get('msgctxt'), buf['msgid']))
            buf, field = {}, None
    return keys

def main():
    missing_total = 0
    for app in sys.argv[1:]:
        po = os.path.join(ROOT, 'translations/de/LC_MESSAGES/rebreeze-%s.po' % app)
        bases = [os.path.join(ROOT, 'apps', app, d) for d in ('qml', 'src')]
        plasmoid = os.path.join(ROOT, 'plasmoid', 'org.kde.rebreeze.%s' % app)
        if not os.path.isdir(os.path.join(ROOT, 'apps', app)) and os.path.isdir(plasmoid):
            po = os.path.join(ROOT, 'translations/de/LC_MESSAGES/plasma_applet_org.kde.rebreeze.%s.po' % app)
            bases = [os.path.join(plasmoid, 'contents')]
        if app == 'windows':
            bases = [os.path.join(ROOT, 'kwin', d) for d in ('rebreeze-snap', 'tabbox/rebreeze', 'rebreeze-desktops')]
        shell = os.path.join(ROOT, 'shell', 'org.kde.rebreeze.%s' % app)
        if not os.path.isdir(os.path.join(ROOT, 'apps', app)) and os.path.isdir(shell):
            bases = [os.path.join(shell, 'contents')]
        have = po_keys(po)
        seen = set()
        for base in bases:
            for dp, _, fs in os.walk(base):
                for f in sorted(fs):
                    if f.endswith(('.qml', '.cpp', '.h')):
                        p = os.path.join(dp, f)
                        for ctx, mid, plur, line in extract(p):
                            if (ctx, mid) in have or (ctx, mid) in seen:
                                continue
                            seen.add((ctx, mid))
                            print('# %s:%d' % (os.path.relpath(p, ROOT), line))
                            if ctx is not None: print('msgctxt %s' % repr(ctx))
                            print('msgid %s' % repr(mid))
                            if plur is not None: print('msgid_plural %s' % repr(plur))
                            print()
        missing_total += len(seen)
        print('# %s: %d missing' % (app, len(seen)), file=sys.stderr)
    sys.exit(1 if missing_total else 0)

main()
