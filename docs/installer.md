# Setup assistant

`./setup.sh` opens **ReBreeze Setup**, an installation assistant with a
window instead of command-line options. It looks at the system first, asks a
few questions and then runs the scripts of this folder for you, with a
progress view and their whole output.

<p align="center"><img src="screenshots/setup.png" width="80%" alt="Setup assistant"></p>

```bash
./setup.sh            # build the assistant (first time only) and start it
./setup.sh --dry-run  # click through everything, only show the commands
./setup.sh test       # its tests, in a throw-away session
```

## The pages

| Page | What you choose |
|---|---|
| **Welcome** | Shows Plasma, Klassy, the sound tools, the toolbox and an earlier installation. Once ReBreeze is installed: *change or update* or *remove*. |
| **Appearance** | Dark or light, the accent colour and the sound theme (with a *Listen* button), with a live picture of the desktop. |
| **Desktop** | Animated taskbar, start menu, quick settings, ReBreeze Fluent icons – and, only when wanted, the new centred panel (it replaces all panels). |
| **Apps** | One switch per app. On: installed or updated; off for an installed app: removed. |
| **Summary** | Every step that will run, with its command. |
| **Installing** | The steps with their state and the build's progress, the output, *Sign out now* at the end. |

## What it sets up by itself

- **Choices from the system:** the current accent, light or dark mode,
  sound theme and icon theme are preselected; apps already installed are
  switched on (so they get updated).
- **Only what fits:** the taskbar, start menu and quick settings are offered
  only where the panel has KDE's widget to replace; nothing is asked twice
  (`install.sh --layout --yes`).
- **Default apps** (`tools/default-apps.sh`): pictures open in Photos, music
  and videos in the media player, folders in Files, and the ReBreeze terminal
  becomes the terminal – for the apps chosen.
- **Apps:** Settings, Files, Task Manager, Store, Terminal, Media Player,
  Photos, Notifications, Clock, Calculator, Editor, 3D Viewer, the dialog
  style and the password prompt can be installed; "Remove ReBreeze" also
  takes away the UI gallery if it is installed.
- **File dialog:** with Files chosen, it can become the open and save dialog
  of Firefox, Chromium and Flatpak apps (`./files.sh picker on`).
- **Toolbox:** the assistant and the apps are built in a toolbox. If there is
  none, `setup.sh` offers to create it (about 1 GB, once) with every package
  the apps need.

## Good to know

- A step that fails does not stop the others; the output opens by itself and
  is saved to `~/.cache/rebreeze/setup.log`.
- *Cancel the remaining steps* lets the running script finish – a script is
  never cut off halfway – and skips the rest. The window cannot be closed
  while a step runs.
- The sign-in screen (`./sddm.sh`) needs administrator rights and stays a
  terminal step.
- Without a toolbox: `./install.sh` and the other scripts work as before.
