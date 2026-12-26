# Voice recorder

[← back to the README](../README.md)

![Voice recorder](screenshots/recorder.png)

`apps/recorder` (`rebreeze-recorder`) records, plays and trims voice
recordings in the look of the other ReBreeze apps: the recordings on the
left (**New recording** on top, a search, the list newest first, the
settings at the bottom), on the rounded surface beside them a new
recording, the recording chosen in the list, or the settings.

    ./recorder.sh run          # build in the toolbox and start
    ./recorder.sh install      # to ~/.local
    ./recorder.sh uninstall    # the recordings stay
    ./recorder.sh test [shots] # unit test and window test, isolated

## What it does

- **Recording**: the microphone (from the system's list, or its default)
  and the format at the top; the time in tenths, a live waveform and a
  level meter (green, yellow from −12 dB, red from −3 dB); **Mark**, the
  big red record/stop button and **Pause**/**Resume**. Ctrl+R starts and
  stops, Ctrl+M sets a marker.
- **With the window closed** a recording goes on: a tray icon (red while
  it records, a pause symbol while paused) with Pause/Resume, Add marker,
  Stop and save and Show window. Stopping it from the tray saves it,
  shows a notification and ends the app.
- **Formats**: Opus in OGG (the default: small files, good speech), FLAC,
  WAV, and MP3 when the system's QtMultimedia has an MP3 encoder. The
  quality (small, normal, high, best) sets the bit rate of Opus (24–160
  kbit/s) and MP3 (64–256 kbit/s); FLAC and WAV are lossless anyway.
- **Folder**: `~/Recordings` if it exists, otherwise `Recordings` in the
  music folder (XDG), otherwise `~/Recordings`; any folder in the settings.
  Files are called "Recording 2026-12-22 14-03-05.ogg".
- **The list**: name, date ("Today, 14:03"), length and size, a mark for
  markers and transcripts. The search looks at names and transcripts. A
  right click plays, renames, shows the file in the file manager, copies
  it or moves it to the trash. The list follows changes to the folder.
- **Playing**: the waveform (a click or drag seeks; markers as pins), a
  seek bar, 10 s back and ahead (Left/Right), play/pause (Space), the
  speed 0.5× – 2× with the pitch kept, the markers as a list (a click
  plays from there; new ones with **Marker** or M).
- **Rename** (F2), **move to the trash** (Del, KIO: can be restored),
  **share** (copy the file for pasting in a file manager, send it by
  e-mail with the mail program, open it in another app), **show in
  folder**.
- **Editing**: **Edit** shows a bar below the waveform. **Trim** keeps the
  part chosen on the waveform (drag across it, or drag its edges), **Cut
  out** removes it. **Save as copy** writes "Name (edited).ogg"; **Overwrite…**
  changes the recording itself after a confirmation. Markers and the
  waveform move along.
- **Transcript**: only when whisper.cpp (`whisper-cli`) and a model
  (`ggml-*.bin` in `~/.local/share/whisper.cpp/models`, …/whisper.cpp,
  `~/.cache/whisper`, `/usr/share/whisper.cpp/models`, or
  `REBREEZE_WHISPER_MODEL`) are installed; otherwise the feature is
  hidden. The smallest model found is used. Everything runs on this
  computer, never a cloud service. The text can be copied or saved as a
  `.txt` beside the recording.
- **Settings**: microphone, format, quality, folder; **Skip silence**
  (pauses by itself after 1.5 s below −42 dB and goes on above −36 dB);
  **Even out the volume** (after recording, ffmpeg's `dynaudnorm`); the
  own title bar; the keys; which tools were found.
- **Start and stop from anywhere**: `rebreeze-recorder --toggle` starts a
  recording (opening the window) or stops and saves the running one. The
  launcher has it as the action "Start or stop recording", which can get
  a key in the system settings (Keyboard → Shortcuts).

## How it works

- **Recording** is QtMultimedia's `CaptureSession` with an `AudioInput`
  and a `MediaRecorder` (through PipeWire), used from QML: the build
  needs no QtMultimedia headers (the toolbox has none), only the QML
  module at run time (`qt6-qtmultimedia`), like the media player and the
  clock.
- **The level and the live waveform**: `MediaRecorder` hands out no
  samples, so a second, tiny stream of the same microphone is read with
  PipeWire's `pw-record` (16 kHz mono) while a recording runs or pauses –
  never otherwise. Every 50 ms becomes one peak. These peaks are the
  waveform kept with the recording; without `pw-record` there is no live
  level and no skipping silence.
- **Editing uses ffmpeg**, not a native implementation: cutting Opus,
  MP3 or FLAC needs decoding and encoding them, which only codecs can do,
  and the toolbox has no codec headers. ffmpeg (`atrim` for trimming,
  `aselect` for cutting) decodes, keeps the part and encodes it again in
  the file's own format: FLAC and WAV stay lossless, Opus is written at
  128 kbit/s and MP3 at VBR quality 2 so a single edit is not audible.
  The result is written beside the file first (`.Name.editing.ext`) and
  only then renamed into place, so a failed edit changes nothing.
  Without ffmpeg the Edit button and "Even out the volume" are hidden.
- **Kept beside the files** (by path, in `~/.local/share/rebreeze-recorder`):
  `recordings.json` with markers, the exact length and the transcript,
  and `peaks/` with the waveforms. Files from elsewhere get their length
  from `ffprobe` and their waveform from ffmpeg when first shown.
  Renaming and editing move this along.
- Settings in `~/.config/rebreeze-recorderrc` (`[General]`).
- One instance: a second start brings the window up (D-Bus
  `org.kde.rebreeze.recorder`).

## Tests

The tests use the **test build** (`~/.cache/rebreeze/recorder-test-build`, built
by `./recorder.sh test`): only it reads the test switches (`REBREEZE_RECORDER_TEST`, …,
see `apps/common/src/testhooks.h`); the installed program ignores them and
does not contain their names. `tests/run.sh` refuses a build without them.

`./recorder.sh test [shots]` runs a unit test (peaks, markers and
waveforms after trimming and cutting, settings) and the window test
(`apps/recorder/tests/pages.qml`) dark, light and German, each in a
throw-away session (`tests/run.sh`): nested `kwin_wayland --virtual`,
private D-Bus, private XDG folders and runtime folder (with a plain file
`doc`), a test home with its own trash, and **its own sound server**:
PipeWire and WirePlumber with every hardware monitor (ALSA, Bluetooth,
cameras) off, a virtual source "Test microphone" fed with a generated
tone or silence (`tests/feed.py` through `pw-cat`), and a null speaker.
The test fails if the session sees any sound hardware. A stand-in for
`whisper-cli` checks the arguments and writes a fixed text.

It records in every format (codec and length measured with ffprobe),
pauses and resumes (the pause is not in the file), sets markers, skips
silence, evens out the volume, keeps recording with the window closed,
stops with `--toggle`; searches; plays with ±10 s and at 2× and 0.5×
(measured); renames (a taken name is refused); trims to a copy (4 s of
12 s), cuts out (9 s of 12 s) and overwrites after asking (2 s), with the
markers moved along; transcribes; shares; moves to the private trash; and
switches the own title bar.

Only the real desktop can show: a real microphone and its level, the
sound through real speakers, the tray icon in the panel, the mail
program and the file manager opening, and a real whisper.cpp model.
