#!/usr/bin/env bash
# Checks the shell scripts without touching the real system: syntax, the shared
# install helper (also: the shared library is built and installed before an
# app and removed with the last one), the panel scripts (taskbar.sh, startmenu.sh) with stand-ins for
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
# --- 3b. the shared library: installed before the app, removed with the last one ---------
# a stand-in cmake that "installs" what a build folder lists (files.txt),
# as the real one does, and writes install_manifest.txt
cat >"$BIN/cmake" <<STUB
#!/bin/sh
echo "cmake \$*" >>"$LOG"
[ "\$1" = --install ] || exit 0
[ -f "\$2/files.txt" ] || exit 0
: >"\$2/install_manifest.txt"
while read -r f; do mkdir -p "\$(dirname "\$f")"; echo x >"\$f"; echo "\$f" >>"\$2/install_manifest.txt"; done <"\$2/files.txt"
STUB
chmod +x "$BIN/cmake"
fake_builds() {  # a library build folder and two app build folders that found it
    P="$HOME/.local"; UI="$TMP/b/ui-build"
    mkdir -p "$UI/lib/cmake/ReBreezeUi" "$TMP/b/clock-build" "$TMP/b/notes-build"
    : >"$UI/CMakeCache.txt"
    printf '%s\n' "$P/lib64/libReBreezeUi.so.1.0.0" "$P/lib64/libReBreezeUi.so.1" "$P/lib64/qml/ReBreeze/Ui/qmldir" \
        "$P/lib64/qml/ReBreeze/Style/qmldir" "$P/lib64/cmake/ReBreezeUi/ReBreezeUiConfig.cmake" \
        "$P/include/ReBreezeUi/glass.h" >"$UI/files.txt"
    for a in clock notes; do
        echo "ReBreezeUi_DIR:PATH=$UI/lib/cmake/ReBreezeUi" >"$TMP/b/$a-build/CMakeCache.txt"
        echo "$P/bin/rebreeze-$a" >"$TMP/b/$a-build/files.txt"
    done
}
(
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb PREFIX="$HOME/.local"
    . tools/build.sh
    rm -rf --one-file-system "$TMP/b"; fake_builds
    mkdir -p "$PREFIX/lib64"; echo keep >"$PREFIX/lib64/libOther.so"
    rebreeze_install "$TMP/b/clock-build" || exit 1
    # the library first, then the app
    [ "$(grep -c -- --install "$LOG")" = 2 ] || exit 2
    sed -n 1p "$LOG" | grep -qx "cmake --install $UI" || exit 3
    sed -n 2p "$LOG" | grep -qx "cmake --install $TMP/b/clock-build" || exit 4
    [ -f "$PREFIX/lib64/libReBreezeUi.so.1" ] && [ -f "$PREFIX/bin/rebreeze-clock" ] || exit 5
    [ -f "$PREFIX/share/rebreeze-ui/users/clock" ] || exit 6
    rebreeze_install "$TMP/b/notes-build" || exit 7
    # the first of two goes: the library stays
    rebreeze_uninstalled clock >"$TMP/out"
    [ -f "$PREFIX/lib64/libReBreezeUi.so.1" ] && [ ! -s "$TMP/out" ] || exit 8
    # the last one goes: the library's files and its own folders go, nothing else
    rebreeze_uninstalled notes >"$TMP/out"
    grep -q "shared library" "$TMP/out" || exit 9
    [ -z "$(find "$PREFIX" -iname '*ReBreeze*' ! -name 'rebreeze-*')" ] || exit 10
    [ ! -e "$PREFIX/share/rebreeze-ui" ] || exit 11
    [ "$(cat "$PREFIX/lib64/libOther.so")" = keep ] && [ -d "$PREFIX/lib64" ] || exit 12
    # the programs are the app scripts' business
    [ -f "$PREFIX/bin/rebreeze-clock" ] || exit 13
) && ok "shared library: installed before the app, kept while used, removed with the last app" || bad "shared library install/remove (step $?)"
(
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb PREFIX="$HOME/.local"
    . tools/build.sh
    rm -rf --one-file-system "$TMP/b"; fake_builds
    mkdir -p "$TMP/outside"; echo mine >"$TMP/outside/file"
    rebreeze_install "$TMP/b/clock-build"
    # a manifest that names files elsewhere: they stay
    printf '%s\n' "$TMP/outside/file" "$PREFIX/../outside2" >>"$PREFIX/share/rebreeze-ui/files"
    rebreeze_uninstalled clock >/dev/null
    [ "$(cat "$TMP/outside/file")" = mine ]
) && ok "shared library: the removal never leaves the prefix" || bad "shared library: the removal never leaves the prefix"
(
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb PREFIX="$HOME/.local"
    . tools/build.sh
    # nothing installed at all: nothing happens, nothing is created
    rebreeze_uninstalled clock >"$TMP/out" && [ ! -s "$TMP/out" ] && [ ! -e "$PREFIX/share/rebreeze-ui" ]
) && ok "shared library: removing an app that never noted it is harmless" || bad "shared library: removing an app that never noted it is harmless"
# an app that uses the library is built after it and pointed at its build folder
(
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb PREFIX="$HOME/.local"
    printf '#!/bin/sh\nexit 0\n' >"$BIN/podman"; chmod +x "$BIN/podman"
    . tools/build.sh
    rebreeze_build apps/clock "$TMP/b2/clock-build" >/dev/null
    ui=$(rebreeze_ui_dir)
    grep -n . "$LOG" | awk -F: -v ui="$ui" '
        /-S .*apps\/common -B/ && index($0, "-B " ui " ") {l=$1}
        /-S .*apps\/clock -B/ && index($0, "-DCMAKE_PREFIX_PATH=" ui " ") {a=$1}
        END{exit !(l&&a&&l<a)}' || exit 1
    # the library's build never gets the test switches, the app's does when asked
    ! grep -- "-S .*apps/common " "$LOG" | grep -q REBREEZE_TEST_HOOKS || exit 2
    : >"$LOG"; rebreeze_test_build apps/clock "$TMP/b2/clock-test-build" >/dev/null
    grep -- "-S .*apps/clock " "$LOG" | grep -q -- "-DREBREEZE_TEST_HOOKS=ON" || exit 3
    ! grep -- "-S .*apps/common " "$LOG" | grep -q REBREEZE_TEST_HOOKS || exit 4
    # the widget style does not use it: no library build
    : >"$LOG"; rebreeze_build apps/widgetstyle "$TMP/b2/widgetstyle-build" >/dev/null
    ! grep -q "apps/common" "$LOG" || exit 5
) && ok "an app is built after the shared library and finds it in its build folder" || bad "building against the shared library (step $?)"
rm -f "$BIN/podman"
# every app that uses the library asks for the package, none reaches into apps/common
users=$(grep -l '^find_package(ReBreezeUi' apps/*/CMakeLists.txt | wc -l)
check "every app asks for the library as a package ($users apps)" '[ "$users" -ge 20 ]'
reach=$(grep -lE '\.\./common|rebreeze_add_ui' apps/*/CMakeLists.txt | grep -v '^apps/common/' | tr '\n' ' ')
check "no app reaches into apps/common (found: ${reach:-none})" '[ -z "$reach" ]'
# every script that installs such an app tells the helper when it is removed
miss=""
for f in *.sh; do
    grep -q 'rebreeze_install' "$f" || continue
    app=$(sed -n 's/^BUILD=\$(rebreeze_build_dir \([a-z]*\)).*/\1/p' "$f")
    grep -q '^find_package(ReBreezeUi' "apps/$app/CMakeLists.txt" 2>/dev/null || continue
    grep -q "rebreeze_uninstalled $app\$" "$f" || miss="$miss $f"
done
check "every app script releases the shared library on uninstall (missing:${miss:- none})" '[ -z "$miss" ]'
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
