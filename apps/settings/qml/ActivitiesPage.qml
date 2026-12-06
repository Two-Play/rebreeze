/*
    Own page "Activities": separate sets of windows, widgets and recent
    files, for example for work and for free time. Add, rename, switch to
    and remove activities over the activity manager, like the KDE module.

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
    area: "workspace"
    title: i18n("Activities")

    readonly property string service: "org.kde.ActivityManager"
    readonly property string path: "/ActivityManager/Activities"
    readonly property string iface: "org.kde.ActivityManager.Activities"
    property int tick: 0
    function am(method, args) {
        return Sys.call("session", service, path, iface, method, args || []);
    }
    // [{id, name, icon}] in the order of the activity manager
    readonly property var activities: {
        page.tick;
        const ids = am("ListActivities") || [];
        return ids.map(id => ({ id: id, name: String(am("ActivityName", [id])), icon: String(am("ActivityIcon", [id])) }));
    }
    readonly property string current: { page.tick; return String(am("CurrentActivity") || ""); }
    function add(name) {
        const id = am("AddActivity", [name]);
        page.tick++;
        return String(id || "");
    }
    function rename(id, name) { am("SetActivityName", [id, name]); page.tick++; }
    function remove(id) { am("RemoveActivity", [id]); page.tick++; }
    function switchTo(id) { am("SetCurrentActivity", [id]); page.tick++; }

    QQC2.Label {
        text: i18n("Activities keep their own windows, widgets and recent files, for example one for work and one for free time. Switch with Meta+Tab.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    SettingCard {
        iconName: "list-add"
        title: i18n("Add an activity")
        onClicked: { nameDialog.activity = ""; nameDialog.open(); }
    }

    SectionLabel { text: i18n("Activities") }
    Repeater {
        model: page.activities
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property bool isCurrent: modelData.id === page.current
            iconName: modelData.icon || "activities"
            title: modelData.name
            subtitle: isCurrent ? i18n("Current activity") : ""
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    visible: !row.isCurrent
                    text: i18n("Switch to")
                    onClicked: page.switchTo(row.modelData.id)
                }
                QQC2.ToolButton {
                    icon.name: "document-edit"
                    onClicked: { nameDialog.activity = row.modelData.id; nameDialog.open(); }
                    QQC2.ToolTip.text: i18n("Rename")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
                QQC2.ToolButton {
                    enabled: page.activities.length > 1
                    icon.name: "edit-delete"
                    onClicked: { removeDialog.activity = row.modelData; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Icons, private activities, own shortcuts and the complete KDE module")
        onClicked: page.moduleClicked("kcm_activities")
    }

    QQC2.Dialog {
        id: nameDialog
        property string activity: ""
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: activity === "" ? i18n("Add an activity") : i18n("Rename")
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onOpened: {
            const a = page.activities.find(a => a.id === activity);
            nameField.text = a ? a.name : "";
            nameField.forceActiveFocus();
        }
        onAccepted: {
            const name = nameField.text.trim();
            if (name === "") return;
            if (activity === "") page.add(name);
            else page.rename(activity, name);
        }
        QQC2.TextField {
            id: nameField
            width: Kirigami.Units.gridUnit * 16
            placeholderText: i18n("Name")
            onAccepted: nameDialog.accept()
        }
    }
    QQC2.Dialog {
        id: removeDialog
        property var activity: null
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: activity ? i18n("Remove “%1”?", activity.name) : ""
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onAccepted: if (activity) page.remove(activity.id)
        QQC2.Label {
            width: Kirigami.Units.gridUnit * 18
            wrapMode: Text.Wrap
            text: i18n("Its windows move to another activity; its widgets and history are removed.")
        }
    }
}
