/*
    Own page "Activities" (replaces kcm_activities): separate sets of
    windows, widgets and recent files, for example for work and for free
    time. Create, switch and delete activities; each one has a level with
    its name, description, icon, whether it remembers files and apps,
    whether the screen may turn off and the computer sleep while it is
    active (powerdevilrc), its switch shortcut and forgetting its history.
    Talks to the activity manager over D-Bus like the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import org.kde.iconthemes as KIconThemes
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

OwnPage {
    id: page
    area: "workspace"
    title: i18n("Activities")

    readonly property string service: "org.kde.ActivityManager"
    property int tick: 0
    function refresh() { tick++; }
    function am(method, args) {
        return Sys.call("session", service, "/ActivityManager/Activities", "org.kde.ActivityManager.Activities", method, args || []);
    }
    // [{id, name, description, icon}] in the order of the activity manager
    readonly property var activities: {
        page.tick;
        const ids = am("ListActivities") || [];
        return ids.map(id => ({ id: id, name: String(am("ActivityName", [id]) || ""), description: String(am("ActivityDescription", [id]) || ""),
                                icon: String(am("ActivityIcon", [id]) || "") }));
    }
    readonly property string currentActivity: { page.tick; return String(am("CurrentActivity") || ""); }
    readonly property var shortcuts: { page.tick; return DeskShortcuts.actions().filter(a => a.component === "ActivityManager" || a.component === "plasmashell"); }

    // the activity shown on its own level
    property string activity: ""
    readonly property var chosen: activities.find(a => a.id === activity) || null
    trail: chosen ? [chosen.name] : []
    function goToLevel(index) { if (index === 0) activity = ""; }
    onActivityChanged: contentItem.contentY = 0

    function create(name, description, icon, isPrivate) {
        const id = String(am("AddActivity", [name]) || "");
        if (id === "") return "";
        if (description !== "") am("SetActivityDescription", [id, description]);
        if (icon !== "") am("SetActivityIcon", [id, icon]);
        if (isPrivate) DeskTools.setActivityPrivate(id, true);
        refresh();
        return id;
    }
    function add(name) { return create(name, "", "", false); }
    function rename(id, name) { am("SetActivityName", [id, name]); refresh(); }
    function remove(id) { am("RemoveActivity", [id]); refresh(); }
    function setKeys(action, keys) {
        DeskShortcuts.setKeys(action.component, action.action, keys);
        refresh();
    }
    // powerdevil reads these per activity ([Activities][<id>] in powerdevilrc)
    function power(id, key) {
        Sys.revision;
        return Sys.read("powerdevilrc", "Activities/" + id, key, false) === true;
    }
    function setPower(id, key, on) {
        if (on) Sys.write("powerdevilrc", "Activities/" + id, key, true);
        else Sys.reset("powerdevilrc", "Activities/" + id, key);
        Sys.call("session", "org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement", "refreshStatus");
    }

    // ---- The list ----------------------------------------------------------------
    ColumnLayout {
        visible: page.chosen === null
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Activities keep their own windows, widgets and recent files, for example one for work and one for free time.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Notice {
            visible: page.activities.length === 0
            type: "error"
            text: i18n("The activity manager does not answer.")
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Create an activity")
            onClicked: createDialog.open()
        }

        SectionLabel { text: i18n("Activities") }
        Repeater {
            model: page.activities
            delegate: SettingCard {
                id: row
                required property var modelData
                readonly property bool isCurrent: modelData.id === page.currentActivity
                iconName: modelData.icon || "activities"
                maskIcon: false
                title: modelData.name
                subtitle: [isCurrent ? i18n("Current activity") : "", modelData.description].filter(s => s !== "").join(" · ")
                onClicked: page.activity = modelData.id
                QQC2.Button {
                    visible: !row.isCurrent
                    text: i18n("Switch to")
                    onClicked: { page.am("SetCurrentActivity", [row.modelData.id]); page.refresh(); }
                }
            }
        }

        SectionLabel { text: i18n("Switching") }
        Repeater {
            model: page.shortcuts.filter(a => a.component === "plasmashell" && a.action.indexOf("activit") >= 0)
            delegate: DeskShortcutRow {
                required property var modelData
                shortcut: modelData
                onKeysChosen: keys => page.setKeys(modelData, keys)
            }
        }

        SectionLabel { text: i18n("Privacy") }
        SettingCard {
            iconName: "view-history"
            title: i18n("Activity history")
            subtitle: i18n("How long files and apps are remembered, apps that are never remembered, clearing it")
            onClicked: page.moduleClicked("@history")
        }
    }

    // ---- One activity --------------------------------------------------------------
    ColumnLayout {
        visible: page.chosen !== null
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Activity") }
        TextCard {
            iconName: "edit-rename"
            title: i18n("Name")
            text: page.chosen ? page.chosen.name : ""
            onAccepted: t => { if (t.trim() !== "") { page.am("SetActivityName", [page.activity, t.trim()]); page.refresh(); } }
        }
        TextCard {
            iconName: "documentinfo"
            title: i18n("Description")
            text: page.chosen ? page.chosen.description : ""
            onAccepted: t => { page.am("SetActivityDescription", [page.activity, t]); page.refresh(); }
        }
        SettingCard {
            iconName: page.chosen && page.chosen.icon ? page.chosen.icon : "activities"
            maskIcon: false
            title: i18n("Icon")
            chevron: false
            QQC2.Button {
                text: i18n("Choose…")
                onClicked: iconDialog.open()
            }
            KIconThemes.IconDialog {
                id: iconDialog
                onIconNameChanged: name => { if (name && page.activity !== "") { page.am("SetActivityIcon", [page.activity, name]); page.refresh(); } }
            }
        }

        SectionLabel { text: i18n("While this activity is active") }
        SwitchCard {
            iconName: "view-history"
            title: i18n("Remember used files and apps")
            subtitle: i18n("Off: a private activity, nothing is recorded")
            isOn: { page.tick; return page.activity !== "" && !DeskTools.activityPrivate(page.activity); }
            onSwitched: on => { DeskTools.setActivityPrivate(page.activity, !on); page.refresh(); }
        }
        SwitchCard {
            iconName: "video-display"
            title: i18n("Let the screen turn off by itself")
            isOn: !page.power(page.activity, "InhibitScreenManagement")
            onSwitched: on => page.setPower(page.activity, "InhibitScreenManagement", !on)
        }
        SwitchCard {
            iconName: "system-suspend"
            title: i18n("Let the computer sleep or shut down by itself")
            isOn: !page.power(page.activity, "InhibitSuspend")
            onSwitched: on => page.setPower(page.activity, "InhibitSuspend", !on)
        }

        SectionLabel { text: i18n("Shortcut") }
        SettingCard {
            iconName: "input-keyboard"
            title: i18n("Switch to this activity")
            chevron: false
            KQuickControls.KeySequenceItem {
                id: switchKeys
                keySequence: page.chosen ? (page.activityKeys(page.activity)[0] || "") : ""
                showCancelButton: true
                modifierlessAllowed: false
                checkForConflictsAgainst: KQuickControls.ShortcutType.GlobalShortcuts | KQuickControls.ShortcutType.StandardShortcuts
                onKeySequenceModified: page.setActivityKeys(page.activity, Sys.keyPortable(keySequence))
            }
        }

        SectionLabel { text: i18n("History") }
        SettingCard {
            id: forgetCard
            iconName: "edit-clear-history"
            title: i18n("Forget the history of this activity")
            subtitle: page.forgotten
            onClicked: forgetMenu.popup(forgetCard, forgetCard.width, forgetCard.height, [
                { id: "1 h", text: i18n("The last hour") },
                { id: "2 h", text: i18n("The last two hours") },
                { id: "1 d", text: i18n("The last day") },
                { id: "0 everything", text: i18n("Everything") }
            ])
            NativeMenu {
                id: forgetMenu
                rightAligned: true
                onTriggered: id => {
                    const [count, what] = id.split(" ");
                    page.forget(Number(count), what);
                }
            }
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            visible: page.chosen !== null && page.chosen.id !== page.currentActivity
            iconName: "activities"
            title: i18n("Switch to it now")
            onClicked: { page.am("SetCurrentActivity", [page.activity]); page.refresh(); }
        }
        SettingCard {
            enabled: page.activities.length > 1
            iconName: "edit-delete"
            title: i18n("Delete this activity")
            subtitle: page.activities.length > 1 ? "" : i18n("The last activity cannot be deleted")
            onClicked: removeDialog.open()
        }
    }

    // the keys that switch to an activity (kglobalaccel, "ActivityManager")
    function activityKeys(id) {
        const a = shortcuts.find(s => s.component === "ActivityManager" && s.action === "switch-to-activity-" + id);
        return a ? a.keys : [];
    }
    function setActivityKeys(id, key) {
        const a = activities.find(x => x.id === id);
        // the activity manager registers this action itself; make sure it
        // exists for a brand-new activity
        DeskShortcuts.registerAction("ActivityManager", i18n("Activity Manager"), "switch-to-activity-" + id,
                                     i18n("Switch to activity “%1”", a ? a.name : id));
        DeskShortcuts.setKeys("ActivityManager", "switch-to-activity-" + id, key === "" ? [] : [key]);
        refresh();
    }
    property string forgotten: ""
    function forget(count, what) {
        forgotten = "";
        forgetting = true;
        Sys.callAsync("session", service, "/ActivityManager/Resources/Scoring", "org.kde.ActivityManager.ResourcesScoring",
                      "DeleteRecentStats", [activity, count, what]);
    }
    property bool forgetting: false
    Connections {
        target: Sys
        function onCallFinished(method, ok, message) {
            if (method !== "DeleteRecentStats" || !page.forgetting) return;
            page.forgetting = false;
            page.forgotten = ok ? i18n("Done") : i18n("It did not work: %1", message);
        }
    }
    onChosenChanged: forgotten = ""

    // ---- Dialogs ---------------------------------------------------------------------
    FormDialog {
        id: createDialog
        property string icon: "activities"
        title: i18n("Create an activity")
        acceptText: i18n("Create")
        acceptIcon: "list-add"
        acceptEnabled: newName.text.trim() !== ""
        onAboutToShow: {
            newName.text = "";
            newDescription.text = "";
            newPrivate.checked = false;
            icon = "activities";
            newName.forceActiveFocus();
        }
        onAccepted: {
            const id = page.create(newName.text.trim(), newDescription.text.trim(), icon, newPrivate.checked);
            if (id !== "") page.activity = id;
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.Button {
                icon.name: createDialog.icon
                icon.width: Kirigami.Units.iconSizes.medium
                icon.height: Kirigami.Units.iconSizes.medium
                onClicked: newIcon.open()
                QQC2.ToolTip.text: i18n("Choose an icon")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
                KIconThemes.IconDialog {
                    id: newIcon
                    onIconNameChanged: name => { if (name) createDialog.icon = name; }
                }
            }
            QQC2.TextField {
                id: newName
                Layout.fillWidth: true
                placeholderText: i18n("Name")
                Accessible.name: placeholderText
                onAccepted: if (createDialog.acceptEnabled) createDialog.accept()
            }
        }
        QQC2.TextField {
            id: newDescription
            Layout.fillWidth: true
            placeholderText: i18n("Description (optional)")
            Accessible.name: placeholderText
        }
        QQC2.CheckBox {
            id: newPrivate
            text: i18n("Private: remember no files and apps")
        }
    }
    FormDialog {
        id: removeDialog
        title: page.chosen ? i18n("Delete “%1”?", page.chosen.name) : ""
        acceptText: i18n("Delete")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: {
            const id = page.activity;
            page.activity = "";
            page.am("RemoveActivity", [id]);
            page.refresh();
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: i18n("Its windows move to another activity; its widgets and history are removed.")
        }
    }
}
