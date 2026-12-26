#!/bin/bash
# Every system tool the storage app runs, for the test sessions: snapper,
# btrfs, flatpak, journalctl, dnf, rpm, podman, docker, coredumpctl, rm
# and pkexec are links to this script (tests/run.sh puts them in a folder
# the app alone looks in, REBREEZE_STORAGE_FAKEBIN). It answers questions
# with made-up data from $REBREEZE_STORAGE_ROOT/fake and only WRITES DOWN
# everything that would change something, in $REBREEZE_STORAGE_FAKELOG.
# Nothing here reads or changes the real system.
#
# pkexec checks that the program lies in the fake folder and runs it with
# FAKE_ELEVATED=1; the tools that need administrator rights refuse
# without it, like the real ones would.
#
# SPDX-License-Identifier: GPL-2.0-or-later
tool=$(basename "$0")
D="$REBREEZE_STORAGE_ROOT/fake"
LOG="${REBREEZE_STORAGE_FAKELOG:-/dev/null}"
BIN=$(cd "$(dirname "$0")" && pwd)
log() { printf '%s%s\n' "${FAKE_ELEVATED:+[root] }" "$*" >>"$LOG"; }
root_only() {
    if [ -z "${FAKE_ELEVATED:-}" ]; then
        echo "$tool: needs administrator rights (test)" >&2
        log "REFUSED $tool $*"
        exit 1
    fi
}
answer() { [ -f "$D/$1" ] && cat "$D/$1"; }

case "$tool" in
pkexec)
    prog="$1"; shift
    case "$prog" in
        "$BIN"/*) ;;
        *) log "REFUSED pkexec $prog $*"; echo "test session: pkexec $prog is blocked" >&2; exit 127 ;;
    esac
    [ -f "$D/pkexec-cancel" ] && { log "pkexec (cancelled) $(basename "$prog") $*"; exit 126; }
    log "pkexec $(basename "$prog") $*"
    FAKE_ELEVATED=1 exec "$prog" "$@"
    ;;
snapper)
    case "$*" in
        "--jsonout list-configs") answer snapper-configs.json ;;
        "--jsonout list --all-configs")
            if [ -f "$D/snapper-denied" ] && [ -z "${FAKE_ELEVATED:-}" ]; then echo "No permissions." >&2; exit 1; fi
            answer snapper-list.json ;;
        "--jsonout -c "*" get-config")
            set -- $*; answer "snapper-config-$3.json" || echo '{}' ;;
        "-c "*" delete "*|"-c "*" set-config "*) root_only "$@"; log "snapper $*" ;;
        *) log "snapper $*"; echo "test session: snapper $* is blocked" >&2; exit 1 ;;
    esac
    ;;
btrfs)
    log "btrfs $*"; echo "test session: btrfs $* is blocked" >&2; exit 1 ;;
flatpak)
    case "$1 $2" in
        "list --app") answer flatpak-apps.tsv ;;
        "list --runtime") answer flatpak-runtimes.tsv ;;
        "uninstall "*) log "flatpak $*" ;;
        *) log "flatpak $*"; exit 1 ;;
    esac
    ;;
journalctl)
    case "$1" in
        --disk-usage) echo "Archived and active journals take up 1.5G in the file system." ;;
        --vacuum-*) root_only "$@"; log "journalctl $*" ;;
        *) log "journalctl $*"; exit 1 ;;
    esac
    ;;
dnf)
    case "$1" in
        clean|remove) root_only "$@"; log "dnf $*" ;;
        *) log "dnf $*"; echo "test session: dnf $* is blocked" >&2; exit 1 ;;
    esac
    ;;
rpm)
    case "$*" in
        "-qa --qf %{SIZE}\\n") answer rpm-sizes ;;
        "-q kernel-core --qf "*) answer rpm-kernels ;;
        "-qa --qf "*" kernel*") answer rpm-kernel-packages ;;
        *) log "rpm $*"; exit 1 ;;
    esac
    ;;
podman)
    case "$1" in
        ps) answer podman-ps.json ;;
        images) answer podman-images.json ;;
        rm|rmi) log "podman $*" ;;
        *) log "podman $*"; exit 1 ;;
    esac
    ;;
docker)
    [ -f "$D/docker-missing" ] && { echo "Cannot connect to the Docker daemon" >&2; exit 1; }
    case "$1" in
        ps) answer docker-ps.jsonl ;;
        images) answer docker-images.jsonl ;;
        rm|rmi) log "docker $*" ;;
        *) log "docker $*"; exit 1 ;;
    esac
    ;;
coredumpctl)
    answer coredumps.json || echo '[]' ;;
rm)
    root_only "$@"; log "rm $*" ;;
*)
    log "$tool $*"; exit 1 ;;
esac
exit 0
