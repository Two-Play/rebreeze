/*
    All apps of a category, or what a search found, as a grid of cards:
    finer categories as chips, filters for the source and installed apps,
    the order, and pages of 60 apps.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store
import ReBreeze.Ui.Native

// the grid itself scrolls (one view, so only the visible cards exist)
GridView {
    id: grid
    objectName: "grid"

    property string category
    property string subcategory
    property string query
    // the category's name, shown as the title
    property string title
    readonly property bool isSearch: query !== ""
    // the filters, kept while going through the categories
    property alias kindIndex: kindState.currentIndex
    property alias hideInstalled: hideState.checked
    property alias sortIndex: sortState.currentIndex
    signal openApp(string id)
    signal chooseSubcategory(string id)

    readonly property real maxWidth: Kirigami.Units.gridUnit * 66
    readonly property real gridWidth: Math.min(width - Kirigami.Units.gridUnit * 3, maxWidth)
    readonly property int columns: Math.max(1, Math.floor((gridWidth + Kirigami.Units.largeSpacing) / (Kirigami.Units.gridUnit * 15)))

    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20
    clip: true
    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

    AppModel {
        id: apps
        objectName: "browseModel"
        category: grid.isSearch ? "" : grid.category
        subcategory: grid.isSearch ? "" : grid.subcategory
        search: grid.query
        kind: ["", "flatpak", "package"][kindState.currentIndex] || ""
        hideInstalled: hideState.checked
        sort: sortState.currentIndex === 1 ? "released" : "name"
        pageSize: 60
        onPageChanged: grid.positionViewAtBeginning()
    }
    readonly property var subcategories: isSearch ? [] : Store.subcategories(category)

    // the controls live in the header, which the view may rebuild: their
    // state is kept here
    QtObject { id: kindState; property int currentIndex: 0 }
    QtObject { id: hideState; property bool checked: false }
    QtObject { id: sortState; property int currentIndex: 0 }

    // a rounded chip for a finer category
    component Chip: QQC2.AbstractButton {
        id: chip
        property bool current: false
        hoverEnabled: true
        checkable: false
        leftPadding: Kirigami.Units.gridUnit * 0.7
        rightPadding: Kirigami.Units.gridUnit * 0.7
        topPadding: Kirigami.Units.smallSpacing * 1.5
        bottomPadding: Kirigami.Units.smallSpacing * 1.5
        background: Rectangle {
            radius: height / 2
            color: chip.current ? Style.accent : chip.down ? Style.chip : chip.hovered ? Style.chipHover : Style.chip
            border.color: chip.current ? Style.accent : Style.chipBorder
            Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
        }
        contentItem: QQC2.Label {
            text: chip.text
            color: chip.current ? Style.onAccent : Style.text
            font.weight: chip.current ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
        }
    }

    // the grid keeps its maximum width in the middle of the page
    leftMargin: Math.max(Kirigami.Units.gridUnit * 1.5, (width - grid.gridWidth) / 2)
    rightMargin: Math.max(0, width - leftMargin - grid.gridWidth)
    model: apps
    cellWidth: Math.floor(grid.gridWidth / grid.columns)
    cellHeight: Kirigami.Units.gridUnit * 5.4 + Kirigami.Units.largeSpacing
    reuseItems: true
    // the title stays at the top once it has scrolled away
    PinnedHeader {
        objectName: "pinnedHeader"
        view: grid
        leftMargin: grid.leftMargin
        contentWidth: grid.gridWidth
        shown: grid.headerItem !== null && grid.contentY - grid.originY > Kirigami.Units.gridUnit * 3
        Kirigami.Heading {
            text: grid.isSearch ? i18n("Results for “%1”", grid.query) : grid.title
            level: 2
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
            Accessible.ignored: true
        }
    }
    header: ColumnLayout {
        width: grid.gridWidth
        spacing: 0
        Item { implicitHeight: Kirigami.Units.smallSpacing }
        PageTitle {
            title: grid.isSearch ? i18n("Results for “%1”", grid.query) : grid.title
            subtitle: apps.pageCount > 1
                ? i18np("%1 app", "%1 apps", apps.total) + " · " + i18n("page %1 of %2", apps.page + 1, apps.pageCount)
                : i18np("%1 app", "%1 apps", apps.total)
        }
        // finer categories: one line, the most common first (the chosen one
        // always in front); everything else in the "More" menu
        RowLayout {
            objectName: "subcategories"
            visible: grid.subcategories.length > 0
            spacing: Kirigami.Units.smallSpacing * 1.5
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            Chip {
                text: i18n("All")
                current: grid.subcategory === ""
                onClicked: grid.chooseSubcategory("")
            }
            Item {
                id: chipLane
                clip: true
                Layout.fillWidth: true
                implicitHeight: chipRow.implicitHeight
                readonly property var ordered: {
                    const list = grid.subcategories.slice();
                    const i = list.findIndex(c => c.id === grid.subcategory);
                    if (i > 0) list.unshift(list.splice(i, 1)[0]);
                    return list;
                }
                Row {
                    id: chipRow
                    spacing: Kirigami.Units.smallSpacing * 1.5
                    Repeater {
                        model: chipLane.ordered
                        delegate: Chip {
                            required property var modelData
                            text: modelData.name
                            current: grid.subcategory === modelData.id
                            // only chips that fit whole are shown (they keep
                            // their place, so the row does not shift)
                            readonly property bool fits: x + width <= chipLane.width
                            opacity: fits ? 1 : 0
                            enabled: fits
                            onClicked: grid.chooseSubcategory(current ? "" : modelData.id)
                        }
                    }
                }
            }
            Chip {
                id: moreChip
                objectName: "moreSubcategories"
                text: i18n("More") + "  ▾"
                visible: chipRow.childrenRect.width > chipLane.width
                onClicked: moreMenu.popup(moreChip, moreChip.width, moreChip.height + Kirigami.Units.smallSpacing,
                    grid.subcategories.slice().sort((a, b) => a.name.localeCompare(b.name)).map(c => ({
                        id: c.id, text: c.name + "  (" + c.count + ")", checkable: true, checked: grid.subcategory === c.id
                    })))
                NativeMenu {
                    id: moreMenu
                    rightAligned: true
                    onTriggered: id => grid.chooseSubcategory(grid.subcategory === id ? "" : id)
                }
            }
        }
        // filters and order
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            QQC2.Label {
                text: i18n("Source")
                color: Style.subText
            }
            QQC2.ComboBox {
                objectName: "kindFilter"
                model: [i18n("All sources"), i18n("Flatpak"), i18n("System packages")]
                currentIndex: kindState.currentIndex
                onActivated: kindState.currentIndex = currentIndex
            }
            QQC2.CheckBox {
                objectName: "hideInstalled"
                text: i18n("Hide installed apps")
                checked: hideState.checked
                onToggled: hideState.checked = checked
            }
            Item { Layout.fillWidth: true }
            QQC2.Label {
                visible: !grid.isSearch
                text: i18n("Order")
                color: Style.subText
            }
            QQC2.ComboBox {
                objectName: "sortOrder"
                visible: !grid.isSearch
                model: [i18n("Name"), i18n("Newest release")]
                currentIndex: sortState.currentIndex
                onActivated: sortState.currentIndex = currentIndex
            }
        }
        // nothing found
        ColumnLayout {
            visible: apps.total === 0
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 3
            Kirigami.Icon {
                source: "edit-find"
                isMask: true
                color: Style.subText
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                Layout.preferredHeight: Kirigami.Units.iconSizes.huge
            }
            QQC2.Label {
                text: grid.isSearch && kindState.currentIndex === 0 && !hideState.checked
                    ? i18n("No app found. Try another word.") : i18n("No app matches these filters.")
                color: Style.subText
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }
    // page buttons: first, a few around the current one, last
    footer: Item {
        width: grid.gridWidth
        height: pager.visible ? pager.implicitHeight + Kirigami.Units.gridUnit * 3 : Kirigami.Units.gridUnit * 2
        RowLayout {
            id: pager
            objectName: "pager"
            visible: apps.pageCount > 1
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.smallSpacing
            readonly property var pages: {
                const n = apps.pageCount, p = apps.page, out = [];
                for (let i = 0; i < n; ++i) {
                    if (i === 0 || i === n - 1 || Math.abs(i - p) <= 2) out.push(i);
                    else if (out[out.length - 1] !== -1) out.push(-1);
                }
                return out;
            }
            QQC2.ToolButton {
                objectName: "previousPage"
                icon.name: "go-previous"
                enabled: apps.page > 0
                onClicked: apps.page = apps.page - 1
                Accessible.name: i18n("Previous page")
            }
            Repeater {
                model: pager.pages
                delegate: QQC2.ToolButton {
                    required property int modelData
                    text: modelData < 0 ? "…" : String(modelData + 1)
                    enabled: modelData >= 0
                    checked: modelData === apps.page
                    implicitWidth: Math.max(implicitHeight, implicitContentWidth + leftPadding + rightPadding)
                    onClicked: apps.page = modelData
                }
            }
            QQC2.ToolButton {
                objectName: "nextPage"
                icon.name: "go-next"
                enabled: apps.page < apps.pageCount - 1
                onClicked: apps.page = apps.page + 1
                Accessible.name: i18n("Next page")
            }
        }
    }
    delegate: Item {
        id: cell
        required property var model
        width: grid.cellWidth
        height: grid.cellHeight
        AppCard {
            x: 0
            width: cell.width - Kirigami.Units.largeSpacing
            height: cell.height - Kirigami.Units.largeSpacing
            appId: cell.model.appId
            name: cell.model.name
            summary: cell.model.summary
            iconSource: cell.model.iconSource
            sources: cell.model.sources
            installed: cell.model.installed
            busy: cell.model.busy
            progress: cell.model.progress
            onClicked: grid.openApp(appId)
        }
    }
}
