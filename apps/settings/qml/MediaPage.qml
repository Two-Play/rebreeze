/*
    Own page "Removable media": mount drives and memory sticks by
    themselves when they are plugged in or at sign-in, also per drive
    (every drive the system knows, attached or not, can be mounted by
    itself or forgotten). Kept in kded_device_automounterrc; the
    background service is started or stopped with it, like in the KDE
    module.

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

    // "" = the page; "devices" = every known drive
    property string level: ""
    trail: level === "devices" ? [i18n("Drives")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    readonly property string rc: "kded_device_automounterrc"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, "General", key, fallback);
    }
    readonly property bool onPlug: get("AutomountOnPlugin", false) === true
    readonly property bool onLogin: get("AutomountOnLogin", false) === true
    readonly property var drives: { NetDevices.revision; Sys.revision; return NetDevices.automountDevices(); }
    readonly property bool anyForced: drives.some(d => d.login || d.attach)
    // the service only runs when something is mounted by itself
    function updateService(plug, login, forced) {
        const any = plug || login || forced;
        Sys.write(rc, "General", "AutomountEnabled", any);
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", any ? "loadModule" : "unloadModule", ["device_automounter"]);
    }
    function set(key, on) {
        Sys.write(rc, "General", key, on);
        updateService(key === "AutomountOnPlugin" ? on : onPlug, key === "AutomountOnLogin" ? on : onLogin, anyForced);
    }
    function setDrive(udi, which, on) {
        NetDevices.setAutomount(udi, which, on);
        updateService(onPlug, onLogin, NetDevices.automountDevices().some(d => d.login || d.attach));
    }

    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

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

        SectionLabel { text: i18n("Single drives") }
        SettingCard {
            iconName: "drive-removable-media"
            title: i18n("Drives")
            subtitle: i18np("%1 drive known: mount it by itself or forget it", "%1 drives known: mount them by themselves or forget them", page.drives.length)
            onClicked: page.level = "devices"
        }
    }

    // ---- Every known drive ---------------------------------------------
    property var openCards: ({})
    ColumnLayout {
        visible: page.level === "devices"
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("A drive switched on here is mounted by itself even when the general switches are off.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: [[i18n("Attached"), true], [i18n("Not attached"), false]]
            delegate: ColumnLayout {
                id: group
                required property var modelData
                readonly property var list: page.drives.filter(d => d.attached === modelData[1])
                visible: list.length > 0
                spacing: 4
                Layout.fillWidth: true
                SectionLabel { text: group.modelData[0] }
                Repeater {
                    model: group.list
                    delegate: ExpanderCard {
                        id: drive
                        required property var modelData
                        // the list is built again at every change: remember what was open
                        expanded: page.openCards[modelData.udi] === true
                        onExpandedChanged: page.openCards[modelData.udi] = expanded
                        iconName: modelData.icon
                        title: modelData.name
                        subtitle: {
                            const p = [];
                            if (modelData.login) p.push(i18n("At sign-in"));
                            if (modelData.attach) p.push(i18n("When plugged in"));
                            if (p.length === 0) p.push(modelData.everMounted ? i18n("Opened here before") : i18n("Never opened here"));
                            return p.join(" · ");
                        }
                        SwitchCard {
                            title: i18n("Mount at sign-in")
                            isOn: drive.modelData.login
                            onSwitched: on => page.setDrive(drive.modelData.udi, "login", on)
                        }
                        SwitchCard {
                            title: i18n("Mount when plugged in")
                            isOn: drive.modelData.attach
                            onSwitched: on => page.setDrive(drive.modelData.udi, "attach", on)
                        }
                        SettingCard {
                            visible: drive.modelData.known
                            title: i18n("Forget this drive")
                            subtitle: i18n("It counts as never seen before again")
                            chevron: false
                            QQC2.Button {
                                text: i18n("Forget")
                                icon.name: "edit-delete"
                                onClicked: {
                                    NetDevices.forget(drive.modelData.udi);
                                    page.updateService(page.onPlug, page.onLogin, NetDevices.automountDevices().some(d => d.login || d.attach));
                                }
                            }
                        }
                        SettingCard {
                            title: i18n("Device")
                            subtitle: drive.modelData.udi
                            chevron: false
                        }
                    }
                }
            }
        }
        QQC2.Label {
            visible: page.drives.length === 0
            text: i18n("No drives known yet.")
            color: Style.subText
        }
    }
}
