/*
    One app playing or recording sound on the sound page: its volume with
    the live level, mute, and which device it uses (moving it to another
    output or microphone at once, like KDE's sound module).

    Used as a Repeater delegate over SinkInputModel / SourceOutputModel /
    StreamRestoreModel; `devices` is the model of the devices it may use.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.volume
import ReBreeze.Settings
import ReBreeze.Ui

SettingCard {
    id: card
    required property var model
    property bool output: true
    property var devices: null
    property var config: null
    // the notification sounds (a stream restore entry): no device choice
    property bool events: false

    readonly property string label: {
        if (events) return i18n("Notification sounds");
        const parts = [];
        const client = model.Client;
        if (client && client.name && client.name !== "pipewire-media-session")
            parts.push(client.name);
        else if (model.Name)
            parts.push(model.Name);
        const media = model.Properties ? model.Properties["media.name"] : "";
        if (media && media !== parts[0] && !/^(playback|audio|stream|alsa|pulse|pipewire)/i.test(media))
            parts.push(media);
        return parts.join(" · ") || i18n("Unknown app");
    }
    Layout.fillWidth: true
    iconName: events ? "preferences-desktop-notification-bell" : (model.IconName || (output ? "audio-x-generic" : "audio-input-microphone-symbolic"))
    maskIcon: events
    title: label
    subtitle: !events && model.Corked ? i18n("Paused") : ""
    chevron: false

    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.ComboBox {
            id: target
            visible: !card.events && card.devices && count > 1
            Layout.preferredWidth: Kirigami.Units.gridUnit * 13
            Layout.alignment: Qt.AlignRight
            wheelEnabled: false
            model: card.events ? null : card.devices
            textRole: "Description"
            valueRole: "Index"
            // keep the shown device in step when PipeWire moves the stream
            readonly property int deviceIndex: card.events ? -1 : card.model.DeviceIndex
            onDeviceIndexChanged: currentIndex = indexOfValue(deviceIndex)
            onCountChanged: currentIndex = indexOfValue(deviceIndex)
            Component.onCompleted: currentIndex = indexOfValue(deviceIndex)
            onActivated: card.model.DeviceIndex = currentValue
            Accessible.name: card.output ? i18n("Output of %1", card.label) : i18n("Input of %1", card.label)
        }
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            DevicesSoundSlider {
                target: card.events ? null : card.model.PulseObject
                meter: !card.events
                volume: card.model.Volume
                muted: card.model.Muted
                writable: card.events || card.model.VolumeWritable
                visible: card.model.HasVolume !== false
                louder: card.config ? card.config.raiseMaximumVolume : false
                step: card.config ? card.config.volumeStep : 5
                label: i18n("Volume of %1", card.label)
                onMoved: value => { card.model.Volume = value; card.model.Muted = value === 0; }
            }
            QQC2.ToolButton {
                icon.name: card.model.Muted ? "audio-volume-muted" : "audio-volume-high"
                checkable: true
                checked: card.model.Muted
                onClicked: card.model.Muted = !card.model.Muted
                QQC2.ToolTip.text: checked ? i18n("Unmute") : i18n("Mute")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
    }
}
