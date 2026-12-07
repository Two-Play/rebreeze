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

**Performance** lists processor, memory, every disk, network connection and
graphics card on the left, each with a small live graph, and shows the chosen
one in detail: usage per core, clock and temperature; memory composition and
swap; active time and read/write rate of a disk; throughput, address and link
speed of a connection; usage, graphics memory, temperature and power of a
graphics card (NVIDIA through `nvidia-smi`, AMD through sysfs). The graphs
scroll on smoothly between two readings and the numbers glide to new values.
Drag a category (or Alt+Up/Down, right-click menu) to reorder the list, and
give each graph its own colour (right-click or Settings); both are kept, and
"Restore default order and colours" undoes them.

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

`apps/taskmanager/tests/run.sh [binary] [folder for screenshots]` opens the
window in a throw-away session and checks the process list (sorting,
groups, search).
