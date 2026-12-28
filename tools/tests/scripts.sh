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
for f in *.sh tools/*.sh tools/tests/*.sh apps/*/tests/*.sh plasmoid/tests/*.sh shell/*/tests/*.sh kwin/tests/*/*.sh kwin/effects/*/tests/*.sh kwin/effects/rebreeze-glass/rebreeze-glass-check; do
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
    # as the app scripts call it: with "set -euo pipefail", nothing installed yet
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb PREFIX="$HOME/.local"
    rm -rf --one-file-system "$TMP/b"; fake_builds
    bash -c 'set -euo pipefail; . tools/build.sh; rebreeze_install "$1"; echo reached' _ "$TMP/b/clock-build" >"$TMP/out" 2>&1 || exit 1
    grep -qx reached "$TMP/out" && [ -f "$PREFIX/bin/rebreeze-clock" ] && [ -s "$PREFIX/share/rebreeze-ui/files" ]
) && ok "shared library: the first installation works under set -e and pipefail" || bad "shared library: the first installation works under set -e and pipefail"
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
miss=""
for po in translations/de/LC_MESSAGES/rebreeze-*.po; do
    name=$(basename "$po" .po); app=${name#rebreeze-}
    for sh in "$app.sh" "${app//-/}.sh"; do
        [ -f "$sh" ] && grep -q "CMakeLists\|rebreeze_build" "$sh" && ! grep -q "$name.mo" "$sh" && miss="$miss $sh"
    done
done
check "every app script removes its translation on uninstall (missing:${miss:- none})" '[ -z "$miss" ]'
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

# --- 4b. glass.sh: the KWin effect is only installed for the KWin it was built for ------
# stand-ins: KWin's version, its effects interface (which effect "is loaded"
# and whether the glass "loads" come from files), the load check, notifications
glass_stubs() {
    printf '#!/bin/sh\necho "kwin $(cat "%s/kwin.version")"\n' "$TMP" >"$BIN/kwin_wayland"
    cat >"$BIN/dbus-send" <<STUB
#!/bin/sh
echo "dbus-send \$*" >>"$LOG"
case "\$*" in
    *isEffectLoaded*rebreezeglass*) echo "   boolean \$(cat "$TMP/glass.loaded")" ;;
    *unloadEffect*) echo "method return" ;;
    *loadEffect*rebreezeglass*) echo "   boolean \$(cat "$TMP/glass.loads")" ;;
    *) echo "   boolean true" ;;
esac
STUB
    printf '#!/bin/sh\necho "python3 $*" >>"%s"\nexit $(cat "%s/python.rc")\n' "$LOG" "$TMP" >"$BIN/python3"
    printf '#!/bin/sh\necho "notify-send $*" >>"%s"\n' "$LOG" >"$BIN/notify-send"
    printf '#!/bin/sh\nexit 0\n' >"$BIN/podman"
    chmod +x "$BIN"/*
    echo 6.8.4 >"$TMP/kwin.version"; echo 0 >"$TMP/python.rc"; echo true >"$TMP/glass.loads"; echo false >"$TMP/glass.loaded"
}
# a build folder as the toolbox would leave it (the stand-in cmake "installs" files.txt)
glass_build() {  # glass_build <KWin version it was built for>
    . tools/build.sh
    GB=$(rebreeze_build_dir glass); P="$HOME/.local"
    mkdir -p "$GB/plugins/kwin/effects/plugins"
    : >"$GB/CMakeCache.txt"; echo "$1" >"$GB/kwin-version"; echo so >"$GB/plugins/kwin/effects/plugins/rebreezeglass.so"
    printf '%s\n' "$P/lib64/plugins/kwin/effects/plugins/rebreezeglass.so" "$P/share/rebreeze-glass/kwin-version" "$P/bin/rebreeze-glass-check" >"$GB/files.txt"
}
kwinrc() { kreadconfig6 --file kwinrc --group "$1" --key "$2" --default "${3:-}"; }
if command -v kreadconfig6 >/dev/null && command -v kwriteconfig6 >/dev/null; then
(
    # the widget style: Qt is told the folder the plugin really went to, also
    # when the cache names none (ECM 6.33), and uninstall takes it from there
    priv_env; export PATH="$BIN:$PATH" TOOLBOX=tb
    printf '#!/bin/sh\nexit 0\n' >"$BIN/podman"; chmod +x "$BIN/podman"
    . tools/build.sh
    WB=$(rebreeze_build_dir widgetstyle); P="$HOME/.local"; SO="$P/lib64/plugins/styles/rebreeze6.so"
    mkdir -p "$WB"; echo "KDE_INSTALL_QTPLUGINDIR:PATH=" >"$WB/CMakeCache.txt"; echo "$SO" >"$WB/files.txt"
    bash ./widgetstyle.sh install >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
    [ -f "$SO" ] || exit 2
    grep -qx "QT_PLUGIN_PATH=$P/lib64/plugins\${QT_PLUGIN_PATH:+:\$QT_PLUGIN_PATH}" "$XDG_CONFIG_HOME/environment.d/rebreeze-widgetstyle.conf" || exit 3
    bash ./widgetstyle.sh uninstall >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 4; }
    [ ! -e "$SO" ] && [ ! -e "$XDG_CONFIG_HOME/environment.d/rebreeze-widgetstyle.conf" ] || exit 5
) && ok "widgetstyle.sh finds the plugin folder when the cache names none" || bad "widgetstyle.sh, plugin folder (step $?)"
(
    priv_env; glass_stubs; export PATH="$BIN:$PATH" TOOLBOX=tb
    glass_build 6.8.3
    ! bash ./glass.sh install >"$TMP/out" 2>&1 || exit 1
    grep -q "built for KWin 6.8.3" "$TMP/out" && grep -q "runs KWin 6.8.4" "$TMP/out" || exit 2
    ! grep -q -- "--install" "$LOG" && [ ! -e "$HOME/.local/lib64" ] || exit 3
) && ok "glass.sh install refuses a plugin built for another KWin version" || bad "glass.sh install, other KWin version (step $?)"
(
    priv_env; glass_stubs; export PATH="$BIN:$PATH" TOOLBOX=tb
    glass_build 6.8.4; echo 1 >"$TMP/python.rc"
    ! bash ./glass.sh install >"$TMP/out" 2>&1 || exit 1
    grep -q "does not load" "$TMP/out" && ! grep -q -- "--install" "$LOG" || exit 2
) && ok "glass.sh install refuses a plugin that does not load against the system's libraries" || bad "glass.sh install, plugin does not load (step $?)"
(
    priv_env; glass_stubs; export PATH="$BIN:$PATH" TOOLBOX=tb
    glass_build 6.8.4
    P="$HOME/.local"; SO="$P/lib64/plugins/kwin/effects/plugins/rebreezeglass.so"
    bash ./glass.sh install >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
    [ -f "$SO" ] && [ "$(cat "$P/share/rebreeze-glass/plugin")" = "$SO" ] || exit 2
    # the stand-in cmake writes an x into every file: put the real ones there
    cp "$GB/kwin-version" "$P/share/rebreeze-glass/kwin-version"
    cp kwin/effects/rebreeze-glass/rebreeze-glass-check "$P/bin/rebreeze-glass-check"
    grep -qx "QT_PLUGIN_PATH=$P/lib64/plugins\${QT_PLUGIN_PATH:+:\$QT_PLUGIN_PATH}" "$XDG_CONFIG_HOME/environment.d/rebreeze-glass.conf" || exit 3
    # installing switches nothing on and talks to no KWin
    [ "$(kwinrc Plugins rebreezeglassEnabled false)" = false ] && ! grep -q dbus-send "$LOG" || exit 4

    # enable: the glass on and KWin's blur off in one step, the old value kept
    kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled --type bool true
    : >"$LOG"; bash ./glass.sh enable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 5; }
    [ "$(kwinrc Plugins rebreezeglassEnabled)" = true ] && [ "$(kwinrc Plugins blurEnabled)" = false ] || exit 6
    [ "$(kwinrc Effect-rebreezeglass PreviousBlurEnabled)" = true ] || exit 7
    grep -n . "$LOG" | awk -F: '/loadEffect string:rebreezeglass/{l=$1} /unloadEffect string:blur/{u=$1} END{exit !(l&&u&&l<u)}' || exit 8
    grep -q "Exec=$P/bin/rebreeze-glass-check" "$XDG_CONFIG_HOME/autostart/rebreeze-glass-check.desktop" || exit 9
    # a second enable does not forget what was there before the first
    bash ./glass.sh enable >/dev/null 2>&1; [ "$(kwinrc Effect-rebreezeglass PreviousBlurEnabled)" = true ] || exit 10
    bash ./glass.sh status >"$TMP/out" 2>&1; grep -q "for KWin 6.8.4" "$TMP/out" && grep -q "switched on (kwinrc): true" "$TMP/out" || exit 11

    # the check at sign-in: loaded, nothing happens; not loaded, KWin's blur and a notice
    echo true >"$TMP/glass.loaded"; : >"$LOG"
    sh "$P/bin/rebreeze-glass-check" 2>/dev/null || exit 12
    ! grep -q "loadEffect" "$LOG" || exit 13
    echo false >"$TMP/glass.loaded"; echo 6.8.5 >"$TMP/kwin.version"; : >"$LOG"
    ! sh "$P/bin/rebreeze-glass-check" 2>"$TMP/out" || exit 14
    grep -q "loadEffect string:blur" "$LOG" && grep -q "notify-send" "$LOG" && grep -q "built for KWin 6.8.4, this is KWin 6.8.5" "$TMP/out" || exit 15
    # after a KWin update: status says so, enable refuses
    bash ./glass.sh status 2>&1 | grep -q "does not fit this KWin" || exit 16
    ! bash ./glass.sh enable >/dev/null 2>&1 || exit 17
    echo 6.8.4 >"$TMP/kwin.version"

    # disable: the glass off, KWin's blur back, in that order
    : >"$LOG"; bash ./glass.sh disable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 18; }
    [ "$(kwinrc Plugins rebreezeglassEnabled)" = false ] && [ "$(kwinrc Plugins blurEnabled)" = true ] || exit 19
    grep -n . "$LOG" | awk -F: '/unloadEffect string:rebreezeglass/{u=$1} /loadEffect string:blur/{l=$1} END{exit !(l&&u&&u<l)}' || exit 20
    [ ! -e "$XDG_CONFIG_HOME/autostart/rebreeze-glass-check.desktop" ] || exit 21
    [ -z "$(kwinrc Effect-rebreezeglass PreviousBlurSaved)" ] || exit 22

    # KWin's blur was off before: it stays off after disable
    kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled --type bool false
    bash ./glass.sh enable >/dev/null 2>&1; : >"$LOG"; bash ./glass.sh disable >/dev/null 2>&1
    [ "$(kwinrc Plugins blurEnabled)" = false ] && ! grep -q "loadEffect string:blur" "$LOG" || exit 23

    # uninstall: its own files go, nothing else
    echo keep >"$P/lib64/plugins/other.so"
    bash ./glass.sh uninstall >/dev/null 2>&1 || exit 24
    [ ! -e "$SO" ] && [ ! -e "$P/share/rebreeze-glass" ] && [ ! -e "$P/bin/rebreeze-glass-check" ] \
        && [ ! -e "$XDG_CONFIG_HOME/environment.d/rebreeze-glass.conf" ] && [ "$(cat "$P/lib64/plugins/other.so")" = keep ] || exit 25
) && ok "glass.sh: install, enable (blur off in the same step), sign-in check, disable (blur back), uninstall" || bad "glass.sh (step $?)"
(
    priv_env; glass_stubs; export PATH="$BIN:$PATH" TOOLBOX=tb
    ! bash ./glass.sh enable >"$TMP/out" 2>&1 && grep -q "not installed" "$TMP/out" && ! grep -q dbus-send "$LOG" \
        && [ "$(kwinrc Plugins rebreezeglassEnabled false)" = false ]
) && ok "glass.sh enable refuses when the effect is not installed" || bad "glass.sh enable refuses when the effect is not installed"
(
    priv_env; glass_stubs; export PATH="$BIN:$PATH"
    # switched off: the sign-in check asks nobody
    sh kwin/effects/rebreeze-glass/rebreeze-glass-check && ! grep -q dbus-send "$LOG"
) && ok "the sign-in check does nothing while the effect is switched off" || bad "the sign-in check does nothing while the effect is switched off"
else
    echo "skip glass.sh (kreadconfig6/kwriteconfig6 not installed)"
fi
rm -f "$BIN/podman" "$BIN/python3" "$BIN/kwin_wayland" "$BIN/dbus-send" "$BIN/notify-send"

# --- 4c. lockscreen.sh: only the two programs get the package, the guard decides ---------
# stand-ins: plasmashell (its version from a file), the greeter (a file that
# knows PLASMA_DEFAULT_SHELL), Plasma's log-out program and its D-Bus file
lock_stubs() {
    printf '#!/bin/sh\necho "plasmashell $(cat "%s/plasma.version")"\n' "$TMP" >"$BIN/plasmashell"
    printf '#!/bin/sh\necho "shell=${PLASMA_DEFAULT_SHELL:-} args=$*" >"%s/logout.ran"\n' "$TMP" >"$BIN/fake-logout"
    chmod +x "$BIN/plasmashell" "$BIN/fake-logout"
    echo 6.8.4 >"$TMP/plasma.version"
    printf '#!/bin/sh\n# PLASMA_DEFAULT_SHELL\n' >"$TMP/greeter"; chmod +x "$TMP/greeter"
    rm -rf --one-file-system "$TMP/sysdata" "$TMP/run"; mkdir -p "$TMP/sysdata/dbus-1/services" "$TMP/run"
    printf '[D-BUS Service]\nName=org.kde.LogoutPrompt\nExec=%s\n' "$BIN/fake-logout" >"$TMP/sysdata/dbus-1/services/org.kde.LogoutPrompt.service"
    export REBREEZE_GREETER="$TMP/greeter" XDG_DATA_DIRS="$TMP/sysdata" XDG_RUNTIME_DIR="$TMP/run"
    rm -f "$TMP/logout.ran"
}
LOCK_ID=org.kde.rebreeze.lockscreen
(
    priv_env; lock_stubs; export PATH="$BIN:$PATH"
    L="$XDG_DATA_HOME/plasma/shells/$LOCK_ID"; G="$XDG_DATA_HOME/rebreeze/lockscreen/guard"
    D="$XDG_CONFIG_HOME/systemd/user/plasma-kwin_wayland.service.d/rebreeze-lockscreen.conf"
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
    [ -f "$L/metadata.json" ] && [ -f "$L/contents/lockscreen/LockScreen.qml" ] && [ -f "$L/contents/logout/Logout.qml" ] && [ ! -e "$L/tests" ] || exit 2
    grep -q "^ExecStartPre=-\"$G\" env\$" "$D" && grep -q '^EnvironmentFile=-%t/rebreeze-lockscreen.env$' "$D" || exit 3
    grep -q "^Exec=\"$G\" logout\$" "$XDG_DATA_HOME/dbus-1/services/org.kde.LogoutPrompt.service" || exit 4
    grep -q "systemctl --user daemon-reload" "$LOG" || exit 5
    # the desktop's own setting is not written: plasmashell keeps its shell and its panels
    [ ! -e "$XDG_CONFIG_HOME/plasmashellrc" ] || exit 6
    [ -f "$XDG_DATA_HOME/locale/de/LC_MESSAGES/rebreeze-lockscreen.mo" ] || exit 7
    "$G" env && grep -qx "PLASMA_DEFAULT_SHELL=$LOCK_ID" "$TMP/run/rebreeze-lockscreen.env" || exit 8
    "$G" logout --windowed && grep -qx "shell=$LOCK_ID args=--windowed" "$TMP/logout.ran" || exit 9
    bash ./lockscreen.sh status >"$TMP/out" 2>&1 && grep -q "installed and switched on" "$TMP/out" && grep -q "the guard agrees" "$TMP/out" || exit 10
) && ok "lockscreen.sh enable: package, drop-in for KWin, D-Bus file, guard; plasmashellrc untouched" || bad "lockscreen.sh enable (step $?)"
(
    priv_env; lock_stubs; export PATH="$BIN:$PATH"
    G="$XDG_DATA_HOME/rebreeze/lockscreen/guard"
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 || exit 1
    # Plasma is updated to another series: new greeter, new version
    echo 6.9.0 >"$TMP/plasma.version"; printf '# newer\n' >>"$TMP/greeter"
    "$G" env; [ -f "$TMP/run/rebreeze-lockscreen.env" ] && [ ! -s "$TMP/run/rebreeze-lockscreen.env" ] || exit 2
    "$G" logout && grep -qx "shell= args=" "$TMP/logout.ran" || exit 3
    # a patch release of the same series keeps it
    echo 6.8.5 >"$TMP/plasma.version"; printf '# patch\n' >>"$TMP/greeter"
    "$G" env; grep -qx "PLASMA_DEFAULT_SHELL=$LOCK_ID" "$TMP/run/rebreeze-lockscreen.env" || exit 4
    # switched off in the settings app
    printf '[LockScreen]\nEnabled=false\n' >"$XDG_CONFIG_HOME/rebreezerc"
    "$G" env; [ ! -s "$TMP/run/rebreeze-lockscreen.env" ] || exit 5
    printf '[LockScreen]\nEnabled=true\n' >"$XDG_CONFIG_HOME/rebreezerc"
    # the package is gone or damaged
    rm "$XDG_DATA_HOME/plasma/shells/$LOCK_ID/contents/lockscreen/LockScreen.qml"
    "$G" env; [ ! -s "$TMP/run/rebreeze-lockscreen.env" ] || exit 6
    "$G" logout && grep -qx "shell= args=" "$TMP/logout.ran" || exit 7
) && ok "the guard hands out the package only for the Plasma series it was tried with, when switched on and complete" || bad "lockscreen guard (step $?)"
(
    priv_env; lock_stubs; export PATH="$BIN:$PATH"
    echo 6.9.0 >"$TMP/plasma.version"
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 && exit 1
    grep -q "Nothing was changed" "$TMP/out" || exit 2
    [ ! -e "$XDG_DATA_HOME/plasma" ] && [ ! -e "$XDG_CONFIG_HOME/systemd" ] && [ ! -e "$XDG_DATA_HOME/dbus-1" ] && [ ! -e "$XDG_DATA_HOME/rebreeze" ] || exit 3
    echo 6.8.4 >"$TMP/plasma.version"
    printf '[Shell]\nShellPackage=org.kde.plasma.mobile\n' >"$XDG_CONFIG_HOME/plasmashellrc"
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 && exit 4
    [ ! -e "$XDG_DATA_HOME/plasma" ] && grep -qx "ShellPackage=org.kde.plasma.mobile" "$XDG_CONFIG_HOME/plasmashellrc" || exit 5
    printf '#!/bin/sh\n' >"$TMP/greeter"       # a greeter that takes its lock screen from elsewhere
    rm "$XDG_CONFIG_HOME/plasmashellrc"
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 && exit 6
    [ ! -e "$XDG_DATA_HOME/plasma" ] || exit 7
) && ok "lockscreen.sh enable refuses another Plasma series, another desktop shell, another kind of greeter" || bad "lockscreen.sh enable refuses (step $?)"
(
    priv_env; lock_stubs; export PATH="$BIN:$PATH"
    printf '[Other]\na=1\n\n[Shell]\nShellPackage=org.kde.plasma.desktop\nx=2\n\n[Last]\nb=3\n' >"$XDG_CONFIG_HOME/plasmashellrc"
    cp "$XDG_CONFIG_HOME/plasmashellrc" "$TMP/rc.before"
    mkdir -p "$XDG_DATA_HOME/rebreeze/backup"; : >"$XDG_DATA_HOME/rebreeze/backup/.complete"     # install.sh's own backup
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
    # written out with its default it would hide the variable: removed, the rest stays
    ! grep -q ShellPackage "$XDG_CONFIG_HOME/plasmashellrc" && grep -qx "x=2" "$XDG_CONFIG_HOME/plasmashellrc" || exit 2
    cmp -s "$TMP/rc.before" "$XDG_DATA_HOME/rebreeze/lockscreen/backup/plasmashellrc" || exit 3
    bash ./lockscreen.sh enable >"$TMP/out" 2>&1 || exit 4          # a second time keeps the first backup
    cmp -s "$TMP/rc.before" "$XDG_DATA_HOME/rebreeze/lockscreen/backup/plasmashellrc" || exit 5
    : >"$LOG"
    bash ./lockscreen.sh disable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 6; }
    cmp -s "$TMP/rc.before" "$XDG_CONFIG_HOME/plasmashellrc" || { diff "$TMP/rc.before" "$XDG_CONFIG_HOME/plasmashellrc"; exit 7; }
    [ ! -e "$XDG_DATA_HOME/plasma/shells/$LOCK_ID" ] && [ ! -e "$XDG_DATA_HOME/rebreeze/lockscreen" ] \
        && [ ! -e "$XDG_CONFIG_HOME/systemd/user/plasma-kwin_wayland.service.d" ] \
        && [ ! -e "$XDG_DATA_HOME/dbus-1/services/org.kde.LogoutPrompt.service" ] \
        && [ ! -e "$XDG_DATA_HOME/locale/de/LC_MESSAGES/rebreeze-lockscreen.mo" ] || exit 8
    [ -f "$XDG_DATA_HOME/rebreeze/backup/.complete" ] || exit 9      # not ours: stays
    grep -q "systemctl --user daemon-reload" "$LOG" || exit 10
    bash ./lockscreen.sh disable >"$TMP/out" 2>&1 || exit 11         # nothing there: no error
    bash ./lockscreen.sh status >"$TMP/out" 2>&1 && grep -q "not installed" "$TMP/out" || exit 12
) && ok "lockscreen.sh: backup of the one setting it changes, disable puts everything back" || bad "lockscreen.sh disable (step $?)"
rm -f "$BIN/plasmashell" "$BIN/fake-logout"
check "uninstall.sh removes the lock screen before its state folder" \
    'awk "/lockscreen.sh\" disable/{a=NR} /rm -rf .*\\\$DATA\/rebreeze\"/{b=NR} END{exit !(a&&b&&a<b)}" uninstall.sh'
python3 -I tools/check-translations.py lockscreen >"$TMP/miss" 2>/dev/null
check "German catalog of the lock screen has every i18n string" '[ ! -s "$TMP/miss" ]'
check "msgfmt -c accepts rebreeze-lockscreen.po" 'msgfmt -c -o /dev/null translations/de/LC_MESSAGES/rebreeze-lockscreen.po 2>/dev/null'

# --- 4d. windows.sh: every setting it changes is written down and given back -------------
# stand-ins (next to kpackagetool6 and sleep from above): KWin answers (or not: windows.kwin),
# its shortcut service hands out the keys of three actions
windows_stubs() {
    cat >"$BIN/dbus-send" <<STUB
#!/bin/sh
echo "dbus-send \$*" >>"$LOG"
[ "\$(cat "$TMP/windows.kwin")" = up ] || exit 1
case "\$*" in
    *KGlobalAccel.shortcut*"Walk Through Windows (Reverse)"*) printf '   int32 184549377\n   int32 318767105\n   int32 318767106\n' ;;
    *KGlobalAccel.shortcut*"Walk Through Windows"*) printf '   int32 150994945\n   int32 285212673\n' ;;
    *KGlobalAccel.shortcut*Overview*) printf '   int32 268435543\n' ;;
    *) echo "   boolean true" ;;
esac
STUB
    chmod +x "$BIN/dbus-send"
    echo up >"$TMP/windows.kwin"
}
if command -v kreadconfig6 >/dev/null && command -v kwriteconfig6 >/dev/null; then
(
    priv_env; windows_stubs; export PATH="$BIN:$PATH"
    kwriteconfig6 --file kwinrc --group TabBox --key LayoutName compact
    kwriteconfig6 --file kwinrc --group Desktops --key Rows 2
    kwriteconfig6 --file kwinrc --group Effect-overview --key BorderActivate 7
    bash ./windows.sh enable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
    for t in "KWin/Effect --upgrade kwin/rebreeze-snap" "KWin/WindowSwitcher --upgrade kwin/tabbox/rebreeze" "KWin/Script --upgrade kwin/rebreeze-desktops"; do
        grep -q "kpackagetool6 --type $t" "$LOG" || exit 2
    done
    [ "$(kwinrc Plugins rebreeze-snapEnabled)" = true ] && [ "$(kwinrc Plugins rebreeze-desktopsEnabled)" = true ] || exit 3
    [ "$(kwinrc TabBox LayoutName)" = rebreeze ] && [ "$(kwinrc Desktops Rows)" = 1 ] && [ "$(kwinrc Windows RollOverDesktops)" = false ] \
        && [ "$(kwinrc Effect-overview BorderActivate)" = 9 ] || exit 4
    grep -q "loadEffect string:rebreeze-snap" "$LOG" || exit 5
    # Meta+Tab goes from "walk through windows" to the overview, Alt+Tab stays
    grep -q "setForeignShortcut array:string:kwin,Walk Through Windows,KWin,Walk Through Windows array:int32:150994945\$" "$LOG" || exit 6
    grep -q "setForeignShortcut array:string:kwin,Overview,KWin,Toggle Overview array:int32:268435543,285212673\$" "$LOG" || exit 7
    grep -q "setForeignShortcut array:string:kwin,Walk Through Windows (Reverse),.* array:int32:184549377\$" "$LOG" || exit 8
    # a second "enable" does not forget what was there before the first
    bash ./windows.sh enable >/dev/null 2>&1 || exit 9
    bash ./windows.sh status | grep -qx "snap: on" || exit 10
    # one part alone can be switched off
    : >"$LOG"; bash ./windows.sh disable switcher >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 11; }
    [ "$(kwinrc TabBox LayoutName)" = compact ] && [ -z "$(kwinrc TabBox HighlightWindows)" ] && [ "$(kwinrc Plugins rebreeze-snapEnabled)" = true ] || exit 12
    ! grep -q "unloadEffect" "$LOG" || exit 13
    : >"$LOG"; bash ./windows.sh disable >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 14; }
    grep -q "switcher was not switched on" "$TMP/out" || exit 15
    [ -z "$(kwinrc Plugins rebreeze-snapEnabled)" ] && [ -z "$(kwinrc Plugins rebreeze-desktopsEnabled)" ] && [ "$(kwinrc Desktops Rows)" = 2 ] \
        && [ -z "$(kwinrc Windows RollOverDesktops)" ] && [ "$(kwinrc Effect-overview BorderActivate)" = 7 ] || exit 16
    grep -q "unloadEffect string:rebreeze-snap" "$LOG" && grep -q "rows variant:uint32:2" "$LOG" || exit 17
    grep -q "setForeignShortcut array:string:kwin,Walk Through Windows,KWin,Walk Through Windows array:int32:150994945,285212673\$" "$LOG" || exit 18
    grep -q "setForeignShortcut array:string:kwin,Overview,KWin,Toggle Overview array:int32:268435543\$" "$LOG" || exit 19
    # uninstall: the packages and the state of the script go, nothing else
    bash ./windows.sh enable >/dev/null 2>&1; : >"$LOG"
    bash ./windows.sh uninstall >/dev/null 2>&1 || exit 20
    [ "$(kwinrc TabBox LayoutName)" = compact ] && [ ! -e "$XDG_DATA_HOME/rebreeze-windows" ] || exit 21
    grep -q "kpackagetool6 --type KWin/Effect --remove rebreeze-snap" "$LOG" && grep -q "KWin/WindowSwitcher --remove rebreeze\$" "$LOG" \
        && grep -q "KWin/Script --remove rebreeze-desktops" "$LOG" || exit 22
) && ok "windows.sh: enable (settings and Meta+Tab), one part off, disable gives everything back, uninstall" || bad "windows.sh (step $?)"
(
    priv_env; windows_stubs; export PATH="$BIN:$PATH"; echo down >"$TMP/windows.kwin"
    # outside a Plasma session: the settings are written, the shortcuts are left alone and nothing is "given back" later
    bash ./windows.sh enable overview >"$TMP/out" 2>&1 || { cat "$TMP/out"; exit 1; }
    grep -q "could not be reached" "$TMP/out" && ! grep -q setForeignShortcut "$LOG" || exit 2
    [ "$(kwinrc Desktops Rows)" = 1 ] && ! grep -q "LayoutName\|rebreeze-snapEnabled" "$XDG_CONFIG_HOME/kwinrc" || exit 3
    echo up >"$TMP/windows.kwin"; : >"$LOG"
    bash ./windows.sh disable >/dev/null 2>&1 || exit 4
    ! grep -q setForeignShortcut "$LOG" && [ -z "$(kwinrc Desktops Rows)" ] || exit 5
) && ok "windows.sh: without KWin's shortcut service Meta+Tab is not touched" || bad "windows.sh without KWin (step $?)"
else
    echo "skip windows.sh (kreadconfig6/kwriteconfig6 not installed)"
fi
rm -f "$BIN/dbus-send"

# --- 5. translations of the newer apps are complete -----------------------------------
for a in clock calendar imageviewer mediaplayer modelviewer; do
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
python3 -I tools/check-translations.py windows >"$TMP/miss" 2>/dev/null
check "German catalog of the window management has every i18n string" '[ ! -s "$TMP/miss" ]'
check "msgfmt -c accepts rebreeze-windows.po" 'msgfmt -c -o /dev/null translations/de/LC_MESSAGES/rebreeze-windows.po 2>/dev/null'
python3 -I tools/check-translations.py notifications >"$TMP/miss" 2>/dev/null
check "German catalog of notifications has every i18n string" '[ ! -s "$TMP/miss" ]'
python3 -I tools/check-translations.py clipboard >"$TMP/miss" 2>/dev/null
check "German catalog of clipboard has every i18n string" '[ ! -s "$TMP/miss" ]'
check "msgfmt -c accepts rebreeze-clipboard.po" 'msgfmt -c -o /dev/null translations/de/LC_MESSAGES/rebreeze-clipboard.po 2>/dev/null'

# --- 6. clipboard.sh: shortcuts only on enable, pasting only on request -------------------
# Stand-ins for the program and for dbus-send (Plasma's scripting): nothing
# reaches a real KGlobalAccel, plasmashell or clipboard.
printf '#!/bin/sh\necho "dbus-send $*" >>"%s"\n' "$LOG" >"$BIN/dbus-send"; chmod +x "$BIN/dbus-send"
clip_env() {
    priv_env; export PATH="$BIN:$PATH"; unset DBUS_SESSION_BUS_ADDRESS
    CLIP_DESKTOP="$XDG_DATA_HOME/applications/org.kde.rebreeze.clipboard.desktop"
}
clip_installed() {  # what "install" leaves behind, without building
    mkdir -p "$HOME/.local/bin" "$XDG_DATA_HOME/applications"
    printf '#!/bin/sh\necho "rebreeze-clipboard $*" >>"%s"\n[ "$1 $2" = "--paste status" ] && echo "pasting: off"\nexit 0\n' "$LOG" >"$HOME/.local/bin/rebreeze-clipboard"
    chmod +x "$HOME/.local/bin/rebreeze-clipboard"
    sed -e "s|@EXEC@|$HOME/.local/bin/rebreeze-clipboard|g" -e "s|@PASTE@|X-ReBreeze-Paste=off|" -e '/^@KEY_/d' \
        apps/clipboard/org.kde.rebreeze.clipboard.desktop.in >"$CLIP_DESKTOP"
}
(
    clip_env
    bash ./clipboard.sh enable >"$TMP/out" 2>&1; rc=$?
    [ $rc = 1 ] && grep -q "not installed" "$TMP/out" && ! grep -q "dbus-send\|kpackagetool6" "$LOG"
) && ok "clipboard.sh enable refuses when nothing is installed" || bad "clipboard.sh enable refuses when nothing is installed"
(
    clip_env; clip_installed
    ! grep -q "X-KDE-Shortcuts\|@" "$CLIP_DESKTOP" || exit 1
    bash ./clipboard.sh enable >"$TMP/out" 2>&1 || exit 1
    [ "$(grep -c "^X-KDE-Shortcuts=Meta+" "$CLIP_DESKTOP")" = 2 ] && grep -qx "rebreeze-clipboard --shortcuts enable" "$LOG" \
        && grep -q "kpackagetool6 .*plasmoid/org.kde.rebreeze.clipboard" "$LOG" && grep -q "^dbus-send .*org.kde.plasmashell" "$LOG" \
        && ! grep -q "org_kde_kwin_fake_input" "$CLIP_DESKTOP" && ! grep -q -- "--paste on" "$LOG" && grep -q "copies it" "$TMP/out"
) && ok "clipboard.sh enable writes the shortcuts, adds the widget, leaves pasting off" || bad "clipboard.sh enable writes the shortcuts, adds the widget, leaves pasting off"
(
    clip_env; clip_installed
    bash ./clipboard.sh enable >/dev/null 2>&1; : >"$LOG"
    bash ./clipboard.sh paste on >"$TMP/out" 2>&1 || exit 1
    grep -qx "X-KDE-Wayland-Interfaces=org_kde_kwin_fake_input" "$CLIP_DESKTOP" && grep -qx "rebreeze-clipboard --paste on" "$LOG" \
        && [ "$(grep -c "^X-KDE-Shortcuts=Meta+" "$CLIP_DESKTOP")" = 2 ] || exit 1
    bash ./clipboard.sh paste off >"$TMP/out" 2>&1 || exit 1
    ! grep -q "org_kde_kwin_fake_input" "$CLIP_DESKTOP" && grep -qx "rebreeze-clipboard --paste off" "$LOG"
) && ok "clipboard.sh paste on/off switches the program and the desktop file, keeps the shortcuts" || bad "clipboard.sh paste on/off switches the program and the desktop file, keeps the shortcuts"
(
    clip_env; clip_installed
    bash ./clipboard.sh enable >/dev/null 2>&1; : >"$LOG"
    bash ./clipboard.sh disable >"$TMP/out" 2>&1 || exit 1
    ! grep -q "X-KDE-Shortcuts" "$CLIP_DESKTOP" && grep -qx "rebreeze-clipboard --shortcuts disable" "$LOG" \
        && grep -q "kpackagetool6 .*--remove org.kde.rebreeze.clipboard" "$LOG" && [ -x "$HOME/.local/bin/rebreeze-clipboard" ]
) && ok "clipboard.sh disable gives the shortcuts back and keeps the program" || bad "clipboard.sh disable gives the shortcuts back and keeps the program"
check "uninstall.sh turns the clipboard popups off" 'grep -q "clipboard.sh\" disable" uninstall.sh'
rm -f "$BIN/dbus-send"

(
    priv_env; export PATH="$BIN:$PATH"
    printf '[Containments][2][Applets][5]\nplugin=org.kde.plasma.kickoff\n' >"$XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc"
    bash ./datetime.sh enable >"$TMP/out" 2>&1; rc=$?
    [ $rc = 0 ] && grep -q "nothing to do" "$TMP/out" && ! grep -q kquitapp6 "$LOG"
) && ok "datetime.sh leaves a panel without a clock alone" || bad "datetime.sh leaves a panel without a clock alone"

echo "$pass passed, $fail failed"
[ $fail = 0 ]
