#!/bin/bash
# A fake /sys, /proc and /run/udev for the task manager's hardware tabs, so
# the tests never read the real hardware (REBREEZE_TASKMANAGER_ROOT=<folder>):
# a laptop with an 8-thread processor, two drives (NVMe system drive, hard
# disk), an Intel and an AMD graphics card, an Intel NPU, a battery (plus a
# mouse battery that must not show), temperatures and fans.
#
#   tests/fakeroot.sh <folder> [logical processors]   make the tree
#   tests/fakeroot.sh animate <folder>                change the readings
#                                                     every second, the NPU's busy
#                                                     time 5× a second (until killed)
#
# Everything is written below <folder>; nothing outside it is touched.
#
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu

if [ "${1:-}" = animate ]; then
    R=$2
    [ -d "$R/sys" ] || exit 1
    t=0
    START=$(date +%s%N)
    while sleep 0.2; do
        tick=$(( ${tick:-0} + 1 ))
        w() { [ -e "$R/$1" ] && printf '%s\n' "$2" >"$R/$1" || true; }
        now=$(date +%s%N)
        w sys/devices/pci0000:00/0000:00:0b.0/npu_busy_time_us $(( (now - START) / 1000 * 35 / 100 ))
        [ $((tick % 5)) = 0 ] || continue
        t=$((t + 1))
        wave=$(( (t * 7) % 20 ))                      # 0 … 19
        w sys/class/power_supply/BAT0/energy_now $((41040000 - t * 2700))
        w sys/class/power_supply/BAT0/capacity $(( (41040000 - t * 2700) * 100 / 54000000 ))
        w sys/class/power_supply/BAT0/power_now $((8200000 + wave * 260000))
        w sys/class/hwmon/hwmon0/temp1_input $((52000 + wave * 900))
        w sys/class/hwmon/hwmon0/temp2_input $((50000 + wave * 1000))
        w sys/class/hwmon/hwmon0/temp3_input $((55000 + wave * 700))
        w sys/class/hwmon/hwmon1/temp1_input $((40000 + wave * 200))
        w sys/class/hwmon/hwmon3/temp1_input $((47000 + wave * 500))
        w sys/class/hwmon/hwmon4/fan1_input $((1100 + wave * 40))
        w sys/class/hwmon/hwmon4/fan7_input $((620 + wave * 15))
        w sys/devices/pci0000:00/0000:03:00.0/gpu_busy_percent $((10 + wave * 2))
        # disk and network counters grow
        cat >"$R/proc/diskstats" <<EOF
 259       0 nvme0n1 $((10000 + t * 50)) 0 $((2000000 + t * 4000 + wave * 3000)) 0 $((5000 + t * 30)) 0 $((900000 + t * 2500)) 0 0 $((40000 + t * 120 + wave * 15)) 0
 259       1 nvme0n1p1 100 0 2000 0 0 0 0 0 0 100 0
 259       2 nvme0n1p2 $((9000 + t * 50)) 0 $((1990000 + t * 4000)) 0 $((5000 + t * 30)) 0 $((900000 + t * 2500)) 0 0 $((39000 + t * 120)) 0
   8       0 sda $((300 + t)) 0 $((60000 + t * 100)) 0 $((50 + t)) 0 $((9000 + t * 80)) 0 0 $((2000 + t * 20)) 0
   8       1 sda1 $((300 + t)) 0 $((60000 + t * 100)) 0 $((50 + t)) 0 $((9000 + t * 80)) 0 0 $((2000 + t * 20)) 0
EOF
        cat >"$R/proc/net/dev" <<EOF
Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 1000 10 0 0 0 0 0 0 1000 10 0 0 0 0 0 0
wlp2s0: $((5000000 + t * 180000 + wave * 9000)) 4000 0 0 0 0 0 0 $((800000 + t * 22000)) 2000 0 0 0 0 0 0
EOF
    done
    exit 0
fi

R=$1
N=${2:-8}
[ -n "$R" ] && [ "$R" != / ] || { echo "no folder" >&2; exit 1; }
mkdir -p "$R"
cd "$R"

put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" >"$1"; }

# ---- processor: N logical processors, two per core, one socket -------------
{
    for i in $(seq 0 $((N - 1))); do
        cat <<EOF
processor	: $i
vendor_id	: GenuineIntel
model name	: ReBreeze Test CPU 8000 @ 2.60GHz
cpu MHz		: 2600.000
flags		: fpu vme de pse tsc msr pae mce cx8 apic sep mtrr vmx ssse3 sse4_1 sse4_2 avx2

EOF
    done
} >proc_cpuinfo.tmp
mkdir -p proc && mv proc_cpuinfo.tmp proc/cpuinfo
for i in $(seq 0 $((N - 1))); do
    c=sys/devices/system/cpu/cpu$i
    core=$((i / 2))
    put $c/online 1
    put $c/topology/physical_package_id 0
    put $c/topology/core_cpus_list "$((core * 2))-$((core * 2 + 1))"
    put $c/cpufreq/base_frequency 2600000
    put $c/cpufreq/cpuinfo_max_freq 4800000
    put $c/cpufreq/scaling_cur_freq $((3100000 + i * 50000))
    # L1 data + instruction and L2 per core, L3 for all
    put $c/cache/index0/level 1; put $c/cache/index0/type Data;        put $c/cache/index0/size 48K
    put $c/cache/index0/shared_cpu_list "$((core * 2))-$((core * 2 + 1))"
    put $c/cache/index1/level 1; put $c/cache/index1/type Instruction; put $c/cache/index1/size 32K
    put $c/cache/index1/shared_cpu_list "$((core * 2))-$((core * 2 + 1))"
    put $c/cache/index2/level 2; put $c/cache/index2/type Unified;     put $c/cache/index2/size 1280K
    put $c/cache/index2/shared_cpu_list "$((core * 2))-$((core * 2 + 1))"
    put $c/cache/index3/level 3; put $c/cache/index3/type Unified;     put $c/cache/index3/size 24576K
    put $c/cache/index3/shared_cpu_list "0-$((N - 1))"
done
put proc/sys/kernel/osrelease 6.12.0-test

# ---- memory: 2 of 4 slots with 8 GiB DDR5 SODIMMs ----------------------------
cat >proc/meminfo <<EOF
MemTotal:       16106508 kB
MemFree:         8000000 kB
MemAvailable:   12000000 kB
Cached:          3000000 kB
SwapTotal:       8388604 kB
SwapFree:        8388604 kB
EOF
mkdir -p run/udev/data
cat >"run/udev/data/+dmi:id" <<EOF
E:MEMORY_ARRAY_NUM_DEVICES=4
E:MEMORY_DEVICE_0_PRESENT=1
E:MEMORY_DEVICE_0_SIZE=8589934592
E:MEMORY_DEVICE_0_FORM_FACTOR=SODIMM
E:MEMORY_DEVICE_0_TYPE=DDR5
E:MEMORY_DEVICE_0_SPEED_MTS=5600
E:MEMORY_DEVICE_0_CONFIGURED_SPEED_MTS=5600
E:MEMORY_DEVICE_1_PRESENT=1
E:MEMORY_DEVICE_1_SIZE=8589934592
E:MEMORY_DEVICE_1_FORM_FACTOR=SODIMM
E:MEMORY_DEVICE_1_TYPE=DDR5
E:MEMORY_DEVICE_1_SPEED_MTS=5600
E:MEMORY_DEVICE_1_CONFIGURED_SPEED_MTS=5600
E:MEMORY_DEVICE_2_PRESENT=0
E:MEMORY_DEVICE_3_PRESENT=0
EOF

# ---- drives: NVMe system drive (EFI + btrfs) and a hard disk ----------------
disk() { # name sectors rotational model
    put sys/block/$1/size $2
    put sys/block/$1/queue/rotational $3
    put sys/block/$1/removable 0
    put sys/block/$1/device/model "$4"
    mkdir -p sys/class/block
    ln -sfn ../../block/$1 sys/class/block/$1
}
part() { # disk partition sectors
    put sys/block/$1/$2/partition 1
    put sys/block/$1/$2/size $3
    ln -sfn ../../block/$1/$2 sys/class/block/$2
}
disk nvme0n1 1953525168 0 "Test NVMe SSD 1TB"
part nvme0n1 nvme0n1p1 2097152
part nvme0n1 nvme0n1p2 1951425536
disk sda 3907029168 1 "Test HDD 2TB"
part sda sda1 3907027120
cat >proc/mounts <<EOF
/dev/nvme0n1p2 / btrfs rw,relatime,subvol=/root 0 0
/dev/nvme0n1p2 /home btrfs rw,relatime,subvol=/home 0 0
/dev/nvme0n1p1 /boot/efi vfat rw 0 0
/dev/sda1 /mnt/Data\\040Drive ext4 rw 0 0
tmpfs /tmp tmpfs rw 0 0
EOF
mkdir -p home boot/efi "mnt/Data Drive"
mkdir -p proc/net
: >proc/diskstats
: >proc/net/dev

# ---- network: one Wi-Fi adapter --------------------------------------------
put sys/class/net/wlp2s0/operstate up
put sys/class/net/wlp2s0/speed -1
mkdir -p sys/class/net/wlp2s0/device sys/class/net/wlp2s0/wireless

# ---- graphics: Intel (integrated) and AMD (own memory) -----------------------
pci=sys/devices/pci0000:00
mkdir -p sys/bus/pci/drivers/i915 sys/bus/pci/drivers/amdgpu sys/bus/pci/drivers/intel_vpu sys/class/drm sys/class/hwmon
put $pci/0000:00:02.0/vendor 0x8086
put $pci/0000:00:02.0/device 0x7d55
ln -sfn ../../../bus/pci/drivers/i915 $pci/0000:00:02.0/driver
mkdir -p $pci/0000:00:02.0/drm/card0
mkdir -p sys/class/drm/card0 sys/class/drm/card1
ln -sfn ../../../devices/pci0000:00/0000:00:02.0 sys/class/drm/card0/device
put $pci/0000:03:00.0/vendor 0x1002
put $pci/0000:03:00.0/device 0x15bf
put $pci/0000:03:00.0/gpu_busy_percent 12
put $pci/0000:03:00.0/mem_info_vram_used 805306368
put $pci/0000:03:00.0/mem_info_vram_total 4294967296
put $pci/0000:03:00.0/mem_info_gtt_used 268435456
put $pci/0000:03:00.0/mem_info_gtt_total 8053063680
ln -sfn ../../../bus/pci/drivers/amdgpu $pci/0000:03:00.0/driver
mkdir -p $pci/0000:03:00.0/drm/card1
ln -sfn ../../../devices/pci0000:00/0000:03:00.0 sys/class/drm/card1/device
put sys/module/amdgpu/parameters/dummy 0   # in-kernel driver: no version file

# ---- sensors -------------------------------------------------------------------
hw() { mkdir -p sys/class/hwmon/$1; put sys/class/hwmon/$1/name $2; }
# processor: package and cores
hw hwmon0 coretemp
put sys/class/hwmon/hwmon0/temp1_input 58000; put sys/class/hwmon/hwmon0/temp1_label "Package id 0"
put sys/class/hwmon/hwmon0/temp1_max 100000;  put sys/class/hwmon/hwmon0/temp1_crit 100000
for c in $(seq 0 $((N / 2 - 1))); do
    put sys/class/hwmon/hwmon0/temp$((c + 2))_input $((52000 + c * 1000))
    put sys/class/hwmon/hwmon0/temp$((c + 2))_label "Core $c"
done
# the NVMe drive
hw hwmon1 nvme
put sys/class/hwmon/hwmon1/temp1_input 41850; put sys/class/hwmon/hwmon1/temp1_label Composite
put sys/class/hwmon/hwmon1/temp1_max 84850;   put sys/class/hwmon/hwmon1/temp1_crit 89850
put sys/class/hwmon/hwmon1/temp2_input 44850; put sys/class/hwmon/hwmon1/temp2_label "Sensor 1"
put sys/class/hwmon/hwmon1/device/model "Test NVMe SSD 1TB"
# a broken chip: a name, but nothing readable
hw hwmon2 brokenchip
put sys/class/hwmon/hwmon2/temp1_input "not a number"
put sys/class/hwmon/hwmon2/fan1_input "-"
# the AMD card (its hwmon lives below the card, like on real systems)
mkdir -p $pci/0000:03:00.0/hwmon/hwmon3
put $pci/0000:03:00.0/hwmon/hwmon3/name amdgpu
put $pci/0000:03:00.0/hwmon/hwmon3/temp1_input 47000; put $pci/0000:03:00.0/hwmon/hwmon3/temp1_label edge
put $pci/0000:03:00.0/hwmon/hwmon3/temp2_input 51000; put $pci/0000:03:00.0/hwmon/hwmon3/temp2_label junction
put $pci/0000:03:00.0/hwmon/hwmon3/power1_average 18500000
ln -sfn ../.. $pci/0000:03:00.0/hwmon/hwmon3/device
ln -sfn ../../devices/pci0000:00/0000:03:00.0/hwmon/hwmon3 sys/class/hwmon/hwmon3
# mainboard chip with fans: fan2 has nothing plugged in (always 0)
hw hwmon4 nct6798
put sys/class/hwmon/hwmon4/fan1_input 1180
put sys/class/hwmon/hwmon4/fan2_input 0
put sys/class/hwmon/hwmon4/fan7_input 640
put sys/class/hwmon/hwmon4/fan7_label "Case fan"
# thermal zones: ACPI (shown with the others), the package (already from coretemp)
put sys/class/thermal/thermal_zone0/type acpitz
put sys/class/thermal/thermal_zone0/temp 45000
put sys/class/thermal/thermal_zone1/type x86_pkg_temp
put sys/class/thermal/thermal_zone1/temp 58000

# ---- batteries: the laptop's, and a mouse's (must not show) --------------------
b=sys/class/power_supply/BAT0
put $b/type Battery;           put $b/present 1;       put $b/scope System
put $b/status Discharging;     put $b/capacity 76
put $b/energy_now 41040000;    put $b/energy_full 54000000; put $b/energy_full_design 60000000
put $b/power_now 9800000;      put $b/voltage_now 15800000; put $b/voltage_min_design 15400000
put $b/cycle_count 214;        put $b/model_name "RB-Test 60Wh"
put $b/manufacturer "Test Cells"; put $b/technology Li-ion
put sys/class/power_supply/AC/type Mains
put sys/class/power_supply/AC/online 0
m=sys/class/power_supply/hidpp_battery_0
put $m/type Battery; put $m/scope Device; put $m/capacity 40; put $m/status Discharging

# ---- NPU: Intel NPU (intel_vpu) ----------------------------------------------------
put $pci/0000:00:0b.0/vendor 0x8086
put $pci/0000:00:0b.0/device 0x7d1d
put $pci/0000:00:0b.0/npu_busy_time_us 0
put $pci/0000:00:0b.0/npu_current_frequency_mhz 1400
put $pci/0000:00:0b.0/npu_max_frequency_mhz 1850
put $pci/0000:00:0b.0/npu_memory_utilization 268435456
ln -sfn ../../../bus/pci/drivers/intel_vpu $pci/0000:00:0b.0/driver
mkdir -p sys/class/accel/accel0
ln -sfn ../../../devices/pci0000:00/0000:00:0b.0 sys/class/accel/accel0/device

# ---- a tiny PCI name list -------------------------------------------------------------
mkdir -p usr/share/hwdata
printf '%s\n' "# test list" \
    "1002  Advanced Micro Devices, Inc. [AMD/ATI]" \
    "	15bf  Phoenix1 [Radeon 780M]" \
    "8086  Intel Corporation" \
    "	7d1d  Meteor Lake NPU" \
    "	7d55  Meteor Lake-P [Intel Arc Graphics]" \
    >usr/share/hwdata/pci.ids
