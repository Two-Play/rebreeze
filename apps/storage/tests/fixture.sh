#!/bin/bash
# Makes the test world in a throw-away folder (tests/run.sh): a test home
# with a few small files in every category (about 12 MB), a file outside
# the home folder that must survive every clean-up (with links to it from
# inside), a fake system root (/proc with two running programs, the dnf
# cache, coredumps, /var/lib/flatpak), fake mounts and the made-up
# answers of the fake tools (tests/fake-tool.sh).
#
#   tests/fixture.sh <folder>      the folder must be new and empty
#
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu
T=$1
H="$T/home"
R="$T/root"
F="$R/fake"
mkdir -p "$H" "$R" "$F" "$T/outside"

# a file of n KiB with random content, made d days ago
mk() {
    mkdir -p "$(dirname "$1")"
    head -c $(($2 * 1024)) /dev/urandom >"$1"
    [ "${3:-0}" -gt 0 ] && touch -d "$3 days ago" "$1"
    return 0
}
ago() { touch -h -d "$2 days ago" "$1"; }

# ---- the home folder --------------------------------------------------------------------
mkdir -p "$H/.config"
cat >"$H/.config/user-dirs.dirs" <<'EOF'
XDG_DESKTOP_DIR="$HOME/Desktop"
XDG_DOCUMENTS_DIR="$HOME/Documents"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
XDG_MUSIC_DIR="$HOME/Music"
XDG_PICTURES_DIR="$HOME/Pictures"
XDG_VIDEOS_DIR="$HOME/Videos"
EOF
mk "$H/Documents/report.pdf" 200
mk "$H/Documents/notes.txt" 8
mk "$H/Pictures/photo.jpg" 96 400
mk "$H/Pictures/holiday/beach.png" 400
cp -p "$H/Pictures/photo.jpg" "$H/Documents/copy-of-photo.jpg"; ago "$H/Documents/copy-of-photo.jpg" 20
mk "$H/Videos/clip.mp4" 1024
mk "$H/Music/song.flac" 512
mk "$H/Downloads/old-installer.iso" 2048 200
mk "$H/Downloads/new-file.zip" 64
mk "$H/Downloads/old-folder/a.txt" 8 120; ago "$H/Downloads/old-folder" 120
cp -p "$H/Pictures/photo.jpg" "$H/Downloads/photo-dup.jpg"; ago "$H/Downloads/photo-dup.jpg" 10
mk "$H/Projects/bigold.bin" 3072 400
mk "$H/Projects/src/main.c" 8

# caches: one in use by a running program, links that lead outside
mk "$H/.cache/JetBrains/IntelliJIdea2024.3/index" 256
mk "$H/.cache/pip/http/wheel" 512 90
mk "$H/.cache/mesa_shader_cache/x" 64
mk "$H/.cache/loose.tmp" 8 90
mk "$H/.cache/thumbnails/normal/a.png" 16 60
mk "$H/.cache/thumbnails/large/b.png" 32
mk "$H/.cache/thumbnails/fail/c.png" 8 60
ln -s "$T/outside/precious.txt" "$H/.cache/evil-link"
mkdir -p "$H/.cache/deep"
ln -s "$T/outside" "$H/.cache/deep/linkdir"
mk "$H/.cache/deep/old" 16 90
ago "$H/.cache/deep/linkdir" 90
ago "$H/.cache/deep" 90

# IDE versions: PyCharm2023.2 is still in use (a running program)
mk "$H/.local/share/JetBrains/IntelliJIdea2024.1/plugins.jar" 128
mk "$H/.local/share/JetBrains/IntelliJIdea2024.3/plugins.jar" 192
mk "$H/.local/share/JetBrains/PyCharm2023.2/lock" 64
mk "$H/.local/share/JetBrains/PyCharm2024.2/plugins.jar" 96
mkdir -p "$H/.local/share/JetBrains/consentOptions"

# the Trash: 45 and 100 days old, 2 days old, one without its information
TR="$H/.local/share/Trash"
mk "$TR/files/old.txt" 32
mk "$TR/files/folder/inner.bin" 24
mk "$TR/files/recent.txt" 16
mk "$TR/files/orphan.bin" 8
mkdir -p "$TR/info"
info() {
    printf '[Trash Info]\nPath=%s\nDeletionDate=%s\n' "$H/Documents/$1" "$(date -d "$2 days ago" +%Y-%m-%dT%H:%M:%S)" >"$TR/info/$1.trashinfo"
}
info old.txt 45
info folder 100
info recent.txt 2
printf '24576 1700000000000 folder\n' >"$TR/directorysizes"

# Flatpak: data of an app that is gone, and of one that is installed
mk "$H/.var/app/org.example.Removed/data/save.dat" 128 200
mk "$H/.var/app/org.kde.kate/config/katerc" 32
mk "$H/.local/share/flatpak/runtime/org.kde.Platform/x86_64/6.6/files.img" 64

# Docker Desktop's disk: 1 GiB it may grow to, 64 KiB used
mkdir -p "$H/.docker/desktop/vms/0/data"
mk "$H/.docker/desktop/vms/0/data/Docker.raw" 64
truncate -s 1G "$H/.docker/desktop/vms/0/data/Docker.raw"

# must survive everything
mk "$T/outside/precious.txt" 8

# ---- the system ------------------------------------------------------------------------
mkdir -p "$R/proc/sys/kernel" "$R/proc/4242/fd" "$R/proc/4343/fd" "$R/proc/self"
echo "6.18.3-200.fc45.x86_64" >"$R/proc/sys/kernel/osrelease"
echo glxgears >"$R/proc/4242/comm"
printf 'glxgears\0' >"$R/proc/4242/cmdline"
ln -s "$H/.cache/mesa_shader_cache/x" "$R/proc/4242/fd/3"
ln -s "socket:[1234]" "$R/proc/4242/fd/4"
echo java >"$R/proc/4343/comm"
printf '/opt/pycharm/jbr/bin/java\0-Didea.paths.selector=PyCharm2023.2\0' >"$R/proc/4343/cmdline"
ln -s "$H/.local/share/JetBrains/PyCharm2023.2/lock" "$R/proc/4343/fd/7"
mk "$R/var/cache/libdnf5/fedora/packages/a.rpm" 256
mk "$R/var/cache/libdnf5/updates/repodata.xml" 64
mk "$R/var/log/journal/abc/system.journal" 128
mk "$R/var/lib/flatpak/runtime/org.freedesktop.Platform/x86_64/24.08/files.img" 256
mk "$R/var/lib/systemd/coredump/core.crashy.1000.abc.777.1700000000000000.zst" 64 3
mk "$R/var/lib/systemd/coredump/core.other.1000.abc.778.1700000001000000.zst" 32 1

# ---- the fake tools' answers ------------------------------------------------------------
cat >"$F/mounts.json" <<'EOF'
{"home": "/home", "mounts": [
 {"device": "/dev/nvme0n1p3", "mount": "/", "type": "btrfs", "label": "fedora", "total": 107374182400, "free": 8589934592},
 {"device": "/dev/nvme0n1p3", "mount": "/home", "type": "btrfs", "label": "fedora", "total": 107374182400, "free": 8589934592},
 {"device": "/dev/nvme0n1p2", "mount": "/boot", "type": "ext4", "total": 1073741824, "free": 644245094},
 {"device": "/dev/nvme0n1p1", "mount": "/boot/efi", "type": "vfat", "total": 629145600, "free": 608174080},
 {"device": "/dev/sda1", "mount": "/mnt/data", "type": "ext4", "label": "Data", "total": 2000000000000, "free": 1500000000000}
]}
EOF
printf '%s\n' 4294967296 2147483648 1073741824 >"$F/rpm-sizes"
d2=$(date -d '2 days ago' +%s); d30=$(date -d '30 days ago' +%s); d60=$(date -d '60 days ago' +%s); d90=$(date -d '90 days ago' +%s)
cat >"$F/rpm-kernels" <<EOF
6.18.3-200.fc45.x86_64|$d30
6.19.1-100.fc45.x86_64|$d2
6.17.9-300.fc45.x86_64|$d90
6.18.1-200.fc45.x86_64|$d60
EOF
: >"$F/rpm-kernel-packages"
for v in 6.18.3-200.fc45.x86_64 6.19.1-100.fc45.x86_64 6.17.9-300.fc45.x86_64 6.18.1-200.fc45.x86_64; do
    printf 'kernel|%s|0\nkernel-core|%s|73400320\nkernel-modules|%s|62914560\nkernel-modules-core|%s|41943040\n' "$v" "$v" "$v" "$v" >>"$F/rpm-kernel-packages"
done
printf 'kernel-devel|6.17.9-300.fc45.x86_64|10485760\n' >>"$F/rpm-kernel-packages"

cat >"$F/snapper-configs.json" <<'EOF'
{"configs": [{"config": "conf", "subvolume": "/"}, {"config": "home", "subvolume": "/home"}]}
EOF
snap() { # number type cleanup description days used [default active]
    printf '{"number": %s, "default": %s, "active": %s, "type": "%s", "pre-number": null, "date": "%s", "user": "root", "used-space": %s, "cleanup": "%s", "description": "%s", "userdata": null}' \
        "$1" "${7:-false}" "${8:-false}" "$2" "$(date -d "$5 days ago" '+%Y-%m-%d %H:%M:%S')" "$6" "$3" "$4"
}
{
    echo '{"conf": ['
    snap 0 single "" current 0 null; echo ,
    snap 1 single "" "vor plasma" 120 3221225472; echo ,
    snap 2 pre number "dnf install" 40 104857600; echo ,
    snap 3 post number "dnf install" 40 52428800; echo ,
    snap 4 single timeline timeline 30 5368709120; echo ,
    snap 5 single timeline timeline 20 4294967296; echo ,
    snap 6 single timeline timeline 2 1073741824; echo ,
    snap 7 single "" "writable copy" 1 0 true true
    echo '], "home": ['
    snap 0 single "" current 0 null; echo ,
    snap 1 single "" "before the move" 90 2147483648; echo ,
    snap 2 single timeline timeline 25 8589934592; echo ,
    snap 3 single timeline timeline 3 3221225472
    echo ']}'
} >"$F/snapper-list.json"
for c in conf home; do
    echo '{"SUBVOLUME": "/", "TIMELINE_CREATE": "yes", "TIMELINE_LIMIT_HOURLY": "10", "TIMELINE_LIMIT_DAILY": "10", "TIMELINE_LIMIT_WEEKLY": "0", "TIMELINE_LIMIT_MONTHLY": "10", "TIMELINE_LIMIT_YEARLY": "10"}' >"$F/snapper-config-$c.json"
done

printf 'org.kde.kate\torg.kde.Platform/x86_64/6.8\tuser\norg.mozilla.firefox\torg.freedesktop.Platform/x86_64/24.08\tsystem\n' >"$F/flatpak-apps.tsv"
cat >"$F/flatpak-runtimes.tsv" <<'EOF'
org.kde.Platform	x86_64	6.8	user	1.2 GB
org.kde.Platform	x86_64	6.6	user	1.1 GB
org.kde.Platform.Locale	x86_64	6.8	user	12.0 MB
org.kde.Sdk	x86_64	6.8	user	2.5 GB
org.freedesktop.Platform	x86_64	24.08	system	700.0 MB
org.freedesktop.Platform	x86_64	22.08	system	650.0 MB
org.freedesktop.Platform.GL.default	x86_64	22.08	system	300.0 MB
org.gnome.Platform	x86_64	45	system	900.0 MB
org.mozilla.firefox.Locale	x86_64	stable	system	20.0 MB
EOF

cat >"$F/podman-ps.json" <<'EOF'
[
 {"Id": "a1a1a1a1a1a1a1a1", "Names": ["rebreeze-dev"], "State": "running", "Image": "registry.fedoraproject.org/fedora-toolbox:45", "ImageID": "e5e5e5e5e5e5e5e5", "Labels": {"com.github.containers.toolbox": "true"}},
 {"Id": "b2b2b2b2b2b2b2b2", "Names": ["fedora-toolbox-44"], "State": "exited", "Image": "registry.fedoraproject.org/fedora-toolbox:44", "ImageID": "f6f6f6f6f6f6f6f6", "Labels": {"com.github.containers.toolbox": "true"}},
 {"Id": "c3c3c3c3c3c3c3c3", "Names": ["old-web"], "State": "exited", "Image": "docker.io/library/httpd:2", "ImageID": "aaaaaaaaaaaaaaaa", "Labels": null},
 {"Id": "d4d4d4d4d4d4d4d4", "Names": ["db"], "State": "running", "Image": "docker.io/library/postgres:16", "ImageID": "bbbbbbbbbbbbbbbb", "Labels": {}}
]
EOF
cat >"$F/podman-images.json" <<'EOF'
[
 {"Id": "aaaaaaaaaaaaaaaa", "Names": ["docker.io/library/httpd:2"], "Size": 150000000, "Containers": 1, "Dangling": false, "Created": 1700000000},
 {"Id": "bbbbbbbbbbbbbbbb", "Names": ["docker.io/library/postgres:16"], "Size": 400000000, "Containers": 1, "Dangling": false, "Created": 1700000000},
 {"Id": "cccccccccccccccc", "Names": null, "Size": 250000000, "Containers": 0, "Dangling": true, "Created": 1700000000},
 {"Id": "dddddddddddddddd", "Names": ["quay.io/example/unused:1"], "Size": 300000000, "Containers": 0, "Dangling": false, "Created": 1700000000},
 {"Id": "e5e5e5e5e5e5e5e5", "Names": ["registry.fedoraproject.org/fedora-toolbox:45"], "Size": 900000000, "Containers": 1, "Dangling": false, "Created": 1700000000},
 {"Id": "f6f6f6f6f6f6f6f6", "Names": ["registry.fedoraproject.org/fedora-toolbox:44"], "Size": 880000000, "Containers": 1, "Dangling": false, "Created": 1700000000}
]
EOF
cat >"$F/docker-ps.jsonl" <<'EOF'
{"ID": "0123456789ab", "Names": "docker-old", "Image": "nginx:latest", "State": "exited", "Labels": ""}
EOF
cat >"$F/docker-images.jsonl" <<'EOF'
{"ID": "1111111111aa", "Repository": "nginx", "Tag": "latest", "Size": "190MB"}
{"ID": "2222222222bb", "Repository": "<none>", "Tag": "<none>", "Size": "75.5MB"}
{"ID": "3333333333cc", "Repository": "redis", "Tag": "7", "Size": "130MB"}
EOF
echo '[{"pid": 777, "exe": "/usr/bin/crashy", "time": 1700000000000000}]' >"$F/coredumps.json"
