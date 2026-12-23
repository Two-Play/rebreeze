# Media player

[← back to the README](../README.md)

![Media player](screenshots/mediaplayer.png)

`apps/mediaplayer` plays music and videos with a library, a play queue
and a playing view, built from the same parts as the other ReBreeze apps.

- **Library**: the songs and videos of the music and video folders (the XDG
  folders, more can be added in the settings), read in the background with
  KFileMetaData. Music has the tabs *Songs*, *Albums* and *Artists*; a click
  on an album or artist shows its songs. Covers come from the files
  themselves or a `cover.jpg`/`folder.jpg` beside them, videos show a frame
  (KIO previews). The search at the top filters the library.
- **Play queue**: what plays and what comes next; move entries with
  Alt+Up/Down or the right-click menu, Del removes them. The queue is kept
  for the next start (can be turned off).
- **Control bar** along the bottom: shuffle, previous, 10 s back, play/pause,
  10 s forward, next, repeat (off / all / this one), time line, volume, full
  screen and a menu with *Open files…* and *Open folder…*.
- **Playing view**: a video fills it; for music the big cover over a blurred
  copy of it. Double click or F11 switches full screen, where the bar comes
  up when the pointer moves.
- **Open**: files and folders on the command line
  (`rebreeze-mediaplayer song.flac ~/Music/Album`), dropped on the window, or
  with *Open with* – the start menu entry lists the audio and video types. A
  second start hands its files to the open window.
- **Plasma media controls** (MPRIS, `org.mpris.MediaPlayer2.rebreeze_mediaplayer`):
  the tray, lock screen and media keys show and control what plays.

Keys: Space play/pause, Left/Right skip, Ctrl+Left/Right previous/next,
Ctrl+Up/Down volume, M mute, F11 full screen, Ctrl+O open, Ctrl+F search,
Ctrl+1…5 the pages.

Playback uses QtMultimedia (the FFmpeg backend of Qt), used only from QML:
the build needs no QtMultimedia headers, the program needs the
`qt6-qtmultimedia` package on the host.

```bash
./mediaplayer.sh install     # build in the toolbox, install to ~/.local
./mediaplayer.sh run [files] # start it from the build folder
./mediaplayer.sh uninstall
```

`apps/mediaplayer/tests/run.sh` makes test songs and videos with ffmpeg and
drives the window in a throw-away session (nested KWin, private D-Bus bus –
MPRIS is checked there –, no sound device); `REBREEZE_TEST_SCHEME=light|dark`
and `REBREEZE_TEST_LANGUAGE=de` choose the look and language.
