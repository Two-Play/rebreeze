/*
    Own page "Background services": the small services of the desktop
    that run in the background (kded modules), which start with Plasma
    and which run right now. Like the KDE module: a switch sets whether a
    service starts and starts or stops it at once.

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
    area: "system"
    title: i18n("Background services")

    property int tick: 0
    readonly property var modules: Sys.kdedModules().sort((a, b) => a.name.localeCompare(b.name))
    readonly property var running: { page.tick; Sys.revision; return Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", "loadedModules") || []; }
    function autoloaded(id) {
        page.tick; Sys.revision;
        return Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", "isModuleAutoloaded", [id]) === true;
    }
    function setStartup(id, on) {
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", "setModuleAutoloading", [id, on]);
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", on ? "loadModule" : "unloadModule", [id]);
        page.tick++;
    }
    function toggleRunning(id) {
        Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", running.indexOf(id) >= 0 ? "unloadModule" : "loadModule", [id]);
        page.tick++;
    }

    QQC2.Label {
        text: i18n("Small services of the desktop, for example for notifications, Bluetooth or network drives. Turning one off can make a feature stop working.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }

    SectionLabel { first: true; text: i18n("Started with the desktop") }
    Repeater {
        model: page.modules.filter(m => m.startup)
        delegate: SwitchCard {
            required property var modelData
            iconName: "system-run"
            title: modelData.name
            subtitle: (page.running.indexOf(modelData.id) >= 0 ? i18n("Running") : i18n("Not running")) + (modelData.description ? " · " + modelData.description : "")
            isOn: page.autoloaded(modelData.id)
            onSwitched: on => page.setStartup(modelData.id, on)
        }
    }

    SectionLabel { text: i18n("Started when needed") }
    Repeater {
        model: page.modules.filter(m => !m.startup)
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property bool isRunning: page.running.indexOf(modelData.id) >= 0
            iconName: "system-run"
            title: modelData.name
            subtitle: (isRunning ? i18n("Running") : i18n("Not running")) + (modelData.description ? " · " + modelData.description : "")
            chevron: false
            QQC2.Button {
                text: row.isRunning ? i18n("Stop") : i18n("Start")
                onClicked: page.toggleRunning(row.modelData.id)
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("The complete KDE module")
        onClicked: page.moduleClicked("kcm_kded")
    }
}
