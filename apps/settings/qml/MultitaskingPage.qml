/*
    Own page "Multitasking": snapping windows, the task switcher (Alt+Tab)
    and virtual desktops. Desktops are changed live through KWin's
    desktop manager, the rest lives in kwinrc and KWin re-reads it.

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
    title: i18n("Multitasking")

    readonly property string vdm: "org.kde.KWin.VirtualDesktopManager"
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }
    // [[position, id, name]]
    readonly property var desktops: {
        Sys.revision;
        const list = Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, "desktops") || [];
        return list.slice().sort((a, b) => a[0] - b[0]);
    }
    readonly property string currentDesktop: { Sys.revision; return Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, "current") || ""; }
    readonly property int rows: { Sys.revision; return Number(Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, "rows") || 1); }
    function desktopCall(method, args) {
        Sys.call("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, method, args);
        Sys.touch();
    }

    // ---- Windows -------------------------------------------------------
    SectionLabel { first: true; text: i18n("Windows") }
    SwitchCard {
        iconName: "view-split-left-right"
        title: i18n("Snap windows")
        subtitle: i18n("Drag a window to the left or right edge to fill half the screen")
        isOn: page.get("Windows", "ElectricBorderTiling", true)
        onSwitched: on => page.set("Windows", "ElectricBorderTiling", on)
    }
    SwitchCard {
        iconName: "window-maximize"
        title: i18n("Maximize by dragging to the top")
        subtitle: i18n("Drag a window to the top edge to fill the screen")
        isOn: page.get("Windows", "ElectricBorderMaximize", true)
        onSwitched: on => page.set("Windows", "ElectricBorderMaximize", on)
    }
    ComboCard {
        iconName: "window-duplicate"
        title: i18n("Task switcher (Alt+Tab)")
        subtitle: i18n("How open windows are shown")
        model: {
            const list = [
            { value: "org.kde.breeze.desktop", text: i18n("Breeze (list with previews)") },
            { value: "thumbnail_grid", text: i18n("Thumbnail grid") },
            { value: "big_icons", text: i18n("Large icons") },
            { value: "compact", text: i18n("Compact list") },
            { value: "sidebar", text: i18n("Sidebar") },
            { value: "coverswitch", text: i18n("Cover switch") },
            { value: "flipswitch", text: i18n("Flip switch") }
            ];
            const cur = page.get("TabBox", "LayoutName", "org.kde.breeze.desktop");
            if (!list.some(l => l.value === cur)) list.push({ value: cur, text: cur });
            return list;
        }
        value: page.get("TabBox", "LayoutName", "org.kde.breeze.desktop")
        onActivated: v => page.set("TabBox", "LayoutName", v)
    }
    SwitchCard {
        iconName: "virtual-desktops"
        title: i18n("Alt+Tab shows windows of all desktops")
        isOn: page.get("TabBox", "DesktopMode", 1) === 0
        onSwitched: on => page.set("TabBox", "DesktopMode", on ? 0 : 1)
    }

    // ---- Desktops ------------------------------------------------------
    SectionLabel { text: i18n("Desktops") }
    Repeater {
        model: page.desktops
        delegate: SettingCard {
            id: desk
            required property var modelData
            required property int index
            iconName: "user-desktop"
            title: modelData[2]
            subtitle: modelData[1] === page.currentDesktop ? i18n("Current desktop") : ""
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.ToolButton {
                    icon.name: "edit-rename"
                    onClicked: { renameDialog.desktopId = desk.modelData[1]; renameDialog.open(); }
                    QQC2.ToolTip.text: i18n("Rename")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    enabled: page.desktops.length > 1
                    onClicked: page.desktopCall("removeDesktop", [desk.modelData[1]])
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        id: addCard
        iconName: "list-add"
        title: i18n("Add a desktop")
        chevron: false
        onClicked: page.desktopCall("createDesktop", [page.desktops.length, i18n("Desktop %1", page.desktops.length + 1)])
        QQC2.Button {
            text: i18n("Add")
            icon.name: "list-add"
            onClicked: addCard.clicked()
        }
    }
    ComboCard {
        visible: page.desktops.length > 1
        iconName: "view-grid"
        title: i18n("Rows")
        model: [1, 2, 3, 4].filter(n => n <= page.desktops.length).map(n => ({ value: n, text: String(n) }))
        value: page.rows
        comboWidth: Kirigami.Units.gridUnit * 5
        onActivated: v => { Sys.setProp("session", "org.kde.KWin", "/VirtualDesktopManager", page.vdm, "rows", v, "u"); }
    }
    SwitchCard {
        visible: page.desktops.length > 1
        iconName: "media-playlist-repeat"
        title: i18n("Wrap around when switching")
        subtitle: i18n("From the last desktop go on to the first")
        isOn: { Sys.revision; return !!Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", page.vdm, "navigationWrappingAround"); }
        onSwitched: on => Sys.setProp("session", "org.kde.KWin", "/VirtualDesktopManager", page.vdm, "navigationWrappingAround", on, "b")
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "transform-move"
        title: i18n("Screen edges")
        subtitle: i18n("Actions when the pointer reaches a corner")
        onClicked: page.moduleClicked("kcm_kwinscreenedges")
    }
    SettingCard {
        iconName: "window"
        title: i18n("Window behaviour")
        subtitle: i18n("Focus, title bar actions, moving windows")
        onClicked: page.moduleClicked("kcm_kwinoptions")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("The complete KDE modules for desktops and the task switcher")
        onClicked: page.moduleClicked("kcm_kwin_virtualdesktops")
    }

    QQC2.Dialog {
        id: renameDialog
        property string desktopId
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: i18n("Rename desktop")
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onOpened: {
            const d = page.desktops.find(x => x[1] === desktopId);
            nameField.text = d ? d[2] : "";
            nameField.selectAll();
            nameField.forceActiveFocus();
        }
        QQC2.TextField {
            id: nameField
            width: Kirigami.Units.gridUnit * 18
            onAccepted: renameDialog.accept()
        }
        onAccepted: if (nameField.text.trim() !== "") page.desktopCall("setDesktopName", [desktopId, nameField.text.trim()])
    }
}
