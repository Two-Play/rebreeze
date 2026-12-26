/*
    The side panel (F9): a folder as workspace – its tree of folders and
    files, a click opens a file – and the list of open documents.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Editor
import ReBreeze.Ui

Rectangle {
    id: panel

    // the window's tabs (ListModel: kind, title, modified, path)
    property var tabs: null
    property int currentIndex: 0
    property string page: Config.workspace !== "" ? "folder" : "documents"
    signal openRequested(string path)
    signal activated(int index)
    signal closeRequested(int index)
    signal folderRequested()
    signal findInFolderRequested(string folder)

    readonly property alias tree: tree
    readonly property alias documentList: docList
    function showFolder() { page = "folder"; }

    color: Style.glass ? Style.alpha(Style.window, 0.25) : "transparent"

    WorkspaceModel {
        id: workspace
        folder: Config.workspace
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing * 2
        spacing: Kirigami.Units.smallSpacing * 2

        PillTabs {
            objectName: "sideTabs"
            Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
            model: [{ value: "folder", text: i18n("Folder") }, { value: "documents", text: i18n("Documents") }]
            value: panel.page
            onPicked: v => panel.page = v
        }

        // ---- the folder ---------------------------------------------------------
        ColumnLayout {
            visible: panel.page === "folder"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                visible: Config.workspace !== ""
                spacing: 0
                Kirigami.Icon {
                    source: "folder"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                QQC2.Label {
                    objectName: "workspaceName"
                    text: App.fileName(Config.workspace)
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                    QQC2.ToolTip.text: Config.workspace
                    QQC2.ToolTip.visible: nameHover.hovered
                    HoverHandler { id: nameHover }
                }
                QQC2.ToolButton {
                    icon.name: "folder-saved-search"
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: i18n("Find in this folder")
                    Accessible.name: i18n("Find in this folder")
                    QQC2.ToolTip.visible: hovered
                    onClicked: panel.findInFolderRequested(Config.workspace)
                }
                QQC2.ToolButton {
                    icon.name: "folder-open"
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: i18n("Another folder…")
                    Accessible.name: i18n("Another folder…")
                    QQC2.ToolTip.visible: hovered
                    onClicked: panel.folderRequested()
                }
                QQC2.ToolButton {
                    icon.name: "window-close-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: i18n("Close the folder")
                    Accessible.name: i18n("Close the folder")
                    QQC2.ToolTip.visible: hovered
                    onClicked: Config.workspace = ""
                }
            }

            // no folder yet
            ColumnLayout {
                visible: Config.workspace === ""
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    text: i18n("Open a folder to see its files here and search in them.")
                    color: Style.subText
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }
                QQC2.Button {
                    Layout.alignment: Qt.AlignHCenter
                    text: i18n("Open folder…")
                    icon.name: "folder-open"
                    onClicked: panel.folderRequested()
                }
            }
            // keeps the page filled without a folder; else the layout
            // centres it and the page tabs above jump down
            Item {
                visible: Config.workspace === ""
                Layout.fillHeight: true
            }

            TreeView {
                id: tree
                objectName: "folderTree"
                visible: Config.workspace !== ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: workspace
                rootIndex: workspace.folderIndex
                boundsBehavior: Flickable.StopAtBounds
                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

                delegate: Item {
                    id: row
                    required property TreeView treeView
                    required property bool expanded
                    required property bool hasChildren
                    required property int depth
                    required property int row
                    required property var model
                    readonly property bool folder: model.isFolder
                    readonly property bool open: !folder && panel.isOpen(model.path)
                    implicitWidth: tree.width
                    implicitHeight: Style.rowHeight
                    // reachable by keyboard: Tab, arrows open and close folders, Enter opens
                    activeFocusOnTab: true
                    Accessible.role: Accessible.TreeItem
                    Accessible.name: row.model.display
                    Accessible.focusable: true
                    function activate() {
                        if (row.folder) row.treeView.toggleExpanded(row.row);
                        else panel.openRequested(row.model.path);
                    }
                    Keys.onReturnPressed: activate()
                    Keys.onEnterPressed: activate()
                    Keys.onSpacePressed: activate()
                    Keys.onRightPressed: if (row.folder && !row.expanded) row.treeView.expand(row.row)
                    Keys.onLeftPressed: if (row.folder && row.expanded) row.treeView.collapse(row.row)
                    Keys.onDownPressed: nextItemInFocusChain(true).forceActiveFocus()
                    Keys.onUpPressed: nextItemInFocusChain(false).forceActiveFocus()

                    NavHighlight {
                        anchors.fill: parent
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        hovered: rowHover.hovered
                        selected: row.open && panel.currentPath === row.model.path
                        focused: row.activeFocus
                    }
                    HoverHandler { id: rowHover }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Kirigami.Units.smallSpacing + row.depth * Kirigami.Units.gridUnit * 0.9
                        spacing: Kirigami.Units.smallSpacing
                        Chevron {
                            direction: "right"
                            opacity: row.folder ? 1 : 0
                            open: row.expanded
                            color: Style.subText
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        }
                        Kirigami.Icon {
                            source: row.folder ? (row.expanded ? "folder-open" : "folder") : row.model.iconName
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        }
                        QQC2.Label {
                            text: row.model.display
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.weight: row.open ? Font.DemiBold : Font.Normal
                            Layout.fillWidth: true
                        }
                    }
                    TapHandler {
                        onTapped: {
                            if (row.folder) row.treeView.toggleExpanded(row.row);
                            else panel.openRequested(row.model.path);
                        }
                    }
                }
            }
        }

        // ---- the open documents -------------------------------------------------------
        ListView {
            id: docList
            objectName: "documentList"
            visible: panel.page === "documents"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: panel.tabs
            spacing: 1
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            delegate: QQC2.ItemDelegate {
                id: entry
                required property int index
                required property string kind
                required property string title
                required property bool modified
                required property string path
                width: docList.width
                height: Style.navHeight
                visible: kind === "editor"
                onClicked: panel.activated(index)
                background: NavHighlight {
                    hovered: entry.hovered
                    selected: entry.index === panel.currentIndex
                }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing * 2
                    Kirigami.Icon {
                        source: entry.path !== "" ? App.iconFor(entry.path) : "text-plain"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        QQC2.Label {
                            text: entry.title
                            textFormat: Text.PlainText
                            font.italic: entry.modified
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            visible: entry.path !== ""
                            text: entry.path !== "" ? App.folderOf(entry.path) : ""
                            textFormat: Text.PlainText
                            color: Style.subText
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }
                    }
                    Rectangle {
                        visible: entry.modified && !entry.hovered
                        width: Kirigami.Units.gridUnit * 0.45
                        height: width
                        radius: width / 2
                        color: Style.accent
                        Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                    }
                    QQC2.ToolButton {
                        visible: entry.hovered
                        icon.name: "window-close-symbolic"
                        icon.width: Kirigami.Units.iconSizes.small
                        icon.height: Kirigami.Units.iconSizes.small
                        onClicked: panel.closeRequested(entry.index)
                        QQC2.ToolTip.text: i18n("Close")
                        Accessible.name: i18n("Close")
                        QQC2.ToolTip.visible: hovered
                    }
                }
            }
        }
    }

    // which files are open, for the tree
    readonly property string currentPath: tabs && currentIndex < tabs.count ? tabs.get(currentIndex).path : ""
    property int openStamp: 0
    Connections {
        target: panel.tabs
        function onCountChanged() { panel.openStamp++; }
        function onDataChanged() { panel.openStamp++; }
    }
    function isOpen(path) {
        openStamp;
        if (!tabs) return false;
        for (let i = 0; i < tabs.count; ++i)
            if (tabs.get(i).path === path) return true;
        return false;
    }
}
