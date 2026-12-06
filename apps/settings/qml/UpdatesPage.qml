/*
    Own page "Update": everything of the KDE module "Software Update"
    (kcm_updates): installing updates by themselves or by hand, how often
    to update or be reminded, and whether system updates are applied
    while restarting. PlasmaDiscoverUpdates and discoverrc like in the KDE
    module. The updating itself happens in the store app (or Discover);
    when updates wait for a restart, the page offers it.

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
    readonly property bool automatic: get("PlasmaDiscoverUpdates", "Global", "UseUnattendedUpdates", false) === true
    readonly property int interval: Number(get("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", 86400))
    // image based systems (Silverblue, Kinoite) always apply on restart
    readonly property bool mandatoryReboot: Sys.exists("/run/ostree-booted")
    // PackageKit has prepared an offline update for the next restart
    readonly property bool restartPending: { Sys.revision; return Sys.exists("/system-update"); }
    readonly property bool hasStore: Sys.hasProgram("rebreeze-store")
    readonly property string last: {
        const v = String(get("PlasmaDiscoverUpdates", "Global", "LastUnattendedTrigger", ""));
        const p = v.split(",").map(Number);
        if (p.length < 5) return "";
        return Qt.formatDateTime(new Date(Date.UTC(p[0], p[1] - 1, p[2], p[3], p[4])), Qt.locale().dateTimeFormat(Locale.ShortFormat));
    }
    function setAutomatic(on) {
        Sys.write("PlasmaDiscoverUpdates", "Global", "UseUnattendedUpdates", on);
        // automatic updates need an interval: "never" becomes daily, as in KDE
        if (on && interval === -1) Sys.write("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", 86400);
    }

    SettingCard {
        iconName: "system-software-update"
        title: i18n("Look for updates")
        subtitle: page.last !== "" ? i18n("Last automatic update: %1", page.last) : i18n("Apps and the system")
        chevron: false
        AccentButton {
            text: page.hasStore ? i18n("Open Store") : i18n("Open Discover")
            icon.name: "system-software-update"
            onClicked: page.hasStore ? Sys.start("rebreeze-store", ["--updates"]) : Sys.start("plasma-discover", ["--mode", "update"])
        }
    }
    Notice {
        visible: page.restartPending
        type: "info"
        text: i18n("Updates are ready and are installed when the computer restarts.")
        actionText: i18n("Restart now")
        onAction: Sys.call("session", "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", "promptReboot")
    }

    SectionLabel { text: i18n("Installing updates") }
    RadioCard {
        iconName: "update-none"
        title: i18n("Install updates")
        model: [
            { value: false, text: i18n("By hand"), subtitle: i18n("A notification tells you when updates are there") },
            { value: true, text: i18n("By themselves"), subtitle: i18n("Downloaded in the background; apps are updated at once, the system at the next restart") }
        ]
        value: page.automatic
        onActivated: v => page.setAutomatic(v)
    }
    ComboCard {
        iconName: page.automatic ? "view-refresh" : "notifications"
        title: page.automatic ? i18n("Update") : i18n("Remind me of updates")
        model: [
            { value: 86400, text: i18n("Daily") },
            { value: 604800, text: i18n("Weekly") },
            { value: 2592000, text: i18n("Monthly") }
        ].concat(page.automatic ? [] : [{ value: -1, text: i18n("Never") }])
        value: page.interval
        onActivated: v => Sys.write("PlasmaDiscoverUpdates", "Global", "RequiredNotificationInterval", v)
    }
    SwitchCard {
        visible: !page.mandatoryReboot
        iconName: "system-reboot"
        title: i18n("Apply system updates when restarting")
        subtitle: i18n("Recommended: nothing changes while the system runs")
        isOn: page.get("discoverrc", "Software", "UseOfflineUpdates", false) === true
        onSwitched: on => Sys.write("discoverrc", "Software", "UseOfflineUpdates", on)
    }
}
