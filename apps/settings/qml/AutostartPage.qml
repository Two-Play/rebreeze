/*
    Own page "Autostart": the apps that start with the session, each with
    a switch (a turned-off entry stays, marked Hidden like the KDE module
    does it). Adding apps and scripts is left to the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "apps"
    title: i18n("Autostart")

    readonly property string dir: Sys.configPath() + "/autostart"
    readonly property var entries: {
        Sys.revision;
        return Sys.listDir(dir, "*.desktop")
            .map(f => Object.assign({ path: dir + "/" + f }, Sys.desktopFile(dir + "/" + f)))
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    QQC2.Label {
        text: i18n("Apps that start when you log in. Fewer apps make the start faster.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    QQC2.Label {
        visible: page.entries.length === 0
        text: i18n("No app starts automatically.")
        color: Style.subText
    }
    Repeater {
        model: page.entries
        delegate: SwitchCard {
            required property var modelData
            iconName: modelData.icon || "application-x-executable"
            maskIcon: false
            title: modelData.name
            subtitle: isOn ? i18n("Starts at login") : i18n("Off")
            isOn: !modelData.hidden
            onSwitched: on => Sys.write(modelData.path, "Desktop Entry", "Hidden", !on)
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Add apps and scripts, system services and the complete KDE module")
        onClicked: page.moduleClicked("kcm_autostart")
    }
}
