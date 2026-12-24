# Task manager

[← back to the README](../README.md)

![Task manager](screenshots/taskmanager.png)

`apps/taskmanager` is a task manager in the same look as the settings app
(it shares its cards and colours).

**Processes** lists the open apps, background processes and processes of
other users, each app with all its processes in one group (found through the
systemd unit the app runs in), with CPU, memory, disk (read + write, from
`/proc/<pid>/io`) and GPU (DRM fdinfo, on NVIDIA `nvidia-smi pmon`); a
dash where a value cannot be measured, e.g. for other users' processes.
Click a column to sort,
open a group to see its single processes, and end a task with the button, Del
or the right-click menu (Shift+Del ends it immediately; if an app does not
close by itself within 3 s it offers that too).

**Performance** lists processor, memory, every disk, network connection,
graphics card and NPU, the battery, the temperatures and the fans on the
left, each with a small live graph, and shows the chosen one in detail:
graphs, the changing values below them and a list of facts that hardly
change. A category without a device (no battery, no NPU, no fan sensor) is
not shown. The graphs scroll on smoothly between two readings and the
numbers glide to new values. Drag a category (or Alt+Up/Down, right-click
menu) to reorder the list, and give each graph its own colour (right-click
or Settings); both are kept, and "Restore default order and colours" undoes
them.

| Tab | Shows | Read from |
| --- | --- | --- |
| Processor | usage per core, clock, temperature, processes, threads, handles (open files of the processes you may read), up time; base and maximum speed, sockets, cores, logical processors, virtualisation, L1/L2/L3 cache | `/proc/stat`, `/proc/cpuinfo`, `/sys/devices/system/cpu` (topology, cache, cpufreq) |
| Memory | composition and swap; installed, speed (MT/s), slots used, form factor, type, hardware reserved | `/proc/meminfo`; module data from udev's copy of the firmware table (`/run/udev/data/+dmi:id`), else `/sys/firmware/dmi/entries/17-*` where readable, else `/sys/devices/system/memory` |
| Disk | active time, read/write rate; used and free space with a bar for the drive and every partition; model, type (SSD/NVMe/hard disk/USB), system drive | `/proc/diskstats`, `/sys/block`, `/proc/mounts`, `statvfs` |
| Network | throughput, address, link speed | `/proc/net/dev`, `/sys/class/net` |
| GPU | usage, dedicated and shared memory, temperature, power; model, maker, driver and its version | AMD/Intel: sysfs (`/sys/class/drm`), names from `pci.ids`; NVIDIA: `nvidia-smi` |
| NPU | usage (where the driver reports a busy time), speed, memory in use; model, driver | `/sys/class/accel` (Intel `intel_vpu`: `npu_busy_time_us`, …; AMD XDNA has no usage yet) |
| Battery | charge and power draw over time; charging or not, time left, health (full charge compared with design capacity), cycle count, maker, model, technology, voltage | `/sys/class/power_supply` (the files UPower reads; batteries of mice and headsets are left out) |
| Temperatures | a graph per processor (package and hottest core), graphics card, drive (NVMe/SATA) and the other sensors, with every single sensor | `/sys/class/hwmon`, `/sys/class/thermal` |
| Fans | speed in rpm with a graph per fan | `fan*_input` in `/sys/class/hwmon` (a header that never turned and has no name is left out) |

Everything is read as a normal user: what only root may read (for example
`dmidecode`) is never asked for, the value shows "Not available" instead.

- **Ctrl+Shift+Esc** opens it, or brings an open task manager to the front.
- **Always on top**: the pin at the top left (or Ctrl+T) keeps the window
  in front of all others – on Wayland through a short KWin script.
- **Memory warning**: a small watcher without a window
  (`rebreeze-taskmanager --watch`, starts with the session) shows a
  notification when the memory is fuller than 90 % (75–95 % in the
  settings), naming the biggest apps; a click opens the task manager. The
  notification goes away by itself once the memory is below the limit
  again. The task manager window shows the same warning on its pages.

```bash
./taskmanager.sh install     # build, install to ~/.local, set Ctrl+Shift+Esc, start the watcher
./taskmanager.sh run         # build and start from the build folder
./taskmanager.sh uninstall
```

`apps/taskmanager/tests/run.sh [binary of the test build] [folder for screenshots]`
(default `~/.cache/rebreeze/taskmanager-test-build/rebreeze-taskmanager`, see README.md) opens the
window in a throw-away session and checks the process list (sorting,
groups, search) and every performance tab. The hardware tabs read a fake
`/sys`, `/proc` and `/run/udev` made by `tests/fakeroot.sh` (pointed at with
`REBREEZE_TASKMANAGER_ROOT`), whose readings change every second – never the
real battery, sensors or drives. `REBREEZE_TEST_SCHEME=light|dark` and
`REBREEZE_TEST_LANGUAGE=de` choose the colours and the language.
`ctest` in the build folder runs `sensorstest` (battery, temperatures, fans,
NPU, processor and memory facts on the fake tree, an empty tree and files
that cannot be read).
