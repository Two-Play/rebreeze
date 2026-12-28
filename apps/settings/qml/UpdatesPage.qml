/*
    Own page "Update": everything of the KDE module "Software Update"
    (kcm_updates) and more – automatic updates (separately for system
    packages and Flatpaks), when and how often to look, download only or
    also install, when system updates are installed (right away, at the
    next restart through PackageKit's offline update, or asked each time),
    metered connections, pausing, notifications, the state (last check,
    last install, a restart that is due) and the history of past updates.

    The settings are the ones Discover and the KDE module use where they
    exist (PlasmaDiscoverUpdates: UseUnattendedUpdates,
    RequiredNotificationInterval; discoverrc: UseOfflineUpdates), the rest
    in PlasmaDiscoverUpdates [ReBreeze] (see apps/store/src/updatepolicy.h).
    The updating itself is done by the store and its tray watcher through
    PackageKit, whose polkit rules let the active session update without a
    password: no dnf-automatic, no system timer, nothing that needs root.
    Image based systems (rpm-ostree) keep their own policy in
    /etc/rpm-ostreed.conf, which only root can change: the page shows it.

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

    readonly property string file: "PlasmaDiscoverUpdates"
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read(page.file, group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write(page.file, group, key, value);
        Updates.refresh();
    }
    readonly property bool automatic: get("Global", "UseUnattendedUpdates", false) === true
    readonly property int interval: Number(get("Global", "RequiredNotificationInterval", 86400))
    readonly property bool packages: get("ReBreeze", "SystemPackages", true) === true
    readonly property bool flatpaks: get("ReBreeze", "Flatpaks", true) === true
    readonly property string checkTime: String(get("ReBreeze", "CheckTime", "10:00"))
    readonly property string automaticMode: String(get("ReBreeze", "Automatic", "install"))
    // "now", "restart" or "ask"; without its own key like Discover's UseOfflineUpdates
    readonly property string apply: {
        const own = String(get("ReBreeze", "Apply", ""));
        if (own === "now" || own === "restart" || own === "ask") return own;
        Sys.revision;
        return Sys.read("discoverrc", "Software", "UseOfflineUpdates", false) === true ? "restart" : "now";
    }
    readonly property date pausedUntil: {
        const v = String(get("ReBreeze", "PausedUntil", ""));
        return v === "" ? new Date(NaN) : new Date(v + "T00:00:00");
    }
    readonly property bool paused: !isNaN(pausedUntil.getTime()) && pausedUntil >= today
    readonly property date today: { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
    readonly property bool notifications: get("ReBreeze", "Notifications", true) === true
    readonly property bool securityOnly: get("ReBreeze", "SecurityOnly", false) === true
    readonly property bool hasStore: Sys.hasProgram("rebreeze-store")

    function dateText(d) { return Qt.formatDate(d, Qt.locale().dateFormat(Locale.LongFormat)); }
    function whenText(d) {
        if (!d || isNaN(d.getTime())) return i18n("Never");
        return Qt.formatDateTime(d, Qt.locale().dateTimeFormat(Locale.ShortFormat));
    }
    function isoDate(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function pauseFor(days) {
        set("ReBreeze", "PausedUntil", isoDate(new Date(today.getFullYear(), today.getMonth(), today.getDate() + days)));
    }
    function resume() {
        Sys.reset(page.file, "ReBreeze", "PausedUntil");
        Updates.refresh();
    }
    function setAutomatic(on) {
        set("Global", "UseUnattendedUpdates", on);
        // automatic updates need an interval: "never" becomes daily, as in KDE
        if (on && interval === -1) set("Global", "RequiredNotificationInterval", 86400);
    }
    function setApply(mode) {
        set("ReBreeze", "Apply", mode);
        // Discover knows only on or off: at the restart unless right away
        Sys.write("discoverrc", "Software", "UseOfflineUpdates", mode !== "now");
    }
    // every half hour
    function times() {
        const list = [];
        for (let h = 0; h < 24; ++h)
            for (const m of ["00", "30"]) {
                const t = String(h).padStart(2, "0") + ":" + m;
                list.push({ value: t, text: Qt.formatTime(new Date(2000, 0, 1, h, Number(m)), Qt.locale().timeFormat(Locale.ShortFormat)) });
            }
        if (!list.some(t => t.value === page.checkTime)) list.push({ value: page.checkTime, text: page.checkTime });
        return list;
    }
    readonly property string restartText: Updates.rebootPending ? i18n("Restart required")
        : Updates.restartNeeded === "session" ? i18n("Log out required") : i18n("No restart needed")
    Component.onCompleted: Updates.refresh()

    // "Check now": busy until the time of the last check changes; when it
    // does not within a minute, say so
    property bool checking: false
    property bool checkFailed: false
    property var checkedBefore: null
    // what the last action that failed said (cancelOffline, checkNow)
    property string actionError: ""
    Connections {
        target: Updates
        function onDone(action, error) {
            if (action === "checkNow" && error !== "") { page.checking = false; checkTimeout.stop(); }
            page.actionError = error;
            page.actionFailed = action;
        }
    }
    property string actionFailed: ""
    Timer { id: checkTimeout; interval: 60000; onTriggered: { page.checking = false; page.checkFailed = true; } }
    Connections {
        target: Updates
        function onChanged() {
            if (page.checking && page.checkedSince(page.checkedBefore)) { page.checking = false; checkTimeout.stop(); }
        }
    }
    // later than before by more than the second or two by which a time
    // counted back from "now" (PackageKit's last refresh) moves on its own
    function checkedSince(before) {
        const now = Updates.lastCheck;
        if (!now || isNaN(now)) return false;
        return !before || isNaN(before) || now - before > 5000;
    }
    // the watcher is another process and writes the time when it is done:
    // nothing tells this page, so it looks again while it waits
    Timer { interval: 2000; repeat: true; running: page.checking; onTriggered: Updates.refresh() }
    Notice {
        objectName: "actionError"
        visible: page.actionError !== ""
        Layout.fillWidth: true
        type: "warning"
        text: page.actionFailed === "checkNow" ? i18n("The update watcher could not be reached, so nothing was checked: %1", page.actionError)
            : i18n("That did not work: %1", page.actionError)
    }
    Notice {
        visible: page.checkFailed && page.actionError === ""
        Layout.fillWidth: true
        type: "warning"
        text: i18n("The check did not finish. Is there a connection to the update servers?")
    }

    // ---- the state ---------------------------------------------------------
    SettingCard {
        objectName: "updateStatus"
        iconName: "system-software-update"
        title: Updates.rebootPending ? i18n("Restart to finish the updates") : i18n("Look for updates")
        subtitle: i18n("Last checked: %1", page.whenText(Updates.lastCheck))
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                objectName: "checkNow"
                text: i18n("Check now")
                icon.name: "view-refresh"
                enabled: !page.checking
                onClicked: { page.checkedBefore = Updates.lastCheck; page.checking = true; page.checkFailed = false; page.actionError = ""; checkTimeout.restart(); Updates.checkNow(); }
            }
            QQC2.BusyIndicator { visible: page.checking; running: visible; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
            AccentButton {
                text: page.hasStore ? i18n("Open Store") : i18n("Open Discover")
                icon.name: "system-software-update"
                onClicked: page.hasStore ? Sys.start("rebreeze-store", ["--updates"]) : Sys.start("plasma-discover", ["--mode", "update"])
            }
        }
    }
    Card {
        objectName: "statusFacts"
        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.fillWidth: true
            InfoRow {
                objectName: "lastCheck"
                label: i18n("Last check")
                value: page.whenText(Updates.lastCheck)
            }
            InfoRow {
                objectName: "lastInstall"
                label: i18n("Last installed")
                value: page.whenText(Updates.lastInstall)
            }
            InfoRow {
                objectName: "nextCheck"
                label: i18n("Next check")
                value: page.interval === -1 ? i18n("Never") : page.paused ? i18n("Paused until %1", page.dateText(page.pausedUntil))
                     : page.whenText(Updates.nextCheck)
            }
            InfoRow {
                objectName: "restartState"
                label: i18nc("state: whether a restart is due", "Restart")
                value: page.restartText
            }
        }
    }
    Notice {
        objectName: "rebootNotice"
        visible: Updates.rebootPending || Updates.restartNeeded === "session"
        type: "info"
        text: Updates.offlinePrepared ? i18n("Updates are ready and are installed when the computer restarts.")
            : Updates.rebootPending ? i18n("Installed updates are used after the computer restarts.")
            : i18n("Installed updates of the desktop are used after you log out and in again.")
        actionText: Updates.rebootPending ? i18n("Restart now") : i18n("Log out")
        onAction: Updates.rebootPending ? Updates.restart() : Updates.logout()
    }
    SettingCard {
        objectName: "cancelOffline"
        visible: Updates.offlinePrepared
        iconName: "edit-undo"
        title: i18n("Do not install at the next restart")
        subtitle: i18n("The downloaded updates stay; you can install them later")
        chevron: false
        QQC2.Button {
            text: i18n("Cancel")
            onClicked: { page.actionError = ""; Updates.cancelOffline(); }
        }
    }
    Notice {
        objectName: "pausedNotice"
        visible: page.paused
        type: "warning"
        text: i18n("Updates are paused until %1.", page.dateText(page.pausedUntil))
        actionText: i18n("Resume")
        onAction: page.resume()
    }

    // ---- automatic updates ---------------------------------------------------
    SectionLabel { text: i18n("Automatic updates") }
    SwitchCard {
        objectName: "automatic"
        iconName: "update-none"
        title: i18n("Update automatically")
        subtitle: i18n("In the background, at the time below")
        isOn: page.automatic
        onSwitched: on => page.setAutomatic(on)
    }
    SwitchCard {
        objectName: "automaticPackages"
        visible: page.automatic
        iconName: "package-x-generic"
        title: Updates.atomic ? i18n("System image") : i18n("System packages")
        subtitle: Updates.atomic ? i18n("rpm-ostree; applied at the next restart") : i18n("RPM packages through PackageKit")
        isOn: page.packages
        onSwitched: on => page.set("ReBreeze", "SystemPackages", on)
    }
    SwitchCard {
        objectName: "automaticFlatpaks"
        visible: page.automatic
        iconName: "flatpak-discover"
        title: i18n("Apps (Flatpak)")
        subtitle: i18n("Flathub and other Flatpak sources")
        isOn: page.flatpaks
        onSwitched: on => page.set("ReBreeze", "Flatpaks", on)
    }
    RadioCard {
        objectName: "automaticMode"
        visible: page.automatic
        iconName: "download"
        title: i18n("What happens by itself")
        model: [
            { value: "install", text: i18n("Download and install") },
            { value: "download", text: i18n("Download only"), subtitle: i18n("You install them when it suits you") }
        ]
        value: page.automaticMode
        onActivated: v => page.set("ReBreeze", "Automatic", v)
    }
    Notice {
        visible: Updates.atomic && Updates.ostreePolicy !== ""
        type: "info"
        text: i18n("rpm-ostree's own automatic updates: %1. Only an administrator can change this (AutomaticUpdatePolicy in /etc/rpm-ostreed.conf).",
                   Updates.ostreePolicy === "stage" ? i18n("download and prepare") : Updates.ostreePolicy === "check" ? i18n("only look") : i18n("off"))
    }

    // ---- when ----------------------------------------------------------------
    SectionLabel { text: i18n("Schedule") }
    ComboCard {
        objectName: "interval"
        iconName: "view-calendar"
        title: i18n("How often to check")
        model: [
            { value: 86400, text: i18n("Daily") },
            { value: 604800, text: i18n("Weekly") },
            { value: 2592000, text: i18n("Monthly") }
        ].concat(page.automatic ? [] : [{ value: -1, text: i18n("Never") }])
        value: page.interval
        onActivated: v => page.set("Global", "RequiredNotificationInterval", v)
    }
    ComboCard {
        objectName: "checkTime"
        visible: page.interval !== -1
        iconName: "clock"
        title: i18n("At")
        subtitle: i18n("When the computer is on; else soon after it starts")
        model: page.times()
        value: page.checkTime
        comboWidth: Kirigami.Units.gridUnit * 7
        onActivated: v => page.set("ReBreeze", "CheckTime", v)
    }
    SwitchCard {
        objectName: "metered"
        iconName: "network-wireless-connected-limited"
        title: i18n("Download on metered connections")
        subtitle: Updates.metered ? i18n("The connection now is metered") : i18n("Mobile data and hotspots that count the data")
        isOn: page.get("ReBreeze", "MeteredDownloads", false) === true
        onSwitched: on => page.set("ReBreeze", "MeteredDownloads", on)
    }

    // ---- installing system updates -------------------------------------------
    SectionLabel {
        visible: !Updates.atomic
        text: i18n("Installing system updates")
    }
    RadioCard {
        objectName: "apply"
        visible: !Updates.atomic
        iconName: "system-reboot"
        title: i18n("When to install")
        model: [
            { value: "restart", text: i18n("At the next restart"), subtitle: i18n("Recommended: nothing changes while the system runs") },
            { value: "now", text: i18n("Right away"), subtitle: i18n("A restart is only asked for when an update needs one") },
            { value: "ask", text: i18n("Ask each time"), subtitle: i18n("Automatic updates are only downloaded") }
        ]
        value: page.apply
        onActivated: v => page.setApply(v)
    }

    // ---- pause -----------------------------------------------------------------
    SectionLabel { text: i18n("Pause") }
    SettingCard {
        objectName: "pause"
        iconName: "media-playback-pause"
        title: i18n("Pause updates")
        subtitle: page.paused ? i18n("Paused until %1", page.dateText(page.pausedUntil)) : i18n("No automatic updates and no reminders for a while")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: page.paused ? [] : [7, 14, 28]
                delegate: QQC2.Button {
                    required property int modelData
                    objectName: "pause" + modelData
                    text: i18np("%1 week", "%1 weeks", modelData / 7)
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    QQC2.ToolTip.text: i18n("Until %1", page.dateText(new Date(page.today.getFullYear(), page.today.getMonth(), page.today.getDate() + modelData)))
                    onClicked: page.pauseFor(modelData)
                }
            }
            QQC2.Button {
                objectName: "resume"
                visible: page.paused
                text: i18n("Resume")
                icon.name: "media-playback-start"
                onClicked: page.resume()
            }
        }
    }

    // ---- notifications ---------------------------------------------------------
    SectionLabel { text: i18n("Notifications") }
    SwitchCard {
        objectName: "notifications"
        iconName: "notifications"
        title: i18n("Tell me about updates")
        subtitle: i18n("A notification and the icon in the system tray")
        isOn: page.notifications
        onSwitched: on => page.set("ReBreeze", "Notifications", on)
    }
    SwitchCard {
        objectName: "securityOnly"
        visible: page.notifications
        iconName: "security-high"
        title: i18n("Only for security updates")
        isOn: page.securityOnly
        onSwitched: on => page.set("ReBreeze", "SecurityOnly", on)
    }

    // ---- history -----------------------------------------------------------------
    SectionLabel { text: i18n("History") }
    ExpanderCard {
        id: history
        objectName: "history"
        iconName: "view-history"
        title: i18n("Past updates")
        subtitle: Updates.historyLoading ? i18n("Reading…")
            : Updates.history.length === 0 ? i18n("No updates recorded")
            : i18np("%1 entry, from %2", "%1 entries, from %2", Updates.history.length, Updates.historySource)
        Repeater {
            objectName: "historyEntries"
            model: history.expanded ? Updates.history.slice(0, 30) : []
            delegate: HistoryEntry {}
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    // one past transaction: a click shows its packages
    component HistoryEntry: ColumnLayout {
        id: entry
        required property var modelData
        property bool open: false
        property var packages: modelData.packages || []
        // the list was asked for and has come (or does not exist for this source)
        property bool loaded: modelData.source !== "dnf" || packages.length > 0
        objectName: "historyEntry:" + modelData.id
        spacing: 0
        Layout.fillWidth: true
        Connections {
            target: Updates
            function onPackagesReady(id, list) { if (id === entry.modelData.id && entry.modelData.source === "dnf") { entry.packages = list; entry.loaded = true; } }
        }
        Rectangle {
            implicitHeight: 1
            color: Style.cardBorder
            Layout.fillWidth: true
        }
        QQC2.AbstractButton {
            id: head
            objectName: "historyHead"
            Layout.fillWidth: true
            leftPadding: Kirigami.Units.gridUnit + Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.gridUnit * 0.8
            rightPadding: Kirigami.Units.largeSpacing * 2
            topPadding: Kirigami.Units.smallSpacing * 2
            bottomPadding: Kirigami.Units.smallSpacing * 2
            hoverEnabled: true
            Accessible.role: Accessible.ButtonDropDown
            Accessible.name: kindText.text
            onClicked: {
                entry.open = !entry.open;
                if (entry.open && entry.packages.length === 0 && entry.modelData.source === "dnf") Updates.packagesOf(entry.modelData.id);
            }
            background: Rectangle {
                color: head.down ? Style.cardPressed : head.hovered ? Style.cardHover : "transparent"
            }
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: entry.modelData.ok ? "checkmark-symbolic" : "dialog-error"
                    isMask: entry.modelData.ok
                    color: entry.modelData.ok ? Style.positive : Style.negative
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true
                    QQC2.Label {
                        id: kindText
                        readonly property int n: entry.packages.length > 0 ? entry.packages.length : entry.modelData.count
                        text: entry.modelData.kind === "update" ? i18np("Updated %1 package", "Updated %1 packages", n)
                            : entry.modelData.kind === "install" ? i18np("Installed %1 package", "Installed %1 packages", n)
                            : entry.modelData.kind === "remove" ? i18np("Removed %1 package", "Removed %1 packages", n)
                            : entry.modelData.kind === "downgrade" ? i18np("Downgraded %1 package", "Downgraded %1 packages", n)
                            : i18np("Changed %1 package", "Changed %1 packages", n)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: page.whenText(entry.modelData.when) + (entry.modelData.title ? "  ·  " + entry.modelData.title : "")
                        textFormat: Text.PlainText
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                QQC2.Label {
                    objectName: "historyResult"
                    text: entry.modelData.ok ? i18n("Done") : i18n("Failed")
                    color: entry.modelData.ok ? Style.subText : Style.negative
                    font: Kirigami.Theme.smallFont
                }
                Chevron { open: entry.open }
            }
        }
        ColumnLayout {
            visible: entry.open
            spacing: 2
            Layout.fillWidth: true
            Layout.leftMargin: head.leftPadding + Kirigami.Units.iconSizes.small + Kirigami.Units.largeSpacing
            Layout.rightMargin: head.rightPadding
            Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
            QQC2.Label {
                visible: entry.packages.length === 0
                text: entry.loaded ? i18n("No packages are listed for this entry.") : i18n("Reading…")
                color: Style.subText
            }
            Repeater {
                model: entry.packages.slice(0, 60)
                delegate: RowLayout {
                    required property var modelData
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        textFormat: Text.PlainText
                        text: modelData.version
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            QQC2.Label {
                visible: entry.packages.length > 60
                text: i18n("and %1 more", entry.packages.length - 60)
                color: Style.subText
            }
        }
    }
}
