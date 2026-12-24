/*
    Navigation: sidebar header, entries, own entries, search, tabs and
    chevrons.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ScrollPage {
    id: page

    property string navChoice: "mail"
    property string tab: "general"
    property int tabIndex: 0

    PageTitle {
        title: i18n("Navigation")
        subtitle: i18n("The column on the left of every ReBreeze window, and tabs for the pages of a window")
    }

    Sample {
        title: "SidebarHeader"
        description: i18n("Top of the navigation: a round badge with an initial or an icon, a title, a short line and room for buttons.")
        code: `
            SidebarHeader { title: i18n("Task Manager"); iconName: "utilities-system-monitor" }
            SidebarHeader { title: userName; subtitle: i18n("Local account"); initial: userName.charAt(0) }`
        SidebarHeader {
            title: i18n("Test User")
            subtitle: i18n("Local account")
            initial: "T"
            Layout.margins: 0
            QQC2.ToolButton { icon.name: "configure"; Accessible.name: i18n("Settings") }
        }
        SidebarHeader {
            title: i18n("Task Manager")
            subtitle: i18n("An icon instead of an initial")
            iconName: "utilities-system-monitor"
            Layout.margins: 0
        }
    }

    Sample {
        title: "NavItem"
        description: i18n("One entry of the navigation: a single-colour icon and the name; the chosen one gets the accent pill, which grows in. Anything put inside shows on the right (a count, a badge).")
        code: `
            NavItem {
                text: i18n("Inbox"); iconName: "mail-folder-inbox"
                selected: page === "mail"
                onClicked: page = "mail"
                Label { text: "12" }       // on the right
            }`
        ColumnLayout {
            spacing: 2
            Layout.preferredWidth: Style.sidebarWidth
            Repeater {
                model: [{ id: "mail", text: i18n("Inbox"), icon: "mail-folder-inbox", count: "12" },
                        { id: "sent", text: i18n("Sent"), icon: "mail-folder-sent", count: "" },
                        { id: "drafts", text: i18n("Drafts"), icon: "document-edit", count: "3" },
                        { id: "trash", text: i18n("Trash"), icon: "user-trash", count: "" }]
                delegate: NavItem {
                    required property var modelData
                    objectName: "navSample-" + modelData.id
                    text: modelData.text
                    iconName: modelData.icon
                    selected: page.navChoice === modelData.id
                    onClicked: page.navChoice = modelData.id
                    Layout.leftMargin: 0
                    Layout.rightMargin: 0
                    Rectangle {
                        visible: modelData.count !== ""
                        implicitWidth: Math.max(height, countLabel.implicitWidth + Kirigami.Units.smallSpacing * 2)
                        implicitHeight: countLabel.implicitHeight + 2
                        radius: height / 2
                        color: Style.accentSoft
                        QQC2.Label { id: countLabel; anchors.centerIn: parent; text: modelData.count; color: Style.accent; font: Kirigami.Theme.smallFont }
                    }
                }
            }
        }
    }

    Sample {
        title: "NavHighlight"
        description: i18n("Only the background of a navigation entry (hover, selection, focus, the pill), for entries that need more than a NavItem – like the places of the file manager with their usage bars.")
        code: `
            ItemDelegate {
                background: NavHighlight { selected: current; hovered: parent.hovered; focused: parent.visualFocus }
            }`
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: [{ t: i18n("Plain"), s: false, h: false, f: false },
                        { t: i18n("Hovered"), s: false, h: true, f: false },
                        { t: i18n("Selected"), s: true, h: false, f: false },
                        { t: i18n("Keyboard focus"), s: false, h: false, f: true },
                        { t: i18n("Drop target"), s: false, h: false, f: false, d: true }]
                delegate: NavHighlight {
                    required property var modelData
                    implicitWidth: Kirigami.Units.gridUnit * 7
                    implicitHeight: Style.navHeight
                    selected: modelData.s
                    hovered: modelData.h
                    focused: modelData.f
                    highlight: modelData.d ? Style.dropTarget : "transparent"
                    QQC2.Label { anchors.centerIn: parent; text: modelData.t; color: Style.text }
                }
            }
        }
    }

    Sample {
        title: "SearchField"
        description: i18n("A text field with the magnifier in the text colour; Escape clears it.")
        code: `SearchField { placeholderText: i18n("Find a setting"); onTextChanged: … }`
        SearchField {
            id: searchSample
            objectName: "searchSample"
            placeholderText: i18n("Find a fruit")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: [i18n("Apple"), i18n("Banana"), i18n("Cherry"), i18n("Grape"), i18n("Lemon"), i18n("Mango"), i18n("Orange"), i18n("Pear")]
                    .filter(f => f.toLowerCase().indexOf(searchSample.text.toLowerCase()) >= 0)
                delegate: Rectangle {
                    required property string modelData
                    implicitWidth: fruit.implicitWidth + Kirigami.Units.largeSpacing * 2
                    implicitHeight: fruit.implicitHeight + Kirigami.Units.smallSpacing * 2
                    radius: height / 2
                    color: Style.chip
                    border.color: Style.chipBorder
                    QQC2.Label { id: fruit; anchors.centerIn: parent; text: parent.modelData; color: Style.text }
                }
            }
        }
    }

    Sample {
        title: "PillTabs"
        description: i18n("The pages of a window as tabs in a soft track; the pill slides to the chosen one. With the keyboard: Tab to it, then the arrow keys.")
        code: `
            PillTabs {
                model: [{ value: "general", text: i18n("General") }, …]
                value: page
                onPicked: v => page = v
            }`
        PillTabs {
            objectName: "pillTabs"
            model: [{ value: "general", text: i18n("General") },
                    { value: "look", text: i18n("Appearance") },
                    { value: "privacy", text: i18n("Privacy") },
                    { value: "about", text: i18n("About") }]
            value: page.tab
            onPicked: v => page.tab = v
        }
        QQC2.Label {
            text: i18n("Chosen: %1", page.tab)
            color: Style.subText
        }
    }

    Sample {
        title: "TabStrip"
        description: i18n("The tabs of a window with several pages, as in Files, Text Editor and Terminal: the active tab grows out of the page below, + opens a tab, ⌄ a menu. Middle click closes, tabs can be dragged to another place; when there are too many, the row scrolls and the wheel goes to the neighbour. As title bar it has the window buttons.")
        code: `
            TabStrip {
                model: tabModel                 // roles title, iconName, modified, toolTip
                currentIndex: current
                // or from the pages: pages: pageRepeater
                // tabInfo: (index, model, page) => ({ title: page.title, icon: page.iconName })
                newText: i18n("New document"); newShortcut: "Ctrl+N"
                onActivated: i => current = i
                onCloseRequested: i => tabModel.remove(i)
                onNewRequested: tabModel.append({ title: i18n("Untitled") })
                onMoveRequested: (from, to) => tabModel.move(from, to, 1)
            }`
        ListModel {
            id: sampleTabs
            ListElement { title: "README.md"; iconName: "text-markdown"; modified: false }
            ListElement { title: "main.cpp"; iconName: "text-x-c++src"; modified: true }
            ListElement { title: "notes.txt"; iconName: "text-plain"; modified: false }
        }
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            TabStrip {
                id: tabSample
                objectName: "tabStripSample"
                model: sampleTabs
                currentIndex: page.tabIndex
                newText: i18n("New document")
                newShortcut: "Ctrl+N"
                closeShortcut: "Ctrl+W"
                moreText: i18n("More")
                moreEntries: () => [{ id: "settings", text: i18n("Settings"), icon: "configure" }]
                Layout.fillWidth: true
                onActivated: i => page.tabIndex = i
                onCloseRequested: i => {
                    sampleTabs.remove(i);
                    page.tabIndex = Math.min(page.tabIndex, sampleTabs.count - 1);
                }
                onNewRequested: {
                    sampleTabs.append({ title: i18n("Untitled %1", sampleTabs.count + 1), iconName: "text-plain", modified: false });
                    page.tabIndex = sampleTabs.count - 1;
                }
                onMoveRequested: (from, to) => {
                    sampleTabs.move(from, to, 1);
                    page.tabIndex = to;
                }
            }
            Rectangle {
                color: Style.raised
                radius: Style.radius
                Layout.fillWidth: true
                implicitHeight: Kirigami.Units.gridUnit * 3
                QQC2.Label {
                    anchors.centerIn: parent
                    text: sampleTabs.count > 0 ? sampleTabs.get(Math.max(0, page.tabIndex)).title : ""
                    color: Style.subText
                }
            }
        }
    }

    Sample {
        title: "Chevron"
        description: i18n("Drawn, not an icon, so it is a chevron in every icon theme. It points where something leads and turns when it opens.")
        code: `
            Chevron { direction: "right" }                 // leads on
            Chevron { open: expander.expanded }            // ˅ turns to ˄
            Chevron { direction: "right"; open: menu.opened }`
        row: true
        Repeater {
            model: ["down", "right", "up", "left"]
            delegate: ColumnLayout {
                required property string modelData
                spacing: Kirigami.Units.smallSpacing
                Chevron { direction: modelData; size: Kirigami.Units.iconSizes.medium; color: Style.text; Layout.alignment: Qt.AlignHCenter }
                QQC2.Label { text: modelData; color: Style.subText; font: Kirigami.Theme.smallFont; Layout.alignment: Qt.AlignHCenter }
            }
        }
        QQC2.AbstractButton {
            id: turn
            objectName: "chevronToggle"
            checkable: true
            hoverEnabled: true
            text: checked ? i18n("Open") : i18n("Closed")
            padding: Kirigami.Units.largeSpacing
            background: CardBackground { control: turn }
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing * 2
                QQC2.Label { text: turn.text; color: Style.text }
                Chevron { open: turn.checked; color: Style.text }
            }
        }
        Item { Layout.fillWidth: true }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
