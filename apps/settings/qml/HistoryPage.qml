/*
    Own page "Activity history": everything of the KDE module "Recent
    Files" (kcm_recentFiles). Whether opened files are remembered (for all
    apps, chosen apps or none), how long, which apps are left out, and
    forgetting the last hour, day or everything. kactivitymanagerd-pluginsrc
    like in the KDE module (kdeglobals for apps that use KRecentDocument);
    forgetting goes to the activity manager over D-Bus.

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
    area: "privacy"
    title: i18n("Activity history")

    // "" = the page; "apps" = which apps are remembered
    property string level: ""
    trail: level !== "" ? [i18n("Apps")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property string rc: "kactivitymanagerd-pluginsrc"
    readonly property string grp: "Plugin-org.kde.ActivityManager.Resources.Scoring"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, grp, key, fallback);
    }
    // 0: all apps, 1: only some apps, 2: nothing
    readonly property int what: Number(get("what-to-remember", 0))
    function setWhat(v) {
        Sys.write(rc, grp, "what-to-remember", v);
        Sys.write("kdeglobals", "RecentDocuments", "UseRecent", v !== 2);
    }
    // with "only some apps": new apps are left out (the list holds the
    // remembered ones) or remembered (the list holds the left-out ones)
    readonly property bool blockedByDefault: get("blocked-by-default", false) === true
    readonly property var allowed: String(get("allowed-applications", "")).split(",").filter(a => a !== "")
    readonly property var blocked: String(get("blocked-applications", "")).split(",").filter(a => a !== "")
    function remembered(app) {
        return blockedByDefault ? allowed.indexOf(app) >= 0 : blocked.indexOf(app) < 0;
    }
    function setRemembered(app, on) {
        const key = blockedByDefault ? "allowed-applications" : "blocked-applications";
        const add = blockedByDefault ? on : !on;
        let list = (blockedByDefault ? allowed : blocked).filter(a => a !== app);
        if (add) list.push(app);
        Sys.write(rc, grp, key, list.join(","));
    }
    // the apps known to the history, plus the ones already in a list
    readonly property var apps: {
        if (level !== "apps") return [];
        const ids = PrivTools.historyApps();
        for (const a of allowed.concat(blocked))
            if (ids.indexOf(a) < 0) ids.push(a);
        return ids.map(id => {
            const info = Sys.appInfo(id);
            return { id: id, name: info && info.name ? info.name : id, icon: info && info.icon ? info.icon : "application-x-executable" };
        }).sort((a, b) => a.name.localeCompare(b.name));
    }

    // activity "" = all activities; what: "h" hours, "d" days, "everything"
    function forget(count, what) {
        forgotten.visible = false;
        page.forgetting = true;
        Sys.callAsync("session", "org.kde.ActivityManager", "/ActivityManager/Resources/Scoring", "org.kde.ActivityManager.ResourcesScoring",
                      "DeleteRecentStats", ["", count, what]);
    }
    property bool forgetting: false
    property string forgetError: ""
    Connections {
        target: Sys
        function onCallFinished(method, ok, message) {
            if (method !== "DeleteRecentStats" || !page.forgetting) return;
            page.forgetting = false;
            page.forgetError = ok ? "" : message;
            forgotten.visible = true;
        }
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        ExpanderCard {
            iconName: "document-open-recent"
            title: i18n("Remember recently used files and apps")
            subtitle: i18n("Shown in the start menu, in Dolphin and in the taskbar menus")
            switchable: true
            expanded: page.what !== 2
            isOn: page.what !== 2
            onSwitched: on => page.setWhat(on ? 0 : 2)
            ComboCard {
                enabled: page.what !== 2
                title: i18n("For which apps")
                comboWidth: Kirigami.Units.gridUnit * 13
                model: [
                    { value: 0, text: i18n("All apps") },
                    { value: 1, text: i18n("Only chosen apps") }
                ]
                value: page.what === 1 ? 1 : 0
                onActivated: v => page.setWhat(v)
            }
            SettingCard {
                visible: page.what === 1
                title: i18n("Choose apps")
                subtitle: page.blockedByDefault ? i18np("%1 app remembered", "%1 apps remembered", page.allowed.length)
                                                : i18np("%1 app left out", "%1 apps left out", page.blocked.length)
                onClicked: page.level = "apps"
            }
        }
        ComboCard {
            enabled: page.what !== 2
            iconName: "view-history"
            title: i18n("Keep the history for")
            model: [
                { value: 1, text: i18n("One month") },
                { value: 2, text: i18n("Two months") },
                { value: 3, text: i18n("Three months") },
                { value: 4, text: i18n("Four months") },
                { value: 6, text: i18n("Six months") },
                { value: 12, text: i18n("One year") },
                { value: 0, text: i18n("Forever") }
            ]
            value: Number(page.get("keep-history-for", 4))
            onActivated: v => Sys.write(page.rc, page.grp, "keep-history-for", v)
        }

        SectionLabel { text: i18n("Clear the history") }
        SettingCard {
            iconName: "edit-clear-history"
            title: i18n("Forget recent files")
            subtitle: i18n("Removes what was opened in the chosen time")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button { text: i18n("Last hour"); onClicked: page.forget(1, "h") }
                QQC2.Button { text: i18n("Last two hours"); onClicked: page.forget(2, "h") }
                QQC2.Button { text: i18n("Last day"); onClicked: page.forget(1, "d") }
            }
        }
        SettingCard {
            iconName: "edit-delete"
            title: i18n("Forget everything")
            subtitle: i18n("Removes the whole history of all activities")
            chevron: false
            QQC2.Button {
                text: i18n("Forget…")
                onClicked: forgetAll.open()
            }
        }
        Notice {
            id: forgotten
            visible: false
            type: page.forgetError === "" ? "positive" : "error"
            text: page.forgetError === "" ? i18n("The history was cleared.") : i18n("The history could not be cleared: %1", page.forgetError)
        }
    }

    // ---- Level: apps --------------------------------------------------
    ColumnLayout {
        visible: page.level === "apps"
        spacing: 4
        Layout.fillWidth: true

        SwitchCard {
            iconName: "list-add"
            title: i18n("Remember new apps too")
            subtitle: i18n("Apps that are not in the list yet")
            isOn: !page.blockedByDefault
            onSwitched: on => {
                // the list changes meaning: keep which apps are remembered
                const keep = page.apps.filter(a => page.remembered(a.id)).map(a => a.id);
                const drop = page.apps.filter(a => !page.remembered(a.id)).map(a => a.id);
                Sys.write(page.rc, page.grp, "blocked-by-default", !on);
                if (on) Sys.write(page.rc, page.grp, "blocked-applications", drop.join(","));
                else Sys.write(page.rc, page.grp, "allowed-applications", keep.join(","));
            }
        }
        SectionLabel { text: i18n("Apps in the history") }
        QQC2.Label {
            visible: page.apps.length === 0
            text: i18n("No app has added anything to the history yet.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.apps
            delegate: SwitchCard {
                required property var modelData
                iconName: modelData.icon
                maskIcon: false
                title: modelData.name
                subtitle: page.remembered(modelData.id) ? i18n("Remembered") : i18n("Left out")
                isOn: page.remembered(modelData.id)
                onSwitched: on => page.setRemembered(modelData.id, on)
            }
        }
    }

    FormDialog {
        id: forgetAll
        title: i18n("Forget everything?")
        acceptText: i18n("Forget")
        destructive: true
        onAccepted: page.forget(0, "everything")
        QQC2.Label {
            text: i18n("All recently used files and apps are removed from the history of every activity. This cannot be undone.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
