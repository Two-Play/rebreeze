/*
    The portal permissions of one app (what xdg-desktop-portal remembers
    in its permission store), as KDE's "Application Permissions" module
    shows them: notifications, running in the background, blocking sleep,
    game mode, higher priority, screenshots, camera, location, wallpaper,
    remote control and the kept screen sharing, remote desktop and input
    capture sessions. For an app that is not a Flatpak only what it has
    used is shown.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property string appId
    // a Flatpak: show every permission, else only those in the store
    property bool sandboxed: true
    spacing: 4
    Layout.fillWidth: true

    function perms(table, id) {
        AppsPermissions.revision;
        return appId !== "" ? AppsPermissions.portal(table, id, appId) : [];
    }
    function shown(table, id) {
        return sandboxed || perms(table, id).length > 0;
    }
    readonly property var askChoices: [
        { value: "", text: i18n("Ask once") }, { value: "ask", text: i18n("Always ask") },
        { value: "yes", text: i18n("Allow") }, { value: "no", text: i18n("Deny") }
    ]
    function setChoice(table, id, value) {
        if (value === "") AppsPermissions.resetPortal(table, id, appId);
        else AppsPermissions.setPortal(table, id, appId, [value]);
    }

    // inline components do not see the ids of this file: host is root
    component PortalSwitch: SwitchCard {
        property var host
        property string table
        property string resource
        visible: host.shown(table, resource)
        isOn: host.perms(table, resource)[0] !== "no"
        onSwitched: on => AppsPermissions.setPortal(table, resource, host.appId, [on ? "yes" : "no"])
    }
    component PortalChoice: ComboCard {
        property var host
        property string table
        property string resource
        visible: host.shown(table, resource)
        model: host.askChoices
        value: host.perms(table, resource)[0] || ""
        comboWidth: Kirigami.Units.gridUnit * 9
        onActivated: v => host.setChoice(table, resource, v)
    }
    component Sessions: SettingCard {
        id: sessionsCard
        property var host
        property string table
        readonly property var list: { AppsPermissions.revision; return host.appId !== "" ? AppsPermissions.sessions(table, host.appId) : []; }
        visible: list.length > 0
        chevron: false
        QQC2.Button {
            text: i18np("Forget 1 session", "Forget %1 sessions", sessionsCard.list.length)
            onClicked: sessionsCard.list.forEach(id => AppsPermissions.revokeSession(sessionsCard.table, id, host.appId))
        }
    }

    SectionLabel { text: i18n("General"); first: true }
    PortalSwitch {
        host: root
        table: "notifications"; resource: "notification"
        iconName: "notifications"
        title: i18n("Send notifications")
    }
    PortalSwitch {
        host: root
        table: "background"; resource: "background"
        iconName: "system-run"
        title: i18n("Run in the background")
        subtitle: i18n("Keep running without a window and start at login when it asks")
    }
    SwitchCard {
        visible: root.sandboxed || root.perms("inhibit", "inhibit").length > 0
        iconName: "system-suspend-inhibited"
        title: i18n("Block sleep and screen locking")
        // no entry: the portal allows it; an entry lists what is allowed
        isOn: { const p = root.perms("inhibit", "inhibit"); return p.length === 0 || p.some(x => ["logout", "switch", "suspend", "idle"].indexOf(x) >= 0); }
        onSwitched: on => { if (on) AppsPermissions.resetPortal("inhibit", "inhibit", root.appId); else AppsPermissions.setPortal("inhibit", "inhibit", root.appId, [""]); }
    }
    PortalSwitch {
        host: root
        table: "gamemode"; resource: "gamemode"
        visible: (root.sandboxed || root.perms("gamemode", "gamemode").length > 0) && Sys.hasProgram("gamemoded")
        iconName: "input-gamepad"
        title: i18n("Switch on game mode")
    }
    PortalSwitch {
        host: root
        table: "realtime"; resource: "realtime"
        iconName: "speedometer"
        title: i18n("Run with higher priority")
    }

    SectionLabel { text: i18n("Devices and screen") }
    PortalChoice {
        host: root
        table: "screenshot"; resource: "screenshot"
        iconName: "camera-photo"
        title: i18n("Take screenshots")
    }
    PortalChoice {
        host: root
        table: "devices"; resource: "camera"
        iconName: "camera-web"
        title: i18n("Camera")
    }
    ComboCard {
        visible: root.shown("location", "location")
        iconName: "mark-location"
        title: i18n("Location")
        subtitle: i18n("How exactly the app may know where you are")
        model: [
            { value: "", text: i18n("Ask once") }, { value: "NONE", text: i18n("Deny") }, { value: "COUNTRY", text: i18n("Country") },
            { value: "CITY", text: i18n("City") }, { value: "NEIGHBORHOOD", text: i18n("Neighbourhood") },
            { value: "STREET", text: i18n("Street") }, { value: "EXACT", text: i18n("Exact") }
        ]
        value: root.perms("location", "location")[0] || ""
        comboWidth: Kirigami.Units.gridUnit * 9
        // the store keeps [accuracy, time of last use]
        onActivated: v => {
            const p = root.perms("location", "location");
            if (v === "") AppsPermissions.resetPortal("location", "location", root.appId);
            else AppsPermissions.setPortal("location", "location", root.appId, [v, p.length >= 2 ? p[1] : "0"]);
        }
    }
    PortalChoice {
        host: root
        table: "wallpaper"; resource: "wallpaper"
        iconName: "edit-image"
        title: i18n("Set the desktop and lock screen background")
    }
    SwitchCard {
        visible: root.shown("kde-authorized", "remote-desktop")
        iconName: "krfb"
        title: i18n("Remote control without asking")
        subtitle: i18n("Control pointer and keyboard and share the screen")
        isOn: root.perms("kde-authorized", "remote-desktop")[0] === "yes"
        onSwitched: on => {
            if (on) remoteAsk.open();
            else AppsPermissions.setPortal("kde-authorized", "remote-desktop", root.appId, ["no"]);
        }
    }
    ConfirmDialog {
        id: remoteAsk
        title: i18n("Allow remote control without asking?")
        text: i18n("The app can then control the pointer and keyboard and see the screen at any time, without asking you first.")
        acceptText: i18n("Allow")
        acceptIcon: "dialog-ok"
        destructive: true
        onAccepted: AppsPermissions.setPortal("kde-authorized", "remote-desktop", root.appId, ["yes"])
    }
    Sessions {
        host: root
        table: "screencast"
        iconName: "video-display"
        title: i18n("Kept screen sharing")
        subtitle: i18n("The app may share the screen again without asking")
    }
    Sessions {
        host: root
        table: "remote-desktop"
        iconName: "krfb"
        title: i18n("Kept remote control")
        subtitle: i18n("The app may control this desktop again without asking")
    }
    Sessions {
        host: root
        table: "input-capture"
        iconName: "input-keyboard"
        title: i18n("Kept input capture")
        subtitle: i18n("The app may capture pointer and keyboard again without asking")
    }
}
