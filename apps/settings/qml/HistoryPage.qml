/*
    Own page "Activity history": whether recently used files and apps are
    remembered (start menu, "Recent" places, jump lists) and for how long.
    kactivitymanagerd-pluginsrc and kdeglobals like in the KDE module.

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

    readonly property string rc: "kactivitymanagerd-pluginsrc"
    readonly property string grp: "Plugin-org.kde.ActivityManager.Resources.Scoring"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, grp, key, fallback);
    }
    // 0: remember everything, 2: nothing (1: only some apps, set in the KDE module)
    readonly property int what: Number(get("what-to-remember", 0))

    SwitchCard {
        iconName: "document-open-recent"
        title: i18n("Remember recently used files and apps")
        subtitle: i18n("Shown in the start menu, in Dolphin and in the taskbar menus")
        isOn: page.what !== 2
        onSwitched: on => {
            Sys.write(page.rc, page.grp, "what-to-remember", on ? 0 : 2);
            Sys.write("kdeglobals", "RecentDocuments", "UseRecent", on);
        }
    }
    ComboCard {
        visible: page.what !== 2
        iconName: "view-history"
        title: i18n("Keep the history for")
        model: [
            { value: 1, text: i18n("One month") },
            { value: 3, text: i18n("Three months") },
            { value: 6, text: i18n("Six months") },
            { value: 12, text: i18n("One year") },
            { value: 0, text: i18n("Forever") }
        ]
        value: Number(page.get("keep-history-for", 0))
        onActivated: v => Sys.write(page.rc, page.grp, "keep-history-for", v)
    }
    QQC2.Label {
        visible: page.what === 1
        text: i18n("Only some apps are remembered right now; the list is in all settings.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "edit-clear-history"
        title: i18n("Clear the history and choose apps")
        subtitle: i18n("Forget the last hour, day or everything, and the complete KDE module")
        onClicked: page.moduleClicked("kcm_recentFiles")
    }
}
