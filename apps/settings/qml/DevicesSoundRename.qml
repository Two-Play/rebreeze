/*
    Level "Rename devices" of the sound page: an own name for each output
    and input. Like KDE's module this uses plasma-pa's rename models,
    which write a WirePlumber rule (PipeWire only); saving restarts the
    sound service, so the names are collected first and saved together.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.volume
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property bool active: false
    spacing: 4
    Layout.fillWidth: true

    // the properties a device's name is read from (all are overridden)
    readonly property var nameKeys: ["node.description", "device.description", "node.nick", "device.name", "alsa.card_name", "alsa.long_card_name"]

    Loader {
        id: models
        active: root.active
        sourceComponent: QtObject {
            readonly property var sinks: DeviceRenameModel { sourceModel: SinkModel {} }
            readonly property var sources: DeviceRenameModel { sourceModel: SourceModel {} }
            readonly property var saver: DeviceRenameSaver { models: [sinks, sources] }
        }
    }
    readonly property var saver: models.item ? models.item.saver : null

    component RenameRow: SettingCard {
        id: row
        required property int index
        required property var model
        property var renameModel
        readonly property string original: model.Description || model.Name || ""
        iconName: "edit-rename"
        title: original
        subtitle: model.HasOverride ? i18n("Own name") : (model.HadOverride ? i18n("Back to the original name after saving") : "")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.TextField {
                id: field
                Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                placeholderText: row.original
                text: row.model.HasOverride ? row.model.PulseProperties["node.description"] || "" : ""
                Accessible.name: i18n("New name for %1", row.original)
                onEditingFinished: {
                    const name = text.trim();
                    if (name === "" || name === row.original) return;
                    const props = row.model.PulseProperties;
                    for (const key of root.nameKeys) props[key] = name;
                    row.model.PulseProperties = props;
                }
            }
            QQC2.ToolButton {
                visible: row.model.HasOverride
                icon.name: "edit-undo"
                onClicked: { row.renameModel.reset(row.renameModel.index(row.index, 0)); field.text = ""; }
                QQC2.ToolTip.text: i18n("Original name")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
    }

    Notice {
        type: "info"
        text: i18n("Saving restarts the sound service. Apps playing sound are interrupted for a moment and may have to be restarted.")
    }
    Notice {
        visible: root.saver && root.saver.error !== ""
        type: "error"
        text: root.saver ? root.saver.error : ""
    }

    SectionLabel { text: i18n("Outputs") }
    Repeater {
        model: models.item ? models.item.sinks : null
        delegate: RenameRow { renameModel: models.item.sinks }
    }
    SectionLabel { text: i18n("Inputs") }
    Repeater {
        model: models.item ? models.item.sources : null
        delegate: RenameRow { renameModel: models.item.sources }
    }
    RowLayout {
        Layout.topMargin: Kirigami.Units.largeSpacing
        Item { Layout.fillWidth: true }
        QQC2.BusyIndicator {
            visible: root.saver && root.saver.busy
            running: visible
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }
        AccentButton {
            text: i18n("Save names")
            icon.name: "document-save"
            enabled: root.saver && root.saver.dirty && !root.saver.busy
            onClicked: root.saver.saveChanges()
        }
    }
}
