/*
    Own page "Sound" (replaces KDE's kcm_pulseaudio): output and input
    device on top with their volume and live level, then every app that
    plays or records sound (volume and which device it uses). Inner
    levels: one device (connector, profile, channels/balance, speaker and
    microphone test), all devices and sound cards (incl. unplugged and
    virtual ones, card profiles), volume and feedback options (150 %,
    step, feedback sound, pop-ups, combined output, switching to new
    devices) and renaming devices (PipeWire). Every change applies at
    once through PipeWire/PulseAudio; the options are kept in plasmaparc
    like KDE does (GlobalConfig of plasma-pa).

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

OwnPage {
    id: page
    area: "system"
    title: i18n("Sound")

    readonly property var sink: PreferredDevice.sink
    readonly property var source: PreferredDevice.source

    // "" = the page; "device": one device (page.device, page.deviceOutput);
    // "devices": all devices and cards; "options"; "rename"
    property string level: ""
    property var device: null
    property bool deviceOutput: true
    readonly property var levelTitles: ({ devices: i18n("All devices"), options: i18n("Volume and feedback"), rename: i18n("Rename devices") })
    property string fromLevel: ""   // the device level opened from "devices"
    trail: {
        if (level === "device") {
            const name = device ? device.description : "";
            return fromLevel === "devices" ? [levelTitles.devices, name] : [name];
        }
        return level !== "" ? [levelTitles[level]] : [];
    }
    function goToLevel(index) {
        if (index === 0) { level = ""; fromLevel = ""; }
        else if (index === 1 && fromLevel === "devices") { level = "devices"; fromLevel = ""; }
    }
    function openDevice(dev, output) {
        fromLevel = level;
        device = dev;
        deviceOutput = output;
        level = "device";
    }
    onLevelChanged: contentItem.contentY = 0

    function percent(volume) { return Math.round(volume / PulseAudio.NormalVolume * 100); }

    GlobalConfig { id: config }
    ModuleManager { id: modules }
    CardModel { id: cards }
    SinkModel { id: allSinks }
    SourceModel { id: allSources }

    // Real devices only: no dummy output, no virtual devices, nothing that
    // is unplugged. Streams: no virtual ones and no event sounds.
    component DeviceFilter: KItemModels.KSortFilterProxyModel {
        property bool streams: false
        property bool all: false
        filterRowCallback: function (row, parent) {
            const idx = sourceModel.index(row, 0, parent);
            const role = name => sourceModel.KItemModels.KRoleNames.role(name);
            if (streams) {
                if (sourceModel.data(idx, role("VirtualStream")))
                    return false;
                const client = sourceModel.data(idx, role("Client"));
                return !client || client.name !== "libcanberra";
            }
            if (sourceModel.data(idx, role("Name")) === "auto_null")
                return false;
            if (all) return true;
            const obj = sourceModel.data(idx, role("PulseObject"));
            if (!obj || obj.virtualDevice)
                return false;
            const ports = obj.ports;
            return !(ports.length === 1 && ports[0].availability === Port.Unavailable);
        }
    }
    DeviceFilter { id: outputs; sourceModel: allSinks }
    DeviceFilter { id: inputs; sourceModel: allSources }
    DeviceFilter { id: outputsAll; all: true; sourceModel: allSinks }
    DeviceFilter { id: inputsAll; all: true; sourceModel: allSources }
    DeviceFilter { id: playback; streams: true; sourceModel: SinkInputModel {} }
    DeviceFilter { id: recording; streams: true; sourceModel: SourceOutputModel {} }
    KItemModels.KSortFilterProxyModel {
        id: eventSounds
        sourceModel: StreamRestoreModel {}
        filterRowCallback: (row, parent) => sourceModel.data(sourceModel.index(row, 0, parent), sourceModel.KItemModels.KRoleNames.role("Name")) === "sink-input-by-media-role:event"
    }

    // the sound server went away (crashed, restarted): say so instead of
    // showing empty lists; plasma-pa reconnects by itself for a while
    Timer { id: startDelay; interval: 800; running: true }
    Notice {
        visible: !startDelay.running && Context.state !== Context.State.Ready
        type: "warning"
        text: Context.autoConnecting ? i18n("No connection to the sound server. Trying to reconnect…")
                                     : i18n("No connection to the sound server.")
        actionText: Context.autoConnecting ? "" : i18n("Retry")
        onAction: Context.reconnectDaemon()
    }

    // Tiles for all devices of a model; a click makes one the default.
    component DeviceGrid: GridLayout {
        id: grid
        property var model
        property string iconName
        columns: Math.max(1, Math.min(3, Math.floor(width / (Kirigami.Units.gridUnit * 13))))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: grid.model
            delegate: DeviceTile {
                required property var model
                readonly property var port: model.Ports && model.ActivePortIndex >= 0 ? model.Ports[model.ActivePortIndex] : null
                Layout.preferredWidth: 1
                iconName: grid.iconName
                title: model.Description
                subtitle: port && port.description !== model.Description ? port.description : ""
                current: model.PulseObject.default
                onClicked: model.PulseObject.default = true
            }
        }
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Output"); first: true }
        DeviceGrid { model: outputs; iconName: "audio-speakers-symbolic" }
        QQC2.Label {
            visible: outputs.count === 0
            text: i18n("No output device found.")
            color: Style.subText
        }
        SettingCard {
            visible: !!page.sink
            Layout.topMargin: Kirigami.Units.smallSpacing
            iconName: page.sink ? AudioIcon.forVolume(page.percent(page.sink.volume), page.sink.muted, "audio-volume") : "audio-volume-high"
            title: i18n("Volume")
            subtitle: page.sink ? page.sink.description : ""
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                DevicesSoundSlider {
                    target: page.sink
                    volume: page.sink ? page.sink.volume : 0
                    muted: page.sink ? page.sink.muted : false
                    louder: config.raiseMaximumVolume
                    step: config.volumeStep
                    feedbackSink: config.audioFeedback && page.sink ? page.sink.index : -1
                    onMoved: value => { if (!page.sink) return; page.sink.volume = value; page.sink.muted = value === 0; }
                }
                QQC2.ToolButton {
                    icon.name: page.sink && page.sink.muted ? "audio-volume-muted" : "audio-volume-high"
                    checkable: true
                    checked: page.sink ? page.sink.muted : false
                    onClicked: page.sink.muted = !page.sink.muted
                    QQC2.ToolTip.text: checked ? i18n("Unmute") : i18n("Mute")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        SettingCard {
            visible: !!page.sink
            iconName: "configure"
            title: i18n("Output device settings")
            subtitle: i18n("Connector, profile, balance and speaker test")
            onClicked: page.openDevice(page.sink, true)
        }

        SectionLabel { text: i18n("Input") }
        DeviceGrid { model: inputs; iconName: "audio-input-microphone-symbolic" }
        QQC2.Label {
            visible: inputs.count === 0
            text: i18n("No microphone found.")
            color: Style.subText
        }
        SettingCard {
            visible: !!page.source
            Layout.topMargin: Kirigami.Units.smallSpacing
            iconName: page.source ? AudioIcon.forVolume(page.percent(page.source.volume), page.source.muted, "microphone-sensitivity") : "audio-input-microphone"
            title: i18n("Microphone level")
            subtitle: i18n("Speak to see the level move")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                DevicesSoundSlider {
                    target: page.source
                    volume: page.source ? page.source.volume : 0
                    muted: page.source ? page.source.muted : false
                    louder: config.raiseMaximumVolume
                    step: config.volumeStep
                    onMoved: value => { if (!page.source) return; page.source.volume = value; page.source.muted = value === 0; }
                }
                QQC2.ToolButton {
                    icon.name: page.source && page.source.muted ? "microphone-sensitivity-muted" : "microphone-sensitivity-high"
                    checkable: true
                    checked: page.source ? page.source.muted : false
                    onClicked: page.source.muted = !page.source.muted
                    QQC2.ToolTip.text: checked ? i18n("Unmute") : i18n("Mute")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        SettingCard {
            visible: !!page.source
            iconName: "configure"
            title: i18n("Input device settings")
            subtitle: i18n("Connector, profile, channels and microphone test")
            onClicked: page.openDevice(page.source, false)
        }

        SectionLabel { text: i18n("Apps playing sound") }
        Repeater {
            model: eventSounds
            delegate: DevicesSoundStream { events: true; config: config }
        }
        QQC2.Label {
            visible: playback.count === 0
            text: i18n("No app is playing sound right now.")
            color: Style.subText
        }
        Repeater {
            model: playback
            delegate: DevicesSoundStream { output: true; devices: outputs; config: config }
        }
        SectionLabel { visible: recording.count > 0; text: i18n("Apps recording sound") }
        Repeater {
            model: recording
            delegate: DevicesSoundStream { output: false; devices: inputs; config: config }
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "audio-card"
            title: i18n("All devices")
            subtitle: i18n("Unplugged and virtual devices, sound card profiles")
            onClicked: page.level = "devices"
        }
        SettingCard {
            iconName: "audio-volume-high"
            title: i18n("Volume and feedback")
            subtitle: i18n("Louder than 100 %, volume step, pop-ups, combined output")
            onClicked: page.level = "options"
        }
        SettingCard {
            iconName: "edit-rename"
            title: i18n("Rename devices")
            subtitle: i18n("Give outputs and inputs names you recognise")
            onClicked: page.level = "rename"
        }
        SettingCard {
            iconName: "preferences-desktop-notification-bell"
            title: i18n("System sounds")
            subtitle: i18n("Sounds for notifications and events")
            onClicked: page.moduleClicked("@sounds")
        }
    }

    // ---- Level: one device --------------------------------------------
    DevicesSoundDevice {
        visible: page.level === "device"
        device: page.level === "device" ? page.device : null
        output: page.deviceOutput
        cardModel: cards
        config: config
    }

    // ---- Level: all devices and cards -----------------------------------
    component DeviceRow: SettingCard {
        required property var model
        property bool output: true
        readonly property var obj: model.PulseObject
        readonly property bool unplugged: model.Ports && model.Ports.length === 1 && model.Ports[0].availability === Port.Unavailable
        iconName: obj && obj.default ? "checkmark" : (output ? "audio-speakers-symbolic" : "audio-input-microphone-symbolic")
        title: model.Description || model.Name
        subtitle: {
            const parts = [];
            if (obj && obj.default) parts.push(i18n("Default"));
            if (obj && obj.virtualDevice) parts.push(i18n("Virtual"));
            if (unplugged) parts.push(i18n("Unplugged"));
            if (model.Muted) parts.push(i18n("Muted"));
            else parts.push(i18nc("volume percentage", "%1 %", page.percent(model.Volume)));
            return parts.join(" · ");
        }
        onClicked: page.openDevice(obj, output)
    }
    ColumnLayout {
        visible: page.level === "devices"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Outputs"); first: true }
        Repeater {
            model: page.level === "devices" ? outputsAll : null
            delegate: DeviceRow { output: true }
        }
        SectionLabel { text: i18n("Inputs") }
        Repeater {
            model: page.level === "devices" ? inputsAll : null
            delegate: DeviceRow { output: false }
        }
        SectionLabel { text: i18n("Sound cards") }
        QQC2.Label {
            text: i18n("Choose “Off” to turn a card off, or another profile to turn it back on.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Repeater {
            model: page.level === "devices" ? cards : null
            delegate: ComboCard {
                required property int index
                readonly property var card: cards.data(cards.index(index, 0), cards.KItemModels.KRoleNames.role("PulseObject"))
                iconName: "audio-card"
                title: card.properties["device.description"] || card.name
                subtitle: card.profiles[card.activeProfileIndex] && card.profiles[card.activeProfileIndex].name === "off" ? i18n("Off") : ""
                comboWidth: Kirigami.Units.gridUnit * 14
                model: card.profiles.map((p, i) => ({ text: p.availability === Profile.Available ? p.description : i18nc("profile", "%1 (not available)", p.description), value: i }))
                value: card.activeProfileIndex
                onActivated: v => card.activeProfileIndex = v
            }
        }
    }

    // ---- Level: volume and feedback ---------------------------------------
    ColumnLayout {
        visible: page.level === "options"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Volume"); first: true }
        SwitchCard {
            iconName: "audio-volume-high"
            title: i18n("Allow louder than 100 %")
            subtitle: i18n("Volume up to 150 %; the sound may distort")
            isOn: config.raiseMaximumVolume
            enabled: !config.isRaiseMaximumVolumeImmutable
            onSwitched: on => { config.raiseMaximumVolume = on; config.save(); }
        }
        SpinCard {
            iconName: "audio-volume-medium"
            title: i18n("Volume step")
            subtitle: i18n("How much the volume keys change the volume")
            from: 1
            to: 100
            suffix: " %"
            value: config.volumeStep
            enabled: !config.isVolumeStepImmutable
            onChanged: v => { config.volumeStep = v; config.save(); }
        }
        SwitchCard {
            iconName: "preferences-desktop-notification-bell"
            title: i18n("Play a sound when the volume changes")
            subtitle: i18n("A short click to hear the new volume")
            isOn: config.audioFeedback
            enabled: !config.isAudioFeedbackImmutable
            onSwitched: on => { config.audioFeedback = on; config.save(); }
        }

        SectionLabel { text: i18n("Show a pop-up when") }
        Repeater {
            model: [
                ["volumeOsd", i18n("The volume changes"), "audio-volume-high"],
                ["microphoneSensitivityOsd", i18n("The microphone level changes"), "audio-input-microphone"],
                ["muteOsd", i18n("Sound or microphone is muted or unmuted"), "audio-volume-muted"],
                ["pushToTalkOsd", i18n("Push to talk is used"), "audio-input-microphone"],
                ["mutedMicrophoneReminderOsd", i18n("An app starts using a muted microphone"), "microphone-sensitivity-muted"],
                ["defaultOutputDeviceOsd", i18n("The default output device changes"), "audio-speakers-symbolic"]
            ]
            delegate: SwitchCard {
                required property var modelData
                iconName: modelData[2]
                title: modelData[1]
                isOn: config[modelData[0]]
                onSwitched: on => { config[modelData[0]] = on; config.save(); }
            }
        }

        SectionLabel { visible: modules.settingsSupported; text: i18n("Devices") }
        Notice {
            visible: modules.settingsSupported && !modules.configModuleLoaded
            type: "warning"
            text: i18n("These need the sound server module “%1”, which is not loaded.", modules.configModuleName)
        }
        SwitchCard {
            visible: modules.settingsSupported
            enabled: modules.configModuleLoaded
            iconName: "audio-card"
            title: i18n("Combined output")
            subtitle: i18n("An extra output that plays on all sound cards at the same time")
            isOn: modules.combineSinks
            onSwitched: on => modules.combineSinks = on
        }
        SwitchCard {
            visible: modules.settingsSupported
            enabled: modules.configModuleLoaded
            iconName: "audio-headphones"
            title: i18n("Switch to new devices")
            subtitle: i18n("Move all playing apps to an output as soon as it is plugged in")
            isOn: modules.switchOnConnect
            onSwitched: on => modules.switchOnConnect = on
        }
    }

    // ---- Level: rename devices ----------------------------------------
    DevicesSoundRename {
        visible: page.level === "rename"
        active: page.level === "rename"
    }
}
