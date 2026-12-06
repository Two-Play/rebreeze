/*
    Own page "Autostart" (replaces KDE's "Autostart" module): the apps and
    scripts that run when you log in, scripts that run when you log out
    and scripts run before the session starts. Entries can be added,
    switched off, removed and changed (name, command, …); each entry has
    a level with the state of its systemd unit, its log and start/stop.
    Apps the system starts by itself can be switched off too. Kept where
    KDE keeps it, see AppsAutostart.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

OwnPage {
    id: page
    area: "apps"
    title: i18n("Autostart")

    // the path of the entry shown on its own level, or ""
    property string current: ""
    readonly property var entry: entries.find(e => e.path === current) || null
    trail: current !== "" && entry ? [entry.name] : []
    function goToLevel(index) { if (index === 0) current = ""; }
    onCurrentChanged: contentItem.contentY = 0

    readonly property var entries: { AppsAutostart.revision; return AppsAutostart.entries(); }
    readonly property var systemEntries: { AppsAutostart.revision; return AppsAutostart.systemEntries(); }
    readonly property var kinds: [
        ["app", i18n("Apps")],
        ["login", i18n("Scripts at login")],
        ["logout", i18n("Scripts at logout")],
        ["prestart", i18n("Scripts before the session starts")]
    ]
    function kindText(kind) {
        return kind === "app" ? i18n("App") : kind === "login" ? i18n("Runs at login")
             : kind === "logout" ? i18n("Runs at logout") : i18n("Runs before the session starts");
    }

    // ---- The list --------------------------------------------------------
    ColumnLayout {
        visible: page.current === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Apps and scripts that start when you log in. Fewer apps make the start faster.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SettingCard {
            id: addCard
            iconName: "list-add"
            title: i18n("Add")
            subtitle: i18n("An app or a script")
            onClicked: addMenu.popup(addCard, addCard.width, addCard.height, [
                { id: "app", text: i18n("App…"), icon: "application-x-executable" },
                { id: "login", text: i18n("Script at login…"), icon: "dialog-scripts" },
                { id: "logout", text: i18n("Script at logout…"), icon: "dialog-scripts" },
                { id: "prestart", text: i18n("Script before the session starts…"), icon: "dialog-scripts" }
            ])
            NativeMenu {
                id: addMenu
                rightAligned: true
                onTriggered: id => {
                    if (id === "app") {
                        picker.open();
                    } else {
                        scriptDialog.kind = id;
                        scriptDialog.open();
                    }
                }
            }
        }
        QQC2.Label {
            visible: page.entries.length === 0
            text: i18n("You have not added anything that starts automatically.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.kinds
            delegate: ColumnLayout {
                id: group
                required property var modelData
                readonly property var items: page.entries.filter(e => e.kind === modelData[0])
                visible: items.length > 0
                spacing: 4
                Layout.fillWidth: true
                SectionLabel { text: group.modelData[1] }
                Repeater {
                    model: group.items
                    delegate: SettingCard {
                        id: row
                        required property var modelData
                        iconName: modelData.icon || "application-x-executable"
                        maskIcon: modelData.kind !== "app"
                        title: modelData.name
                        subtitle: !modelData.executable ? i18n("Cannot run: the file is not executable")
                                : modelData.kind === "app" ? (modelData.enabled ? i18n("Starts at login") : i18n("Off"))
                                : modelData.target
                        onClicked: page.current = modelData.path
                        QQC2.Switch {
                            visible: row.modelData.kind === "app" || row.modelData.kind === "login"
                            checked: row.modelData.enabled
                            onToggled: AppsAutostart.setEnabled(row.modelData.path, checked)
                            Accessible.name: i18n("Start %1 at login", row.title)
                        }
                    }
                }
            }
        }

        SectionLabel { text: i18n("Started by the system") }
        ExpanderCard {
            iconName: "system-run"
            title: i18n("Apps and services of the system")
            subtitle: i18np("1 entry", "%1 entries", page.systemEntries.length)
            Repeater {
                model: page.systemEntries
                delegate: SwitchCard {
                    required property var modelData
                    iconName: modelData.icon || "application-x-executable"
                    maskIcon: false
                    title: modelData.name
                    subtitle: modelData.comment
                    isOn: modelData.enabled
                    onSwitched: on => AppsAutostart.setSystemEnabled(modelData.file, on)
                }
            }
        }
    }

    // ---- One entry ---------------------------------------------------------
    AppsAutostartEntry {
        visible: page.current !== "" && page.entry !== null
        entry: page.entry
        kindText: page.entry ? page.kindText(page.entry.kind) : ""
        onRemoved: page.current = ""
    }

    AppsAppPicker {
        id: picker
        exclude: page.entries.map(e => e.file.replace(/\.desktop$/, ""))
        onPicked: id => AppsAutostart.addApp(id)
    }
    FileDialog {
        id: scriptDialog
        property string kind: "login"
        title: kind === "login" ? i18n("Choose a script for the login") : kind === "logout" ? i18n("Choose a script for the logout")
             : i18n("Choose a script to run before the session starts")
        currentFolder: "file://" + Sys.homePath()
        onAccepted: AppsAutostart.addScript(decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")), kind)
    }
}
