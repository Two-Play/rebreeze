/*
    Hosts a KDE settings module in our frame: breadcrumb and title on top,
    the module's own pages in the middle (with its sub-pages, like
    KCMUtils does) and a bar with Apply/Reset that only appears when
    there are unsaved changes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Item {
    id: page

    property string moduleId
    readonly property var info: Catalog.module(moduleId)
    readonly property var area: Nav.area(Nav.areaOf(moduleId))
    property QtObject kcm: null
    // KAbstractConfigModule::Button
    readonly property int buttonDefault: 2
    readonly property int buttonApply: 4
    // modules without an Apply button save every change themselves (like
    // in System Settings); only the others get the bar and the question
    readonly property bool hasApply: kcm !== null && (kcm.buttons & buttonApply) !== 0
    readonly property bool dirty: hasApply && kcm.needsSave
    signal categoryClicked(string id)

    // sub-pages the user opened inside the module: "back" closes them first
    property int baseDepth: 1
    readonly property bool innerBack: kcm !== null && kcm.depth > baseDepth
    function goBack() {
        if (innerBack) kcm.pop();
    }

    // the module pages draw on our surface instead of their own background
    function adopt(item) {
        if (item && item.background) item.background.visible = false;
        return item;
    }

    function apply() {
        ModuleHost.save();
    }
    function reset() {
        ModuleHost.reload();
    }

    Component.onCompleted: {
        kcm = ModuleHost.load(moduleId);
        if (!kcm) return;
        host.pageStack.push(adopt(kcm.mainUi));
        for (let i = 0; i < kcm.depth - 1; ++i) {
            host.pageStack.push(adopt(ModuleHost.subPage(i)));
        }
        baseDepth = kcm.depth;
    }
    Component.onDestruction: {
        host.pageStack.clear();
        ModuleHost.release();
    }

    Connections {
        target: page.kcm
        function onPagePushed(item) { host.pageStack.push(page.adopt(item)); }
        function onPageRemoved() { host.pageStack.pop(); }
        function onCurrentIndexChanged(index) { host.pageStack.columnView.currentIndex = index; }
        function onNeedsSaveChanged() {
            if (!page.hasApply && page.kcm.needsSave) Qt.callLater(ModuleHost.save);
        }
    }
    Connections {
        target: host.pageStack
        function onCurrentIndexChanged() {
            if (page.kcm && page.kcm.currentIndex !== host.pageStack.currentIndex) {
                ModuleHost.setCurrentIndex(host.pageStack.currentIndex);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Header ------------------------------------------------------
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
            Layout.rightMargin: Kirigami.Units.gridUnit * 1.5
            Layout.bottomMargin: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true
                PageHeader {
                    category: page.area.id
                    title: page.info.name || ""
                    // titles of the sub-pages the user opened in the module
                    trail: {
                        if (!page.kcm || page.kcm.depth <= page.baseDepth) return [];
                        const items = host.pageStack.items;
                        const list = [];
                        for (let i = page.baseDepth; i < items.length; ++i) list.push(items[i].title || "");
                        return list;
                    }
                    Layout.bottomMargin: 0
                    onCategoryClicked: id => page.categoryClicked(id)
                    onLevelClicked: index => { while (page.kcm && page.kcm.depth > page.baseDepth + index) page.kcm.pop(); }
                }
                QQC2.ToolButton {
                    Layout.alignment: Qt.AlignBottom
                    visible: page.kcm !== null && (page.kcm.buttons & page.buttonDefault) && !page.kcm.representsDefaults
                    text: i18n("Defaults")
                    icon.name: "edit-reset"
                    onClicked: ModuleHost.defaults()
                }
            }
        }

        // ---- The module --------------------------------------------------
        // ApplicationItem anchors itself to its parent, so it gets a plain host item
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: page.kcm !== null
            clip: true

        Kirigami.ApplicationItem {
            id: host
            anchors.fill: parent

            pageStack.separatorVisible: pageStack.depth > 0 && (pageStack.items[0].sidebarMode ?? false)
            // our header shows the title: only show the module's toolbar for sub-pages
            pageStack.globalToolBar.style: pageStack.depth > 1 ? Kirigami.ApplicationHeaderStyle.ToolBar : Kirigami.ApplicationHeaderStyle.None
            // the path in our title leads back, so no extra back arrow
            pageStack.globalToolBar.showNavigationButtons: Kirigami.ApplicationHeaderStyle.NoNavigationButtons
            pageStack.columnView.columnResizeMode: pageStack.items.length > 0
                && (pageStack.items[0].Kirigami.ColumnView.fillWidth || pageStack.items.filter(item => item.visible).length === 1)
                ? Kirigami.ColumnView.SingleColumn : Kirigami.ColumnView.FixedColumns
            pageStack.defaultColumnWidth: page.kcm && page.kcm.columnWidth > 0 ? page.kcm.columnWidth : Kirigami.Units.gridUnit * 15
            footer: null
            Keys.onReturnPressed: event => { event.accepted = true; }
            Keys.onEnterPressed: event => { event.accepted = true; }
        }
        }

        Kirigami.PlaceholderMessage {
            visible: page.kcm === null
            text: i18n("This page could not be opened")
            explanation: ModuleHost.error
            icon.name: "dialog-warning"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: Kirigami.Units.gridUnit * 2
        }

        // ---- Unsaved changes ---------------------------------------------
        Item {
            Layout.fillWidth: true
            implicitHeight: page.dirty ? bar.implicitHeight : 0
            clip: true
            Behavior on implicitHeight { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }

            Rectangle {
                id: bar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                implicitHeight: barRow.implicitHeight + Kirigami.Units.largeSpacing * 2
                color: Style.window
                Rectangle {
                    anchors.top: parent.top
                    width: parent.width
                    height: 1
                    color: Style.cardBorder
                }
                RowLayout {
                    id: barRow
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
                    anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
                    spacing: Kirigami.Units.largeSpacing
                    QQC2.Label {
                        text: i18n("Unsaved changes")
                        color: Style.subText
                        Layout.fillWidth: true
                    }
                    QQC2.Button {
                        text: i18n("Reset")
                        icon.name: "edit-undo"
                        onClicked: page.reset()
                    }
                    QQC2.Button {
                        text: i18n("Apply")
                        icon.name: "dialog-ok-apply"
                        highlighted: true
                        onClicked: page.apply()
                    }
                }
            }
        }
    }
}
