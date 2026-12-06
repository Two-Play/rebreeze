/*
    Everything about one output or input device of the sound page (one
    inner level): default device, connector (port), profile of its sound
    card, volume, the volume of each channel (balance), and testing it:
    each speaker on its own for outputs, record and play back for
    microphones. All of it applies at once through PipeWire/PulseAudio,
    like in KDE's sound module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.plasma.private.volume
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property var device: null       // Sink or Source
    property bool output: true
    property var cardModel: null    // CardModel of the page
    property var config: null       // GlobalConfig of the page
    spacing: 4
    Layout.fillWidth: true

    readonly property var card: {
        if (!device || !cardModel) return null;
        cardModel.count;
        const role = cardModel.KItemModels.KRoleNames.role("PulseObject");
        for (let i = 0; i < cardModel.rowCount(); ++i) {
            const c = cardModel.data(cardModel.index(i, 0), role);
            if (c && c.index === device.cardIndex) return c;
        }
        return null;
    }
    onDeviceChanged: splitSwitch.wanted = false
    readonly property bool separate: device ? device.channelVolumes.some(v => v !== device.channelVolumes[0]) || splitSwitch.wanted : false

    function portText(port) {
        if (port.availability === Port.Unavailable)
            return port.name === "analog-output-speaker" || port.name === "analog-input-microphone-internal"
                ? i18nc("port", "%1 (not available)", port.description) : i18nc("port", "%1 (unplugged)", port.description);
        return port.description;
    }

    SettingCard {
        iconName: root.device && root.device.default ? "checkmark" : (root.output ? "audio-speakers-symbolic" : "audio-input-microphone-symbolic")
        title: root.output ? i18n("Default output") : i18n("Default input")
        subtitle: root.device && root.device.default ? i18n("Apps play through this device unless you choose another one for them")
                 : i18n("Not the default right now")
        chevron: false
        QQC2.Button {
            visible: root.device && !root.device.default
            text: i18n("Make default")
            onClicked: root.device.default = true
        }
    }
    ComboCard {
        visible: root.device && root.device.ports.length > 1
        iconName: "audio-card"
        title: root.output ? i18n("Connector") : i18n("Input connector")
        subtitle: i18n("Where the sound goes in or out of this device")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: root.device ? root.device.ports.map((p, i) => ({ text: root.portText(p), value: i })) : []
        value: root.device ? root.device.activePortIndex : -1
        onActivated: v => root.device.activePortIndex = v
    }
    ComboCard {
        readonly property var profiles: root.card ? root.card.profiles.filter(p => p.availability === Profile.Available) : []
        visible: profiles.length > 1
        iconName: "configure"
        title: i18n("Profile")
        subtitle: i18n("How the sound card is used, e.g. stereo, surround or with microphone")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: profiles.map(p => ({ text: p.description, value: root.card.profiles.indexOf(p) }))
        value: root.card ? root.card.activeProfileIndex : -1
        onActivated: v => root.card.activeProfileIndex = v
    }

    SectionLabel { text: i18n("Volume") }
    SettingCard {
        iconName: root.device ? AudioIcon.forVolume(Math.round(root.device.volume / PulseAudio.NormalVolume * 100), root.device.muted, root.output ? "audio-volume" : "microphone-sensitivity") : ""
        title: root.output ? i18n("Volume") : i18n("Input level")
        subtitle: root.device && root.device.muted ? i18n("Muted") : ""
        chevron: false
        visible: !root.separate
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            DevicesSoundSlider {
                target: root.device
                volume: root.device ? root.device.volume : 0
                muted: root.device ? root.device.muted : false
                writable: root.device ? root.device.volumeWritable : false
                louder: root.config ? root.config.raiseMaximumVolume : false
                step: root.config ? root.config.volumeStep : 5
                feedbackSink: root.output && root.config && root.config.audioFeedback && root.device ? root.device.index : -1
                onMoved: value => { if (!root.device) return; root.device.volume = value; root.device.muted = value === 0; }
            }
            QQC2.ToolButton {
                icon.name: root.device && root.device.muted ? "audio-volume-muted" : "audio-volume-high"
                checkable: true
                checked: root.device ? root.device.muted : false
                onClicked: root.device.muted = !root.device.muted
                QQC2.ToolTip.text: checked ? i18n("Unmute") : i18n("Mute")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
    }
    SwitchCard {
        id: splitSwitch
        property bool wanted: false
        visible: root.device && root.device.rawChannels.length > 1
        iconName: "view-split-left-right"
        title: i18n("Set each channel on its own")
        subtitle: i18n("Balance between left and right, or every speaker of a surround set")
        isOn: root.separate
        onSwitched: on => {
            wanted = on;
            if (!on) {
                // back to one volume: every channel gets the loudest one
                const v = Math.max(...root.device.channelVolumes);
                root.device.channelVolumes = root.device.channelVolumes.map(() => v);
            }
        }
    }
    Repeater {
        model: root.separate && root.device ? root.device.rawChannels : []
        delegate: SettingCard {
            id: chCard
            required property int index
            required property string modelData
            nested: true
            iconName: "audio-speakers-symbolic"
            title: root.device.channels[index] || modelData
            chevron: false
            DevicesSoundSlider {
                meter: false
                label: chCard.title
                volume: root.device ? root.device.channelVolumes[index] || 0 : 0
                muted: root.device ? root.device.muted : false
                writable: root.device ? root.device.volumeWritable : false
                louder: root.config ? root.config.raiseMaximumVolume : false
                step: root.config ? root.config.volumeStep : 5
                onMoved: value => root.device.setChannelVolume(index, value)
            }
        }
    }

    // ---- Test ---------------------------------------------------------
    SectionLabel { text: i18n("Test") }
    Notice {
        id: testError
        visible: text !== ""
        type: "error"
        text: ""
    }
    SpeakerTest {
        id: tester
        sink: root.output && root.visible ? root.device : null
        onShowErrorMessage: message => testError.text = i18n("The test sound could not be played: %1", message)
    }
    Card {
        visible: root.output
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("Click a speaker to hear a sound from it, so you can check that it sits in the right place.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        GridLayout {
            id: speakers
            objectName: "speakerGrid"
            Layout.alignment: Qt.AlignHCenter
            columns: 3
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.largeSpacing
            // where each speaker stands around the listener: [row, column]
            readonly property var places: ({
                "front-left": [0, 0], "front-center": [0, 1], "front-right": [0, 2], "mono": [0, 1],
                "side-left": [1, 0], "side-right": [1, 2],
                "rear-left": [2, 0], "rear-center": [2, 1], "rear-right": [2, 2], "lfe": [3, 1]
            })
            Kirigami.Icon {
                source: "user-identity"
                Layout.row: 1
                Layout.column: 1
                Layout.alignment: Qt.AlignCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                opacity: 0.4
            }
            Repeater {
                model: root.output && root.device ? root.device.rawChannels : []
                delegate: QQC2.Button {
                    required property int index
                    required property string modelData
                    readonly property var place: speakers.places[modelData] || [4 + Math.floor(index / 3), index % 3]
                    Layout.row: place[0]
                    Layout.column: place[1]
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                    icon.name: modelData === "lfe" ? "audio-speakers-symbolic" : "audio-speakers-symbolic"
                    text: root.device.channels[index] || modelData
                    highlighted: tester.playingChannels.includes(modelData)
                    onClicked: { testError.text = ""; tester.testChannel(modelData); }
                }
            }
        }
    }

    MicrophoneTest {
        id: mic
        onShowErrorMessage: message => testError.text = i18n("Recording did not work: %1", message)
    }
    // stop and forget the recording when the level is left
    onVisibleChanged: if (!visible && !output) { if (mic.recording) mic.stopRecording(); if (mic.playing) mic.stopPlaying(); mic.clearRecording(); }
    Card {
        visible: !root.output
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("Record a few words and play them back to hear how you sound.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                icon.name: mic.recording ? "media-playback-stop" : "media-record"
                text: mic.recording ? i18n("Stop") : i18n("Record")
                enabled: !mic.playing
                onClicked: {
                    testError.text = "";
                    if (mic.recording) { mic.stopRecording(); return; }
                    mic.setSource(root.device);
                    mic.startRecording();
                }
            }
            QQC2.Button {
                icon.name: mic.playing ? "media-playback-stop" : "media-playback-start"
                text: mic.playing ? i18n("Stop") : i18n("Play")
                enabled: mic.hasRecording && !mic.recording
                onClicked: mic.playing ? mic.stopPlaying() : mic.playRecording()
            }
            Item { Layout.fillWidth: true }
        }
        QQC2.ProgressBar {
            visible: mic.recording
            Layout.fillWidth: true
            from: 0
            to: 1
            value: mic.volumeLevel
        }
    }

    SectionLabel { text: i18n("Details") }
    Card {
        Layout.fillWidth: true
        InfoRow { label: i18n("Name"); value: root.device ? root.device.description : "" }
        InfoRow { label: i18n("Internal name"); value: root.device ? root.device.name : "" }
        InfoRow { visible: !!root.card; label: i18n("Sound card"); value: root.card ? (root.card.properties["device.description"] || root.card.name) : "" }
        InfoRow { label: i18n("Channels"); value: root.device ? root.device.channels.join(", ") : "" }
    }
}
