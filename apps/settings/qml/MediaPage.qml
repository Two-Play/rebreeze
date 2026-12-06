/*
    Own page "Removable media": mount drives and memory sticks by
    themselves when they are plugged in or at sign-in. Kept in
    kded_device_automounterrc; the background service is started or
    stopped with it, like in the KDE module.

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
    area: "devices"
    title: i18n("Removable media")

    readonly property string rc: "kded_device_automounterrc"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, "General", key, fallback);
    }
    readonly property bool onPlug: get("AutomountOnPlugin", false) === true
    readonly property bool onLogin: get("AutomountOnLogin", false) === true
    function set(key, on) {
        Sys.write(rc, "General", key, on);
        // the service only runs when something is mounted by itself
        const any = (key === "AutomountOnPlugin" ? on : onPlug) || (key === "AutomountOnLogin" ? on : onLogin);
        Sys.write(rc, "General", "AutomountEnabled", any);
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", any ? "loadModule" : "unloadModule", ["device_automounter"]);
    }

    QQC2.Label {
        text: i18n("USB sticks, memory cards and external drives.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    SectionLabel { first: true; text: i18n("Mount by itself") }
    SwitchCard {
        iconName: "drive-removable-media-usb"
        title: i18n("When plugged in")
        subtitle: i18n("The files can be opened right away")
        isOn: page.onPlug
        onSwitched: on => page.set("AutomountOnPlugin", on)
    }
    SwitchCard {
        iconName: "system-log-out"
        title: i18n("At sign-in")
        subtitle: i18n("Drives that are already plugged in")
        isOn: page.onLogin
        onSwitched: on => page.set("AutomountOnLogin", on)
    }
    SwitchCard {
        enabled: page.onPlug || page.onLogin
        iconName: "drive-harddisk"
        title: i18n("Also drives never seen before")
        subtitle: i18n("Otherwise only drives that were opened here once")
        isOn: page.get("AutomountUnknownDevices", false) === true
        onSwitched: on => Sys.write(page.rc, "General", "AutomountUnknownDevices", on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Single drives and the complete KDE module")
        onClicked: page.moduleClicked("kcm_device_automounter")
    }
}
