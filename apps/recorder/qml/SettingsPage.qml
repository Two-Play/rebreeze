/*
    The settings as cards, like every ReBreeze app: the microphone, the
    format and its quality, the folder; skipping silence and evening out
    the volume; the own title bar; the keys, the shortcut for starting
    and stopping from anywhere, what the editing and the transcript use;
    and what the app is.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Recorder
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "settingsPage"

    required property var window

    PageTitle {
        title: i18n("Settings")
    }

    SectionLabel { text: i18n("Recording"); first: true }
    ComboCard {
        objectName: "deviceCard"
        iconName: "audio-input-microphone"
        title: i18n("Microphone")
        subtitle: Recorder.active ? i18n("Can be changed after this recording") : ""
        enabled: !Recorder.active
        comboWidth: Kirigami.Units.gridUnit * 14
        model: {
            const list = [{ text: i18n("The system's default"), value: "" }];
            for (const d of page.window.devices.audioInputs) list.push({ text: d.description, value: System.idText(d.id) });
            return list;
        }
        value: Config.device
        onActivated: v => Config.device = v
    }
    ComboCard {
        objectName: "formatCard"
        iconName: "audio-x-generic"
        title: i18n("Format")
        subtitle: Config.format === "opus" ? i18n("Small files with good sound, for speech the best choice")
                : Config.format === "flac" ? i18n("Lossless, about half the size of WAV")
                : Config.format === "wav" ? i18n("Lossless and uncompressed: large files")
                : i18n("Plays everywhere")
        enabled: !Recorder.active
        model: {
            const list = [{ text: i18n("Opus (OGG)"), value: "opus" }, { text: "FLAC", value: "flac" }, { text: "WAV", value: "wav" }];
            if (page.window.mp3Available) list.push({ text: "MP3", value: "mp3" });
            return list;
        }
        value: Config.format
        onActivated: v => Config.format = v
    }
    ComboCard {
        objectName: "qualityCard"
        iconName: "games-highscores"
        title: i18n("Quality")
        readonly property bool lossy: Config.format === "opus" || Config.format === "mp3"
        subtitle: lossy ? i18n("%1 kbit/s", Config.bitRate(Config.format, Config.quality) / 1000)
                        : i18n("Lossless formats keep every detail")
        enabled: lossy && !Recorder.active
        model: [{ text: i18n("Small files"), value: 0 }, { text: i18n("Normal"), value: 1 },
                { text: i18n("High"), value: 2 }, { text: i18n("Best"), value: 3 }]
        value: Config.quality
        onActivated: v => Config.quality = v
    }
    PathCard {
        objectName: "folderCard"
        iconName: "folder-sound"
        title: i18n("Folder")
        subtitle: Config.folder
        path: Config.folder
        folder: true
        onPicked: p => Config.folder = p
    }

    SectionLabel { text: i18n("While recording") }
    SwitchCard {
        objectName: "skipSilenceCard"
        iconName: "media-playback-pause"
        title: i18n("Skip silence")
        subtitle: Meter.available ? i18n("Pauses by itself while it is quiet and goes on when someone speaks")
                                  : i18n("Needs PipeWire's pw-record (package pipewire-utils)")
        enabled: Meter.available
        isOn: Config.skipSilence
        onSwitched: on => Config.skipSilence = on
    }
    SwitchCard {
        objectName: "autoGainCard"
        iconName: "audio-volume-high"
        title: i18n("Even out the volume")
        subtitle: Editor.canEdit ? i18n("After recording, quiet and loud parts are brought to a similar level")
                                 : i18n("Needs ffmpeg")
        enabled: Editor.canEdit
        isOn: Config.autoGain
        onSwitched: on => Config.autoGain = on
    }

    SectionLabel { text: i18n("Appearance") }
    SwitchCard {
        objectName: "titleBarCard"
        iconName: "window"
        title: i18n("Own title bar")
        subtitle: i18n("The recorder draws its title bar with rounded corners, instead of the system's")
        isOn: Config.ownTitleBar
        // after the click: the window is made anew with the other frame
        onSwitched: on => Qt.callLater(() => Config.ownTitleBar = on)
    }

    SectionLabel { text: i18n("Keyboard") }
    Card {
        objectName: "shortcuts"
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: [
                { label: i18n("Start or stop recording"), value: "Ctrl+R" },
                { label: i18n("Add a marker while recording"), value: "Ctrl+M" },
                { label: i18n("Play or pause, 10 seconds back or ahead"), value: i18n("Space, Left, Right") },
                { label: i18n("Rename, move to trash"), value: i18n("F2, Del") },
                { label: i18n("Search"), value: "Ctrl+F" }]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    text: parent.modelData.label
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 3
                }
                QQC2.Label {
                    text: parent.modelData.value.replace(/Ctrl/g, i18nc("the Control key", "Ctrl"))
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 2
                }
            }
        }
    }
    SettingCard {
        objectName: "globalShortcut"
        iconName: "preferences-desktop-keyboard-shortcut"
        title: i18n("Start and stop from anywhere")
        subtitle: i18n("Give the action “Start or stop recording” of the voice recorder a shortcut in the system settings (Keyboard → Shortcuts → Add application), or run “rebreeze-recorder --toggle”.")
        chevron: false
    }

    SectionLabel { text: i18n("Tools on this computer") }
    SettingCard {
        objectName: "editTool"
        iconName: Editor.canEdit ? "dialog-ok" : "dialog-warning"
        title: Editor.canEdit ? i18n("Editing is available") : i18n("Editing needs ffmpeg")
        subtitle: i18n("Trimming and cutting decode the recording with ffmpeg and save it again in its own format. Lossless formats stay lossless.")
        chevron: false
    }
    SettingCard {
        objectName: "transcribeTool"
        iconName: Editor.canTranscribe ? "dialog-ok" : "documentinfo"
        title: Editor.canTranscribe ? i18n("Transcripts are available") : i18n("Transcripts need whisper.cpp")
        subtitle: Editor.canTranscribe ? i18n("whisper.cpp with the model %1 writes down what was said, on this computer.", Editor.model)
                : i18n("Install whisper.cpp (whisper-cli) and a model (ggml-base.bin in ~/.local/share/whisper.cpp/models) to get transcripts. Everything stays on this computer.")
        chevron: false
    }

    SectionLabel { text: i18n("About") }
    SettingCard {
        iconName: "audio-input-microphone"
        maskIcon: false
        title: i18n("Voice Recorder")
        subtitle: i18n("ReBreeze voice recorder, version %1. Records, plays and trims voice recordings.", Qt.application.version)
        chevron: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
