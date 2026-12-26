/*
    Own page "System sounds" (replaces kcm_soundtheme): sounds on or off
    and the sound theme (kdeglobals [Sounds] like the KDE module), each
    theme with its description, the themes it builds on and buttons to
    preview its typical sounds; installing a theme from a file and
    removing themes the user installed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as QQD
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("System sounds")

    readonly property var themes: {
        DevicesSoundThemes.revision;
        return DevicesSoundThemes.themes().sort((a, b) => (b.id.startsWith("ReBreeze") - a.id.startsWith("ReBreeze")) || a.name.localeCompare(b.name));
    }
    readonly property string current: { Sys.revision; return String(Sys.read("kdeglobals", "Sounds", "Theme", "ocean")); }
    readonly property bool on: { Sys.revision; const v = Sys.read("kdeglobals", "Sounds", "Enable", true); return v === true || v === "true"; }
    function nameOf(id) {
        const t = themes.find(t => t.id === id);
        return t ? t.name : id;
    }
    // the sounds the KDE module offers for a preview: icon, label, names
    readonly property var samples: [
        ["preferences-desktop-notification-bell", i18n("Bell"), ["bell-window-system", "bell"]],
        ["dialog-warning", i18n("Warning"), ["dialog-warning", "dialog-information"]],
        ["message-new", i18n("New message"), ["message-new-instant", "message-new-email"]],
        ["battery-low", i18n("Battery low"), ["battery-caution", "battery-low"]],
        ["device-notifier", i18n("Device plugged in"), ["device-added", "device-removed"]]
    ]
    function preview(theme, names) {
        const file = DevicesSoundThemes.soundFile(theme, names);
        if (file === "") { message.text = i18n("This theme has no such sound."); message.type = "warning"; return; }
        message.text = "";
        if (DevicesSoundThemes.playing === file) DevicesSoundThemes.stop();
        else DevicesSoundThemes.play(file);
    }
    function demo(t) {
        const names = ["theme-demo", "desktop-login", "service-login", "dialog-information"];
        if (t.example) names.unshift(t.example);
        return names;
    }

    SwitchCard {
        iconName: "audio-volume-high"
        title: i18n("Play system sounds")
        subtitle: i18n("For notifications, volume changes, errors and signing in")
        isOn: page.on
        onSwitched: on => Sys.write("kdeglobals", "Sounds", "Enable", on)
    }
    Notice {
        id: message
        visible: text !== ""
        text: ""
    }

    SectionLabel { text: i18n("Sound theme") }
    Repeater {
        model: page.themes
        delegate: ExpanderCard {
            id: row
            required property var modelData
            readonly property bool active: modelData.id === page.current
            objectName: "theme-" + modelData.id
            iconName: active ? "checkmark" : "audio-x-generic"
            title: modelData.name
            subtitle: {
                const parts = [];
                if (active) parts.push(i18n("In use"));
                if (modelData.comment) parts.push(modelData.comment);
                return parts.join(" · ");
            }
            control: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: !row.active
                    text: i18n("Use")
                    onClicked: {
                        Sys.write("kdeglobals", "Sounds", "Theme", row.modelData.id);
                        page.preview(row.modelData.id, page.demo(row.modelData));
                    }
                }
                QQC2.ToolButton {
                    icon.name: "media-playback-start"
                    onClicked: page.preview(row.modelData.id, page.demo(row.modelData))
                    QQC2.ToolTip.text: i18n("Play the theme's sample")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
            SettingCard {
                visible: row.modelData.inherits.length > 0
                iconName: "edit-copy"
                title: i18np("Builds on %2", "Builds on %2", row.modelData.inherits.length, row.modelData.inherits.map(id => page.nameOf(id)).join(", "))
                subtitle: i18n("Sounds this theme lacks come from there")
                chevron: false
            }
            SettingCard {
                iconName: "media-playback-start"
                title: i18n("Listen")
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: page.samples
                        delegate: QQC2.ToolButton {
                            required property var modelData
                            icon.name: modelData[0]
                            onClicked: page.preview(row.modelData.id, modelData[2])
                            QQC2.ToolTip.text: modelData[1]
                            QQC2.ToolTip.visible: hovered
                            Accessible.name: modelData[1]
                        }
                    }
                }
            }
            SettingCard {
                visible: row.modelData.removable
                iconName: "edit-delete"
                title: i18n("Remove theme")
                subtitle: i18n("Installed by you")
                chevron: false
                QQC2.Button {
                    text: i18n("Remove")
                    enabled: !row.active
                    onClicked: { removeDialog.theme = row.modelData; removeDialog.open(); }
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "document-import"
        title: i18n("Install from a file")
        subtitle: i18n("A sound theme packed as .tar.gz, .tar.xz or .zip")
        onClicked: fileDialog.open()
    }

    QQD.FileDialog {
        id: fileDialog
        title: i18n("Choose a sound theme")
        nameFilters: [i18n("Sound themes (*.tar.gz *.tar.bz2 *.tar.xz *.tar.lz *.tar.zst *.zip)")]
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""));
            const ids = DevicesSoundThemes.install(path);
            if (ids.length > 0) {
                message.type = "positive";
                message.text = i18np("Installed “%2”.", "Installed %1 themes: %2", ids.length, ids.map(id => page.nameOf(id)).join(", "));
            } else {
                message.type = "error";
                message.text = DevicesSoundThemes.error();
            }
        }
    }
    FormDialog {
        id: removeDialog
        property var theme: null
        title: i18n("Remove sound theme?")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.theme ? i18n("“%1” will be deleted from your computer.", removeDialog.theme.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        onAccepted: DevicesSoundThemes.remove(theme.id)
    }
}
