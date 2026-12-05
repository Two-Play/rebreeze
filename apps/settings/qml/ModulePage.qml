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

Item {
    id: page

    property string moduleId
    readonly property var info: Catalog.module(moduleId)
    readonly property var category: Catalog.category(info.category || "")
    property QtObject kcm: null
    readonly property bool dirty: kcm !== null && kcm.needsSave
    signal categoryClicked(string id)

    // KAbstractConfigModule::Button
    readonly property int buttonDefault: 2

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
            Layout.topMargin: Kirigami.Units.gridUnit * 1.2
            Layout.bottomMargin: Kirigami.Units.largeSpacing

            QQC2.Label {
                id: crumb
                text: (page.category.name || "") + "  ›"
                color: crumbArea.containsMouse ? Style.accent : Style.subText
                MouseArea {
                    id: crumbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.categoryClicked(page.info.category)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Kirigami.Heading {
                    text: page.info.name || ""
                    level: 1
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.ToolButton {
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
            pageStack.globalToolBar.showNavigationButtons: Kirigami.ApplicationHeaderStyle.ShowBackButton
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
