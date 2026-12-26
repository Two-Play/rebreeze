/*
    A new recording: the microphone and the format at the top, the time
    large, the live waveform and the level, and the buttons – Mark, the
    big record/stop button, Pause. Markers set while recording are listed
    below.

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
    objectName: "recordPage"

    required property var window
    readonly property bool running: Recorder.state === "recording" || Recorder.state === "paused"
    readonly property bool paused: Recorder.state === "paused"

    function timeText(ms) {
        const t = Math.max(0, Math.floor(ms / 100));
        const tenths = t % 10;
        const s = Math.floor(t / 10);
        const h = Math.floor(s / 3600);
        const m = Math.floor(s / 60) % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return (h > 0 ? h + ":" + pad(m) : pad(m)) + ":" + pad(s % 60) + Qt.locale().decimalPoint + tenths;
    }

    PageTitle {
        title: page.running ? i18n("Recording") : i18n("New recording")
        subtitle: page.window.deviceMissing ? i18n("No microphone found")
                : i18nc("microphone · format", "%1 · %2", page.window.inputDevice.description, formatName(Config.format))
        function formatName(f) {
            return f === "flac" ? "FLAC" : f === "wav" ? "WAV" : f === "mp3" ? "MP3" : "Opus";
        }
        QQC2.ComboBox {
            id: deviceBox
            objectName: "deviceBox"
            enabled: !Recorder.active
            visible: page.window.devices.audioInputs.length > 1
            Accessible.name: i18n("Microphone")
            model: page.window.devices.audioInputs.map(d => ({ text: d.description, value: System.idText(d.id) }))
            textRole: "text"
            valueRole: "value"
            currentIndex: {
                const list = page.window.devices.audioInputs;
                for (let i = 0; i < list.length; ++i)
                    if (System.idText(list[i].id) === System.idText(page.window.inputDevice.id)) return i;
                return 0;
            }
            onActivated: Config.device = currentValue
            Layout.maximumWidth: Kirigami.Units.gridUnit * 14
        }
    }

    Notice {
        objectName: "errorNotice"
        visible: Recorder.error !== ""
        type: "error"
        title: i18n("Recording failed")
        text: Recorder.error
        actionText: i18n("Close")
        onAction: Recorder.clearError()
        Layout.fillWidth: true
    }
    Notice {
        objectName: "noMicrophone"
        visible: page.window.deviceMissing && Recorder.error === ""
        type: "warning"
        title: i18n("No microphone found")
        text: i18n("Connect a microphone or turn one on in the sound settings.")
        Layout.fillWidth: true
    }

    Card {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
        padding: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.largeSpacing

        QQC2.Label {
            objectName: "elapsed"
            text: page.timeText(Recorder.elapsed)
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 3.4
            font.weight: Font.Light
            font.features: { "tnum": 1 }
            color: page.paused ? Style.subText : Style.text
            Layout.alignment: Qt.AlignHCenter
            Accessible.name: i18n("Length: %1", text)
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing
            Rectangle {
                visible: Recorder.state === "recording"
                width: Kirigami.Units.smallSpacing * 2
                height: width
                radius: width / 2
                color: Style.negative
                SequentialAnimation on opacity {
                    running: Recorder.state === "recording"
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                }
            }
            QQC2.Label {
                objectName: "stateLabel"
                text: Recorder.state === "starting" ? i18n("Starting…")
                    : Recorder.state === "saving" ? i18n("Saving…")
                    : Recorder.state === "recording" ? i18n("Recording")
                    : Recorder.quietPause ? i18n("Paused while it is quiet")
                    : Recorder.state === "paused" ? i18n("Paused")
                    : i18n("Ready to record")
                color: Style.subText
            }
        }

        Waveform {
            objectName: "liveWaveform"
            live: true
            peaks: Meter.recent
            playedColor: page.paused ? Style.subText : Style.accent
            barWidth: 3
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 5
        }
        LevelMeter {
            objectName: "levelMeter"
            level: Meter.level
            visible: Meter.available
            Layout.fillWidth: true
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.gridUnit * 1.5
            RoundButton {
                objectName: "markButton"
                iconName: "bookmark-new"
                label: i18n("Add marker (Ctrl+M)")
                enabled: page.running
                onClicked: Recorder.mark()
            }
            RoundButton {
                objectName: "recordButton"
                diameter: Kirigami.Units.gridUnit * 4
                fill: "#d13438"
                glyphColor: "white"
                square: Recorder.active
                iconName: "media-record"
                label: Recorder.active ? i18n("Stop and save (Ctrl+R)") : i18n("Record (Ctrl+R)")
                enabled: !page.window.deviceMissing && Recorder.state !== "starting" && Recorder.state !== "saving"
                onClicked: Recorder.toggle()
            }
            RoundButton {
                objectName: "pauseButton"
                iconName: page.paused ? "media-record" : "media-playback-pause"
                label: page.paused ? i18n("Resume") : i18n("Pause")
                enabled: page.running
                onClicked: Recorder.togglePause()
            }
        }
    }

    QQC2.Label {
        visible: !Meter.available
        text: i18n("The level and the live waveform need PipeWire's pw-record (package pipewire-utils).")
        color: Style.subText
        font: Kirigami.Theme.smallFont
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    SectionLabel {
        text: i18n("Markers")
        visible: Recorder.markers.length > 0
    }
    Flow {
        objectName: "markerList"
        visible: Recorder.markers.length > 0
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Repeater {
            model: Recorder.markers
            Rectangle {
                required property var modelData
                required property int index
                implicitWidth: chip.implicitWidth + Kirigami.Units.largeSpacing * 2
                implicitHeight: chip.implicitHeight + Kirigami.Units.smallSpacing * 2
                radius: height / 2
                color: Style.card
                border.color: Style.cardBorder
                RowLayout {
                    id: chip
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: "flag"
                        isMask: true
                        color: Style.accent
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    QQC2.Label {
                        text: i18n("Marker %1 · %2", index + 1, Library.durationText(modelData))
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }

    QQC2.Label {
        visible: !Recorder.active
        text: i18n("Recordings are saved in %1.", Config.folder)
        textFormat: Text.PlainText
        color: Style.subText
        font: Kirigami.Theme.smallFont
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
