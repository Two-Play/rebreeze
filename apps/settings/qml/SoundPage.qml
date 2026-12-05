/*
    Own page "Sound": choose the output and input device on top, below the
    volume with a live level, then the volume of every playing app. Every
    change applies at once (PipeWire/PulseAudio stores it). The full KDE
    module stays reachable.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.plasma.private.volume
import ReBreeze.Settings

QQC2.ScrollView {
    id: page

    signal categoryClicked(string id)
    signal moduleClicked(string id)

    readonly property var sink: PreferredDevice.sink
    readonly property var source: PreferredDevice.source

    function percent(volume) {
        return Math.round(volume / PulseAudio.NormalVolume * 100);
    }

    // Real devices only: no dummy output, no virtual devices, nothing that
    // is unplugged. Streams: no virtual ones and no event sounds.
    component DeviceFilter: KItemModels.KSortFilterProxyModel {
        property bool streams: false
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
            const obj = sourceModel.data(idx, role("PulseObject"));
            if (!obj || obj.virtualDevice)
                return false;
            const ports = obj.ports;
            return !(ports.length === 1 && ports[0].availability === Port.Unavailable);
        }
    }
    DeviceFilter { id: outputs; sourceModel: SinkModel {} }
    DeviceFilter { id: inputs; sourceModel: SourceModel {} }
    DeviceFilter { id: apps; streams: true; sourceModel: SinkInputModel {} }

    contentWidth: availableWidth
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    // A volume slider with the live level drawn under the groove.
    component LevelSlider: ColumnLayout {
        id: ls
        property var target       // a Sink, Source or stream object
        property real volume
        property bool muted
        property bool writable: true
        signal moved(real value)
        spacing: 3
        Layout.preferredWidth: Kirigami.Units.gridUnit * 13

        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Slider {
                id: slider
                Layout.fillWidth: true
                from: PulseAudio.MinimalVolume
                to: ls.volume > PulseAudio.NormalVolume ? PulseAudio.MaximalVolume : PulseAudio.NormalVolume
                value: ls.volume
                enabled: ls.writable
                opacity: ls.muted ? 0.5 : 1
                onMoved: ls.moved(Math.round(value))
                Accessible.name: i18n("Volume")
            }
            QQC2.Label {
                text: i18nc("volume percentage", "%1 %", page.percent(slider.value))
                color: Style.subText
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
            }
        }
        VolumeMonitor {
            id: meter
            target: page.visible && !ls.muted ? ls.target : null
        }
        Rectangle {
            visible: meter.available
            Layout.fillWidth: true
            Layout.rightMargin: Kirigami.Units.gridUnit * 2.2 + Kirigami.Units.smallSpacing
            implicitHeight: 3
            radius: 1.5
            color: Style.cardBorder
            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.min(1, meter.volume)
                color: Style.accent
                Behavior on width { NumberAnimation { duration: Kirigami.Units.shortDuration } }
            }
        }
    }

    component Section: QQC2.Label {
        font.weight: Font.DemiBold
        Layout.topMargin: Kirigami.Units.gridUnit
        Layout.bottomMargin: Kirigami.Units.smallSpacing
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

    ColumnLayout {
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        PageHeader {
            category: Catalog.module("kcm_pulseaudio").category || "hardware"
            title: i18n("Sound")
            onCategoryClicked: id => page.categoryClicked(id)
        }

        // ---- Output -------------------------------------------------------
        Section { text: i18n("Output"); Layout.topMargin: 0 }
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
                LevelSlider {
                    target: page.sink
                    volume: page.sink ? page.sink.volume : 0
                    muted: page.sink ? page.sink.muted : false
                    onMoved: value => { page.sink.volume = value; page.sink.muted = value === 0; }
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

        // ---- Input --------------------------------------------------------
        Section { text: i18n("Input") }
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
                LevelSlider {
                    target: page.source
                    volume: page.source ? page.source.volume : 0
                    muted: page.source ? page.source.muted : false
                    onMoved: value => { page.source.volume = value; page.source.muted = value === 0; }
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

        // ---- Apps ---------------------------------------------------------
        Section { text: i18n("Apps") }
        QQC2.Label {
            visible: apps.count === 0
            text: i18n("No app is playing sound right now.")
            color: Style.subText
        }
        Repeater {
            model: apps
            delegate: SettingCard {
                id: appCard
                required property var model
                readonly property string label: {
                    const parts = [];
                    if (model.Client && model.Client.name && model.Client.name !== "pipewire-media-session")
                        parts.push(model.Client.name);
                    else if (model.Name)
                        parts.push(model.Name);
                    const media = model.Properties["media.name"];
                    if (media && media !== parts[0] && !/playback|audio|stream|alsa|pulse|pipewire/i.test(media))
                        parts.push(media);
                    return parts.join(" · ") || i18n("Unknown app");
                }
                Layout.fillWidth: true
                iconName: model.IconName || "audio-x-generic"
                maskIcon: false
                title: label
                subtitle: model.Corked ? i18n("Paused") : ""
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    LevelSlider {
                        target: appCard.model.PulseObject
                        volume: appCard.model.Volume
                        muted: appCard.model.Muted
                        writable: appCard.model.VolumeWritable
                        visible: appCard.model.HasVolume !== false
                        onMoved: value => { appCard.model.Volume = value; appCard.model.Muted = value === 0; }
                    }
                    QQC2.ToolButton {
                        icon.name: appCard.model.Muted ? "audio-volume-muted" : "audio-volume-high"
                        checkable: true
                        checked: appCard.model.Muted
                        onClicked: appCard.model.Muted = !appCard.model.Muted
                        QQC2.ToolTip.text: checked ? i18n("Unmute") : i18n("Mute")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }

        // ---- More ---------------------------------------------------------
        Section { text: i18n("More") }
        SettingCard {
            visible: !!Catalog.module("kcm_soundtheme").id
            iconName: "preferences-desktop-notification-bell"
            title: i18n("System sounds")
            subtitle: i18n("Sounds for notifications and events")
            onClicked: page.moduleClicked("kcm_soundtheme")
        }
        SettingCard {
            iconName: "configure"
            title: i18n("All settings")
            subtitle: i18n("Profiles, channels and the complete KDE sound module")
            onClicked: page.moduleClicked("kcm_pulseaudio")
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
