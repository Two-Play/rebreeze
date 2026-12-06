/*
    Own page "Update": open Discover to update, install updates by
    itself, apply system updates on restart and how often to be reminded.
    PlasmaDiscoverUpdates and discoverrc like in the KDE module.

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
    area: "update"
    title: i18n("Update")

    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    readonly property string last: {
        const v = String(get("PlasmaDiscoverUpdates", "Global", "LastUnattendedTrigger", ""));
        const p = v.split(",").map(Number);
        if (p.length < 5) return "";
        return Qt.formatDateTime(new Date(Date.UTC(p[0], p[1] - 1, p[2], p[3], p[4])), Qt.locale().dateTimeFormat(Locale.ShortFormat));
    }

    SettingCard {
        iconName: "system-software-update"
        title: i18n("Look for updates")
        subtitle: page.last !== "" ? i18n("Last automatic update: %1", page.last) : i18n("Apps and the system in Discover")
        chevron: false
        QQC2.Button {
            text: i18n("Open Discover")
            icon.name: "plasmadiscover"
            onClicked: Sys.start("plasma-discover", ["--mode", "update"])
        }
    }

    SectionLabel { text: i18n("Automatic updates") }
    SwitchCard {
        iconName: "update-none"
        title: i18n("Install updates by themselves")
        subtitle: i18n("In the background, without asking")
        isOn: page.get("PlasmaDiscoverUpdates", "Global", "UseUnattendedUpdates", false) === true
        onSwitched: on => Sys.write("PlasmaDiscoverUpdates", "Global", "UseUnattendedUpdates", on)
    }
    SwitchCard {
        iconName: "system-reboot"
        title: i18n("Apply system updates when restarting")
        subtitle: i18n("Safer: nothing changes while the system runs")
        isOn: page.get("discoverrc", "Software", "UseOfflineUpdates", false) === true
        onSwitched: on => Sys.write("discoverrc", "Software", "UseOfflineUpdates", on)
    }
    ComboCard {
        iconName: "notifications"
        title: i18n("Remind me of updates")
        model: [
            { value: 86400, text: i18n("Daily") },
            { value: 604800, text: i18n("Weekly") },
            { value: 2592000, text: i18n("Monthly") },
            { value: -1, text: i18n("Never") }
        ]
        value: Number(page.get("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", 604800))
        onActivated: v => Sys.write("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", v)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("The complete KDE module")
        onClicked: page.moduleClicked("kcm_updates")
    }
}
