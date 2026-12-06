/*
    Own page "Background services" (replaces kcm_kded): the small
    services of the desktop that run in the background (kded modules).
    Like the KDE module: services that start with the desktop have a
    switch for that and can be started and stopped now; services started
    when needed are listed with their state. A filter shows running or
    stopped ones only. Talks to kded6 over D-Bus.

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
    function kded(method, args) {
        return Sys.call("session", "org.kde.kded6", "/kded", "org.kde.kded6", method, args || []);
    }
    readonly property var modules: Sys.kdedModules().sort((a, b) => a.name.localeCompare(b.name))
    readonly property var running: { page.tick; return page.kded("loadedModules"); }
    // kded answers with a list, also an empty one; no answer: not running
    readonly property bool kdedRunning: running !== undefined && running !== null
    function isRunning(id) { return kdedRunning && running.indexOf(id) >= 0; }
    function autoloaded(id) {
        page.tick;
        return page.kded("isModuleAutoloaded", [id]) === true;
    }
    // like the KDE module: the setting is stored; kded applies it at the
    // next start of the desktop (the switch alone does not stop a service)
    function setStartup(id, on) {
        page.kded("setModuleAutoloading", [id, on]);
        page.kded("reconfigure");
        page.tick++;
    }
    function toggleRunning(id) {
        page.kded(isRunning(id) ? "unloadModule" : "loadModule", [id]);
        page.tick++;
    }

    property string filter: "all"
    function shown(m) {
        const q = search.text.trim().toLowerCase();
        if (q !== "" && m.name.toLowerCase().indexOf(q) < 0 && m.description.toLowerCase().indexOf(q) < 0 && m.id.toLowerCase().indexOf(q) < 0) return false;
        if (filter === "running") return isRunning(m.id);
        if (filter === "stopped") return !isRunning(m.id);
        return true;
    }
    function stateText(m) {
        return (isRunning(m.id) ? i18n("Running") : i18n("Not running")) + (m.description ? " · " + m.description : "");
    }

    QQC2.Label {
        text: i18n("Small services of the desktop, for example for notifications, Bluetooth or network drives. Turning one off can make a feature stop working.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    Notice {
        visible: !page.kdedRunning
        type: "error"
        text: i18n("The service manager (kded6) is not running, so services cannot be started or stopped now.")
    }
    Notice {
        text: i18n("Some services stop again by themselves when they are not needed on this computer.")
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        SearchField {
            id: search
            Layout.fillWidth: true
            placeholderText: i18n("Search for a service")
        }
        QQC2.ComboBox {
            id: filterBox
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "all", text: i18n("All services") },
                { value: "running", text: i18n("Running") },
                { value: "stopped", text: i18n("Not running") }
            ]
            onActivated: page.filter = currentValue
            Accessible.name: i18n("Show")
            WheelGuard {}
        }
    }

    SectionLabel { text: i18n("Started with the desktop") }
    Repeater {
        model: { page.tick; search.text; page.filter; return page.modules.filter(m => m.startup && page.shown(m)); }
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property bool isRunning: page.isRunning(modelData.id)
            iconName: "system-run"
            title: modelData.name
            subtitle: page.stateText(modelData)
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.ToolButton {
                    visible: page.kdedRunning
                    icon.name: row.isRunning ? "media-playback-pause" : "media-playback-start"
                    onClicked: page.toggleRunning(row.modelData.id)
                    QQC2.ToolTip.text: row.isRunning ? i18n("Stop now") : i18n("Start now")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
                QQC2.Switch {
                    checked: page.autoloaded(row.modelData.id)
                    onToggled: page.setStartup(row.modelData.id, checked)
                    Accessible.name: i18n("Start %1 with the desktop", row.modelData.name)
                    QQC2.ToolTip.text: i18n("Start with the desktop")
                    QQC2.ToolTip.visible: hovered
                }
            }
        }
    }

    SectionLabel { text: i18n("Started when needed") }
    Repeater {
        model: { page.tick; search.text; page.filter; return page.modules.filter(m => !m.startup && page.shown(m)); }
        delegate: SettingCard {
            required property var modelData
            iconName: "system-run"
            title: modelData.name
            subtitle: page.stateText(modelData)
            chevron: false
        }
    }
}
