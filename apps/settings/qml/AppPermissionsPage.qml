/*
    Own page "App permissions" (replaces KDE's "Application Permissions"
    module): the Flatpak apps, other apps with portal permissions and, if
    snapd is installed, the snaps. Each app has a level with what it may
    do: portal permissions (notifications, camera, location, …) and for a
    Flatpak its whole sandbox (network, files, devices, D-Bus,
    environment). See AppsPermissions for where it is kept.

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
    title: i18n("App permissions")

    // the app on its own level: {id, name, icon, kind ("flatpak", "host", "snap")}
    property var app: null
    trail: app ? [app.name] : []
    function goToLevel(index) { if (index === 0) app = null; }
    onAppChanged: contentItem.contentY = 0

    readonly property var flatpaks: { AppsPermissions.revision; return AppsPermissions.flatpakApps(); }
    readonly property var others: { AppsPermissions.revision; return AppsPermissions.otherApps(); }
    readonly property var snaps: AppsPermissions.hasSnap() ? AppsPermissions.snaps() : []
    property string query: ""
    // what snap said when (dis)connecting an interface failed
    property string snapError: ""
    Connections {
        target: AppsPermissions
        function onSnapFailed(plug, error) { page.snapError = error; }
    }
    function match(a) {
        const q = query.trim().toLowerCase();
        return q === "" || a.name.toLowerCase().indexOf(q) >= 0 || a.id.toLowerCase().indexOf(q) >= 0;
    }

    // ---- The list --------------------------------------------------------
    ColumnLayout {
        visible: page.app === null
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("What apps from Flatpak and Snap may access, and what any app may do through the desktop portals.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        QQC2.TextField {
            Layout.fillWidth: true
            placeholderText: i18n("Search for an app")
            onTextChanged: page.query = text
            Accessible.name: placeholderText
        }

        SectionLabel { text: i18n("Flatpak apps") }
        QQC2.Label {
            visible: page.flatpaks.length === 0
            text: i18n("No Flatpak app is installed.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.flatpaks.filter(page.match)
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon || "application-vnd.flatpak.ref"
                maskIcon: false
                title: modelData.name
                subtitle: modelData.id + "  ·  " + (modelData.installation === "user" ? i18n("Installed for you") : i18n("Installed for all users"))
                onClicked: page.app = Object.assign({ kind: "flatpak" }, modelData)
            }
        }

        SectionLabel { visible: page.others.length > 0; text: i18n("Other apps") }
        Repeater {
            model: page.others.filter(page.match)
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon || "application-x-executable"
                maskIcon: false
                title: modelData.name
                subtitle: modelData.id
                onClicked: page.app = Object.assign({ kind: "host" }, modelData)
            }
        }

        SectionLabel { visible: page.snaps.length > 0; text: i18n("Snaps") }
        Repeater {
            model: page.snaps.filter(s => page.match({ name: s.name, id: s.name }))
            delegate: SettingCard {
                required property var modelData
                iconName: "snap"
                title: modelData.name
                onClicked: page.app = { kind: "snap", id: modelData.name, name: modelData.name, icon: "snap" }
            }
        }
    }

    // ---- One app ---------------------------------------------------------
    ColumnLayout {
        visible: page.app !== null
        spacing: 4
        Layout.fillWidth: true

        Card {
            RowLayout {
                spacing: Kirigami.Units.gridUnit
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: page.app ? (page.app.icon || "application-x-executable") : ""
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Kirigami.Units.iconSizes.large
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Kirigami.Heading { text: page.app ? page.app.name : ""; level: 3; elide: Text.ElideRight; Layout.fillWidth: true }
                    QQC2.Label {
                        text: page.app ? page.app.id + (page.app.kind === "flatpak" ? "  ·  " + (page.app.installation === "user" ? i18n("Installed for you") : i18n("Installed for all users")) : "") : ""
                        color: Style.subText
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }
        AppsPortalPermissions {
            visible: !!page.app && page.app.kind !== "snap"
            appId: page.app && page.app.kind !== "snap" ? page.app.id : ""
            sandboxed: !!page.app && page.app.kind === "flatpak"
        }
        AppsFlatpakPermissions {
            objectName: "flatpakPermissions"
            visible: !!page.app && page.app.kind === "flatpak"
            appId: page.app && page.app.kind === "flatpak" ? page.app.id : ""
        }

        // snaps: their interfaces (plugs), connected or not
        Notice {
            objectName: "snapError"
            visible: page.snapError !== ""
            Layout.fillWidth: true
            type: "warning"
            text: i18n("That did not work: %1", page.snapError)
        }
        SectionLabel { visible: !!page.app && page.app.kind === "snap"; text: i18n("Interfaces") }
        Repeater {
            model: { AppsPermissions.revision; return page.app && page.app.kind === "snap" ? AppsPermissions.snapConnections(page.app.id) : []; }
            delegate: SwitchCard {
                required property var modelData
                title: modelData.interface
                subtitle: modelData.plug + (modelData.connected ? "  →  " + modelData.slot : "")
                isOn: modelData.connected
                onSwitched: on => { page.snapError = ""; AppsPermissions.setSnapConnection(modelData.plug, on); }
            }
        }
    }
}
