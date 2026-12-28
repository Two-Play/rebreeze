/*
    Left of the views: "New event", a small month to jump to a day, the
    calendars with their colours (a click shows or hides one, the menu
    edits, exports or removes it), a way to add, import or follow a
    calendar, and the settings at the bottom.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

ColumnLayout {
    id: side

    required property var host
    readonly property alias mini: mini
    spacing: Kirigami.Units.smallSpacing
    clip: true

    AccentButton {
        objectName: "newEvent"
        text: i18n("New event")
        icon.name: "list-add"
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: Kirigami.Units.smallSpacing
        onClicked: side.host.newEvent(side.host.day, -2, -1)
        QQC2.ToolTip.text: i18nc("%1: a keyboard shortcut", "New event (%1)", "Ctrl+N")
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    MiniMonth {
        id: mini
        objectName: "miniMonth"
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: Kirigami.Units.largeSpacing
        dots: true
        chosen: side.host.day
        onPicked: d => side.host.select(d)
        // follows the day the views show
        Connections {
            target: side.host
            function onDayChanged() { if (!mini.activeFocus) mini.day = side.host.day; }
        }
        Component.onCompleted: day = side.host.day
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.rightMargin: Kirigami.Units.smallSpacing
        Layout.topMargin: Kirigami.Units.largeSpacing
        QQC2.Label {
            text: i18n("Calendars")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Layout.fillWidth: true
        }
        BarButton {
            id: addButton
            objectName: "addCalendar"
            icon.name: "list-add"
            text: i18n("Add, import or follow a calendar")
            onClicked: addMenu.popup(addButton, 0, addButton.height, [
                { id: "new", text: i18n("New calendar…"), icon: "view-calendar" },
                { id: "import", text: i18n("Import a file…"), icon: "document-import" },
                { id: "subscribe", text: i18n("Follow an address…"), icon: "network-connect" }])
        }
    }
    Native.NativeMenu {
        id: addMenu
        onTriggered: key => {
            if (key === "new") side.host.calendarDialog.openNew();
            else if (key === "subscribe") side.host.calendarDialog.openSubscribe();
            else if (key === "import") side.host.askImport("");
        }
    }

    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        ColumnLayout {
            width: parent.width
            spacing: 0
            Repeater {
                model: Store.calendars
                QQC2.AbstractButton {
                    id: entry
                    required property var modelData
                    objectName: "calendar-" + modelData.id
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                    Layout.rightMargin: Kirigami.Units.smallSpacing
                    implicitHeight: Kirigami.Units.gridUnit * 1.9
                    checkable: true
                    checked: modelData.visible
                    hoverEnabled: true
                    onClicked: Store.setVisible(modelData.id, !modelData.visible)
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: modelData.error !== "" ? i18nc("%1: name of a calendar, %2: what is wrong with it", "%1, problem: %2", modelData.name, modelData.error)
                                                            : modelData.name
                    Accessible.checkable: true
                    Accessible.checked: modelData.visible
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Menu) { entry.openMenu(); event.accepted = true; }
                    }
                    function openMenu() {
                        const c = modelData, e = [];
                        if (c.holidays) {
                            e.push({ id: "settings", text: i18n("Choose the region…"), icon: "configure" });
                        } else {
                            e.push({ id: "edit", text: i18n("Name and colour…"), icon: "document-edit" });
                            if (c.subscription) e.push({ id: "refresh", text: i18n("Read again now"), icon: "view-refresh" });
                            else if (!c.readOnly) e.push({ id: "import", text: i18n("Import a file into it…"), icon: "document-import" });
                            if (c.error === "") e.push({ id: "export", text: i18n("Export as a file…"), icon: "document-export" });
                            e.push({ separator: true });
                            e.push({ id: "remove", text: c.subscription ? i18n("Stop following") : i18n("Remove…"), icon: "edit-delete" });
                        }
                        entryMenu.target = c;
                        entryMenu.popup(more, 0, more.height, e);
                    }
                    background: Rectangle {
                        radius: Style.radius
                        color: entry.hovered ? Style.navHover : "transparent"
                        border.width: entry.visualFocus ? 2 : 0
                        border.color: Style.accent
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Rectangle {
                            Layout.leftMargin: Kirigami.Units.largeSpacing
                            width: Kirigami.Units.gridUnit * 0.95
                            height: width
                            radius: Style.radiusSmall
                            color: entry.modelData.visible ? entry.modelData.color : "transparent"
                            border.width: 2
                            border.color: entry.modelData.color
                            Kirigami.Icon {
                                anchors.fill: parent
                                anchors.margins: 1
                                visible: entry.modelData.visible
                                source: "checkmark"
                                isMask: true
                                color: "white"
                            }
                        }
                        QQC2.Label {
                            textFormat: Text.PlainText
                            text: entry.modelData.name
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            opacity: entry.modelData.visible ? 1 : 0.65
                        }
                        Kirigami.Icon {
                            objectName: "problem"
                            visible: entry.modelData.error !== ""
                            source: "data-warning"
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: Kirigami.Units.iconSizes.small
                            QQC2.ToolTip.text: entry.modelData.error
                            QQC2.ToolTip.visible: entry.hovered && entry.modelData.error !== ""
                        }
                        Kirigami.Icon {
                            visible: entry.modelData.subscription && entry.modelData.error === ""
                            source: "network-connect"
                            isMask: true
                            color: Style.subText
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: Kirigami.Units.iconSizes.small
                        }
                        BarButton {
                            id: more
                            objectName: "calendarMenu"
                            icon.name: "overflow-menu"
                            text: i18nc("%1: name of a calendar", "More for “%1”", entry.modelData.name)
                            opacity: entry.hovered || activeFocus || entryMenu.opened ? 1 : 0.35
                            onClicked: entry.openMenu()
                        }
                    }
                }
            }
        }
    }
    Native.NativeMenu {
        id: entryMenu
        property var target: null
        onTriggered: key => {
            const c = target;
            if (!c) return;
            if (key === "edit") side.host.calendarDialog.openEdit(c);
            else if (key === "refresh") Store.refresh(c.id);
            else if (key === "import") side.host.askImport(c.id);
            else if (key === "export") side.host.askExport(c);
            else if (key === "remove") side.host.askRemoveCalendar(c);
            else if (key === "settings") side.host.openPage("settings");
        }
    }

    NavItem {
        objectName: "nav-settings"
        text: i18n("Settings")
        iconName: "configure"
        selected: side.host.page === "settings"
        onClicked: side.host.openPage(side.host.page === "settings" ? "calendar" : "settings")
    }
    Item { implicitHeight: Kirigami.Units.smallSpacing }
}
