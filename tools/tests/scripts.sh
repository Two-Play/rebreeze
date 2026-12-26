#!/usr/bin/env bash
# Checks the shell scripts without touching the real system: syntax, the shared
# install helper, the panel scripts (taskbar.sh, startmenu.sh) with stand-ins for
# kquitapp6, pgrep, systemctl, kpackagetool6 … in a private HOME/XDG tree, and
# that the German catalogs of the four newer apps are complete.
#
#   tools/tests/scripts.sh
#
# Nothing is installed or written outside a fresh scratch folder; the scripts
# under test only ever see the stand-ins, never the real kquitapp6/systemctl.
# (No private D-Bus session is started, so the document portal is not involved.)
set -u
REPO=$(cd "$(dirname "$0")/../.." && pwd)
cd "$REPO" || exit 2
TMP=$(mktemp -d)
trap 'rm -rf --one-file-system "$TMP"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# --- 1. syntax of every script -------------------------------------------------
syntax=1
for f in *.sh tools/*.sh tools/tests/*.sh apps/*/tests/*.sh plasmoid/tests/*.sh; do
    [ -f "$f" ] || continue
    bash -n "$f" 2>"$TMP/err" || { syntax=0; echo "  syntax error in $f: $(head -1 "$TMP/err")"; }
done
check "bash -n on all scripts" '[ $syntax = 1 ]'

# --- 2. stand-ins ------------------------------------------------------------------
BIN="$TMP/bin"; LOG="$TMP/calls.log"; mkdir -p "$BIN"; : >"$LOG"
for c in kquitapp6 systemctl kstart kbuildsycoca6 update-desktop-database; do
    printf '#!/bin/sh\necho "%s $*" >>"%s"\n' "$c" "$LOG" >"$BIN/$c"
done
# plasmashell "is running" for the first three pgrep calls, then gone
cat >"$BIN/pgrep" <<STUB
#!/bin/sh
n=\$(cat "$TMP/pgrep.n" 2>/dev/null || echo 0); n=\$((n+1)); echo \$n >"$TMP/pgrep.n"
echo "pgrep \$*" >>"$LOG"
[ \$n -le 3 ]
STUB
printf '#!/bin/sh\n:\n' >"$BIN/sleep"
# kpackagetool6 creates the plasmoid folder like the real one does
cat >"$BIN/kpackagetool6" <<STUB
#!/bin/sh
echo "kpackagetool6 \$*" >>"$LOG"
mkdir -p "\${XDG_DATA_HOME}/plasma/plasmoids/org.kde.rebreeze.tasks/contents/ui/kdetasks"
STUB
printf '#!/bin/sh\necho "cmake $*" >>"%s"\n' "$LOG" >"$BIN/cmake"
printf '#!/bin/sh\necho "toolbox $*" >>"%s"\n' "$LOG" >"$BIN/toolbox"
chmod +x "$BIN"/*

priv_env() {  # fresh private HOME for one run
    export HOME="$TMP/home"; rm -rf --one-file-system "$HOME"; mkdir -p "$HOME"
    export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
           XDG_CACHE_HOME="$HOME/.cache" XDG_STATE_HOME="$HOME/.local/state"
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME"
    rm -f "$TMP/pgrep.n"; : >"$LOG"
}

# --- 3. rebreeze_install: host cmake, else toolbox ----------------------------------
(
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb
    . tools/build.sh
    rebreeze_install /b1
    grep -qx "cmake --install /b1" "$LOG" && ! grep -q toolbox "$LOG"
) && ok "rebreeze_install uses cmake when there is one" || bad "rebreeze_install uses cmake when there is one"
(
    priv_env; mkdir "$TMP/nocmake"; ln -s "$BIN/toolbox" "$TMP/nocmake/toolbox"
    export TOOLBOX=tb
    # a PATH with only the toolbox stand-in: no cmake on it
    keep=$PATH; PATH="$TMP/nocmake"
    . tools/build.sh
    rebreeze_install /b2
    PATH=$keep
    grep -qx "toolbox run -c tb cmake --install /b2" "$LOG"
) && ok "rebreeze_install falls back to the toolbox" || bad "rebreeze_install falls back to the toolbox"
(
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb
    . tools/build.sh
    mkdir -p "$TMP/tb"; echo 'REBREEZE_TEST_HOOKS:BOOL=ON' >"$TMP/tb/CMakeCache.txt"
    ! (rebreeze_install "$TMP/tb") 2>/dev/null && ! grep -q "cmake --install" "$LOG"
) && ok "rebreeze_install refuses a test build (REBREEZE_TEST_HOOKS=ON)" || bad "rebreeze_install refuses a test build (REBREEZE_TEST_HOOKS=ON)"
(
    priv_env
    . tools/build.sh
    [ "$(rebreeze_test_build_dir clock)" = "$(dirname "$(rebreeze_build_dir clock)")/clock-test-build" ]
) && ok "the test build has a folder of its own" || bad "the test build has a folder of its own"
# every app script that installs goes through the shared helper
dups=$(grep -lE 'cmake --install' *.sh | tr '\n' ' ')
check "no app script carries its own copy of the install code (found: ${dups:-none})" '[ -z "$dups" ]'

# --- 4. taskbar.sh / startmenu.sh / datetime.sh: wait for plasmashell, swap, restart ---------------
for pair in "taskbar.sh enable org.kde.plasma.icontasks org.kde.rebreeze.tasks" \
            "taskbar.sh disable org.kde.rebreeze.tasks org.kde.plasma.icontasks" \
            "startmenu.sh enable org.kde.plasma.kickoff org.kde.rebreeze.startmenu" \
            "startmenu.sh disable org.kde.rebreeze.startmenu org.kde.plasma.kickoff" \
            "datetime.sh enable org.kde.plasma.digitalclock org.kde.rebreeze.datetime" \
            "datetime.sh disable org.kde.rebreeze.datetime org.kde.plasma.digitalclock"; do
    set -- $pair; script=$1 action=$2 from=$3 to=$4
    (
        priv_env; export PATH="$BIN:$PATH"
        printf '[Containments][2][Applets][5]\nplugin=%s\n' "$from" >"$XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc"
        bash "./$script" "$action" >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
        grep -qx "plugin=$to" "$XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc" || exit 2
        [ "$(cat "$TMP/pgrep.n")" = 4 ] || exit 3          # waited until plasmashell was gone
        grep -n . "$LOG" | awk -F: '/kquitapp6/{q=$1} /pgrep/{p=$1} /systemctl --user start plasma-plasmashell.service/{s=$1} END{exit !(q&&p&&s&&q<p&&p<s)}' || exit 4
        ls "$XDG_CONFIG_HOME"/plasma-org.kde.plasma.desktop-appletsrc.rebreeze-*.bak >/dev/null || exit 5
    ) && ok "$script $action: quit, wait until gone, swap plugin, restart, backup" || bad "$script $action (step $?)"
done
(
    priv_env; export PATH="$BIN:$PATH"
    printf '[Containments][2][Applets][5]\nplugin=org.kde.plasma.kickoff\n' >"$XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc"
    bash ./taskbar.sh enable >"$TMP/out" 2>&1; rc=$?
    # no icontasks in the panel: nothing to do, plasmashell never touched
    [ $rc = 0 ] && grep -q "nothing to do" "$TMP/out" && ! grep -q kquitapp6 "$LOG"
) && ok "taskbar.sh leaves a panel without a taskbar alone" || bad "taskbar.sh leaves a panel without a taskbar alone"

# --- 5. translations of the newer apps are complete -----------------------------------
for a in clock imageviewer mediaplayer modelviewer; do
    python3 -I tools/check-translations.py $a >"$TMP/miss" 2>/dev/null
    check "German catalog of $a has every i18n string" '[ ! -s "$TMP/miss" ]'
    check "msgfmt -c accepts rebreeze-$a.po" 'msgfmt -c -o /dev/null translations/de/LC_MESSAGES/rebreeze-$a.po 2>/dev/null'
done
# the plasmoids (their catalogs are plasma_applet_org.kde.rebreeze.<name>.po) and the notifications
for a in quicksettings startmenu tasks datetime; do
    python3 -I tools/check-translations.py $a >"$TMP/miss" 2>/dev/null
    check "German catalog of the plasmoid $a has every i18n string" '[ ! -s "$TMP/miss" ]'
    check "msgfmt -c accepts plasma_applet_org.kde.rebreeze.$a.po" 'msgfmt -c -o /dev/null translations/de/LC_MESSAGES/plasma_applet_org.kde.rebreeze.$a.po 2>/dev/null'
done
python3 -I tools/check-translations.py notifications >"$TMP/miss" 2>/dev/null
check "German catalog of notifications has every i18n string" '[ ! -s "$TMP/miss" ]'
(
    priv_env; export PATH="$BIN:$PATH"
    printf '[Containments][2][Applets][5]\nplugin=org.kde.plasma.kickoff\n' >"$XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc"
    bash ./datetime.sh enable >"$TMP/out" 2>&1; rc=$?
    [ $rc = 0 ] && grep -q "nothing to do" "$TMP/out" && ! grep -q kquitapp6 "$LOG"
) && ok "datetime.sh leaves a panel without a clock alone" || bad "datetime.sh leaves a panel without a clock alone"

echo "$pass passed, $fail failed"
[ $fail = 0 ]
