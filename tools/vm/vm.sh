#!/usr/bin/env bash
# A throw-away Fedora KDE machine for trial runs of ReBreeze on a real
# system (docs/review/vm-trial.md). QEMU/KVM as the normal user: no sudo, no
# libvirt, nothing of the host is shared with the guest.
#
#   tools/vm/vm.sh fetch        download the official Fedora KDE live image and
#                               check it against Fedora's signed CHECKSUM file
#   tools/vm/vm.sh create       make the disk and install Fedora on it, unattended
#                               (user "tester", the key in the VM folder for SSH)
#   tools/vm/vm.sh start        start the machine (headless) and wait for SSH
#   tools/vm/vm.sh stop         shut the guest down
#   tools/vm/vm.sh ssh [cmd]    a shell or one command in the guest, as tester
#   tools/vm/vm.sh push [ref]   copy the repository into the guest as a git bundle
#                               of <ref> (default HEAD) and check it out in ~/rebreeze
#   tools/vm/vm.sh pull <guest path> <host folder>   copy a file out of the guest
#   tools/vm/vm.sh shot <file.png>                   a picture of the guest's screen
#   tools/vm/vm.sh click|move|press|release|wheel|key|type …   see tools/vm/qmp.py
#   tools/vm/vm.sh status       running or not, and the disk space it takes
#
# Everything lives in ~/.cache/rebreeze/vm (REBREEZE_VM_DIR): image/ (the
# download), disk.qcow2 (thin, at most 12 GB), the SSH key, sockets and logs.
# Delete the folder to get rid of all of it (with the machine stopped).
#
# The guest reaches the network through QEMU's user-mode networking; the only
# way in is SSH on 127.0.0.1:2245 with the key. The password of "tester"
# (for the sign-in screen and polkit prompts) is "tester"; SSH takes no
# passwords.
set -euo pipefail
HERE="$(dirname "$(readlink -f "$0")")"
VM="${REBREEZE_VM_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/vm}"
RELEASE=45
ISO="Fedora-KDE-Desktop-Live-$RELEASE-1.4.x86_64.iso"
SUMS="Fedora-KDE-$RELEASE-1.4-x86_64-CHECKSUM"
URL="https://dl.fedoraproject.org/pub/fedora/linux/releases/$RELEASE/KDE/x86_64/iso"
LABEL="Fedora-KDE-Live-$RELEASE"
PORT="${REBREEZE_VM_PORT:-2245}"
RAM_MB=4096
CPUS=4
DISK_GB=12
# the host must keep this much (MB of memory, GB of disk)
NEED_MEM_MB=5000
KEEP_DISK_GB=6

DISK="$VM/disk.qcow2"
KEY="$VM/id_ed25519"
QMP="$VM/qmp.sock"
SERIAL="$VM/serial.sock"
PIDFILE="$VM/qemu.pid"

die() { echo "$*" >&2; exit 1; }

running() { [[ -f "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }

check_host() {
    local mem free_gb grow
    mem=$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
    (( mem >= NEED_MEM_MB )) || die "Only $mem MB of memory available, the machine needs $NEED_MEM_MB – not started."
    # what the disk may still grow by must leave KEEP_DISK_GB free;
    # REBREEZE_VM_TIGHT=1 only asks for that much free right now (then watch
    # "df" yourself while the guest writes)
    free_gb=$(df --output=avail -BG "$VM" | tail -1 | tr -dc 0-9)
    grow=$DISK_GB
    [[ -f "$DISK" ]] && grow=$(( DISK_GB - $(du -BG "$DISK" | cut -f1 | tr -dc 0-9) ))
    [[ -n "${REBREEZE_VM_TIGHT:-}" ]] && grow=1
    (( free_gb - grow >= KEEP_DISK_GB )) || die "Only $free_gb GB free in $VM; with a full disk less than $KEEP_DISK_GB GB would remain – not started (REBREEZE_VM_TIGHT=1 starts it anyway while $((KEEP_DISK_GB + 1)) GB are free)."
}

ssh_opts=(-i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o LogLevel=ERROR -o IdentitiesOnly=yes -o ConnectTimeout=10)
guest() { ssh "${ssh_opts[@]}" "${GUEST_USER:-tester}@127.0.0.1" "$@"; }

wait_ssh() {
    local i
    for i in $(seq 120); do
        guest true 2>/dev/null && return 0
        running || die "The machine stopped – see $VM/qemu.log"
        sleep 3
    done
    die "No SSH after six minutes – see $VM/serial.log"
}

# qemu [more arguments]: the machine, in the background
qemu() {
    check_host
    rm -f "$QMP" "$SERIAL"
    qemu-system-x86_64 \
        -name rebreeze-trial -machine q35,accel=kvm -cpu host -smp "$CPUS" -m "$RAM_MB" \
        -drive "file=$DISK,if=virtio,format=qcow2,discard=unmap" \
        -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22" \
        -device virtio-vga,xres=1600,yres=900 -display none \
        -device qemu-xhci -device usb-tablet -device usb-kbd \
        -audiodev none,id=snd -device ich9-intel-hda -device hda-duplex,audiodev=snd \
        -device virtio-rng-pci \
        -qmp "unix:$QMP,server,nowait" \
        -chardev "socket,id=ser,path=$SERIAL,server=on,wait=off,logfile=$VM/serial.log" -serial chardev:ser \
        -pidfile "$PIDFILE" -daemonize "$@" 2>>"$VM/qemu.log"
}

case "${1:-}" in
    fetch)
        mkdir -p "$VM/image"; cd "$VM/image"
        avail=$(df --output=avail -BG . | tail -1 | tr -dc 0-9)
        [[ -f "$ISO" ]] || (( avail - 4 - DISK_GB >= KEEP_DISK_GB )) || die "Not enough room for the image and the disk ($avail GB free)."
        curl -fsSL -O "$URL/$SUMS"
        [[ -f "$ISO" ]] || curl -fL -C - -o "$ISO.part" "$URL/$ISO"
        [[ -f "$ISO" ]] || mv "$ISO.part" "$ISO"
        # the signature of the CHECKSUM file, with the key this Fedora ships
        key=""
        for k in /etc/pki/rpm-gpg/RPM-GPG-KEY-fedora-$RELEASE-primary /usr/share/distribution-gpg-keys/fedora/RPM-GPG-KEY-fedora-$RELEASE-primary; do
            [[ -z "$key" && -f "$k" ]] && key=$k
        done
        if [[ -n "$key" ]] && command -v gpg >/dev/null; then
            ring=$(mktemp -d); chmod 700 "$ring"
            gpg --homedir "$ring" --quiet --import "$key"
            gpg --homedir "$ring" --quiet --verify "$SUMS" 2>/dev/null || die "The signature of $SUMS is not Fedora's."
            rm -rf --one-file-system "$ring"
            echo "• $SUMS: signed by Fedora ($RELEASE)"
        else
            echo "• Note: no Fedora $RELEASE key on this system – the signature of $SUMS was not checked"
        fi
        sha256sum --ignore-missing -c "$SUMS" 2>/dev/null | grep -q "^$ISO: OK\$" || die "$ISO does not match $SUMS – delete it and fetch again."
        echo "• $ISO: checksum matches"
        ;;
    create)
        running && die "The machine is running – stop it first."
        [[ -f "$VM/image/$ISO" ]] || die "No image – run: $0 fetch"
        [[ -f "$DISK" ]] && die "$DISK exists already – delete it to start over."
        chmod 700 "$VM"
        [[ -f "$KEY" ]] || ssh-keygen -q -t ed25519 -N "" -C rebreeze-trial -f "$KEY"
        qemu-img create -q -f qcow2 "$DISK" "${DISK_GB}G"
        # kernel and initrd of the live system, to boot it with a serial console
        ( cd "$VM/image"
          isoinfo -i "$ISO" -R -x /boot/x86_64/loader/linux >linux
          isoinfo -i "$ISO" -R -x /boot/x86_64/loader/initrd >initrd )
        # a second, read-only disc with the answers for the installer
        seed=$(mktemp -d)
        sed "s|@SSHKEY@|$(cat "$KEY.pub")|" "$HERE/ks.cfg" >"$seed/ks.cfg"
        cp "$KEY.pub" "$seed/key.pub"
        genisoimage -quiet -V REBREEZE-SEED -r -o "$VM/seed.iso" "$seed"
        rm -rf --one-file-system "$seed"
        qemu -cdrom "$VM/image/$ISO" -drive "file=$VM/seed.iso,if=virtio,format=raw,readonly=on" \
            -kernel "$VM/image/linux" -initrd "$VM/image/initrd" \
            -append "root=live:CDLABEL=$LABEL rd.live.image console=tty0 console=ttyS0,115200 systemd.unit=multi-user.target"
        echo "• Live system starting (serial console: $VM/serial.log) …"
        # root on the live system has no password; let SSH in with the key, then install
        "$HERE/serial.py" "$SERIAL" 'expect:login: @600' 'send:root' 'expect:[#$] $@60' \
            'send:mkdir -p /mnt/seed /root/.ssh && mount -o ro /dev/disk/by-label/REBREEZE-SEED /mnt/seed && install -m 600 /mnt/seed/key.pub /root/.ssh/authorized_keys && systemctl start sshd && echo SSH-READY' \
            'expect:SSH-READY\s' >/dev/null || die "The live system did not get to a shell – see $VM/serial.log"
        GUEST_USER=root wait_ssh
        echo "• Installing Fedora (about ten minutes, log: $VM/install.log) …"
        # not "--liveinst": that way the installer takes no answers at all
        # ("Kickstart is not supported on Live ISO installs"); ks.cfg names the
        # live image as the source instead
        GUEST_USER=root guest 'LANG=C.UTF-8 /usr/bin/anaconda --cmdline --noninteractive --kickstart /mnt/seed/ks.cfg' >"$VM/install.log" 2>&1 \
            || die "The installation failed – see $VM/install.log"
        GUEST_USER=root guest 'poweroff' 2>/dev/null || true
        for _ in $(seq 60); do running || break; sleep 2; done
        running && kill "$(cat "$PIDFILE")"
        rm -f "$VM/seed.iso"
        echo "• Installed. Start it with: $0 start"
        ;;
    start)
        running && { echo "• Already running"; exit 0; }
        [[ -f "$DISK" ]] || die "No disk – run: $0 create"
        qemu
        wait_ssh
        echo "• Running: $0 ssh"
        ;;
    stop)
        running || { echo "• Not running"; exit 0; }
        guest 'sudo poweroff' 2>/dev/null || "$HERE/qmp.py" "$QMP" quit || true
        for _ in $(seq 60); do running || break; sleep 2; done
        if running; then echo "• Still running after two minutes – ending QEMU"; kill "$(cat "$PIDFILE")"; fi
        echo "• Stopped"
        ;;
    ssh) guest "${@:2}" ;;
    push)
        ref="${2:-HEAD}"
        bundle=$(mktemp --suffix=.bundle)
        git -C "$HERE" bundle create -q "$bundle" "$ref"
        scp -q -P "$PORT" "${ssh_opts[@]:0:2}" "${ssh_opts[@]:4}" "$bundle" tester@127.0.0.1:rebreeze.bundle
        rm -f "$bundle"
        guest 'if [ -d rebreeze/.git ]; then git -C rebreeze fetch -q ../rebreeze.bundle '"'$ref'"' && git -C rebreeze checkout -q --detach FETCH_HEAD;
               else git clone -q rebreeze.bundle rebreeze 2>/dev/null || { git init -q rebreeze && git -C rebreeze fetch -q ../rebreeze.bundle '"'$ref'"' && git -C rebreeze checkout -q --detach FETCH_HEAD; }; fi;
               git -C rebreeze log --oneline -1'
        ;;
    pull)
        mkdir -p "$3"
        scp -q -P "$PORT" "${ssh_opts[@]:0:2}" "${ssh_opts[@]:4}" "tester@127.0.0.1:$2" "$3/"
        ;;
    shot|click|move|press|release|wheel|key|type|size|raw)
        running || die "The machine is not running."
        "$HERE/qmp.py" "$QMP" "$@"
        ;;
    status)
        if running; then echo "• Running (pid $(cat "$PIDFILE")), SSH on 127.0.0.1:$PORT"; else echo "• Not running"; fi
        [[ -d "$VM" ]] && du -sh "$VM" "$VM"/image "$DISK" 2>/dev/null
        ;;
    *) sed -n '2,27p' "$0"; exit 1 ;;
esac
