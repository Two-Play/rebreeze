/*
    A page that scrolls as a whole: its content in a column with room on
    both sides and a maximum width, so long lines stay readable on wide
    windows.

    ScrollPage { PageTitle { … }; Card { … } }

    The PageTitle stays at the top in a smaller size once it has scrolled
    away (PinnedHeader).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.ScrollView {
    id: page

    default property alias content: column.data
    property real maximumWidth: Kirigami.Units.gridUnit * 48
    property alias columnSpacing: column.spacing
    readonly property real columnWidth: column.width
    readonly property real columnX: column.x

    contentWidth: availableWidth
    // room below the last entry, as much as at the sides: it does not
    // stick to the bottom edge when scrolled to the end
    property real bottomMargin: Kirigami.Units.gridUnit * 1.5
    contentHeight: column.implicitHeight + bottomMargin
    // sized by the window: breaks the implicitWidth ↔ availableWidth loop
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    // the page's own title, if it has one in its column
    readonly property Item pageTitle: {
        const kids = column.children;
        for (let i = 0; i < kids.length; ++i)
            if (kids[i].isPageTitle === true && kids[i].pinned && kids[i].visible) return kids[i];
        return null;
    }

    PinnedHeader {
        view: page
        leftMargin: column.x
        contentWidth: column.width
        shown: page.pageTitle !== null && page.contentItem.contentY > page.pageTitle.y + page.pageTitle.height - Kirigami.Units.largeSpacing
        Kirigami.Heading {
            text: page.pageTitle ? page.pageTitle.title : ""
            level: 2
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
            Accessible.ignored: true
        }
    }

    // keyboard: the focused element scrolls into view; Page up/down, Home
    // and End scroll the page (keys a control handles itself never get here)
    function ensureVisible(item) {
        const flick = page.contentItem;
        if (!item || !flick || flick.contentY === undefined) return;
        for (let p = item; p; p = p.parent) {
            if (p === column) break;
            if (p === null || p === page) return;   // not part of this page
        }
        const top = item.mapToItem(flick.contentItem, 0, 0).y;
        const bottom = top + item.height;
        const margin = Kirigami.Units.gridUnit;
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        if (top - margin < flick.contentY)
            flick.contentY = Math.max(0, top - margin);
        else if (bottom + margin > flick.contentY + flick.height)
            flick.contentY = Math.min(maxY, bottom + margin - flick.height);
    }
    Connections {
        target: page.Window.window
        function onActiveFocusItemChanged() { page.ensureVisible(page.Window.window.activeFocusItem); }
    }
    Keys.onPressed: event => {
        const flick = page.contentItem;
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        if (event.key === Qt.Key_PageDown) flick.contentY = Math.min(maxY, flick.contentY + flick.height * 0.9);
        else if (event.key === Qt.Key_PageUp) flick.contentY = Math.max(0, flick.contentY - flick.height * 0.9);
        else if (event.key === Qt.Key_Home) flick.contentY = 0;
        else if (event.key === Qt.Key_End) flick.contentY = maxY;
        else return;
        event.accepted = true;
    }

    ColumnLayout {
        id: column
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, page.maximumWidth)
        x: Math.max(Kirigami.Units.gridUnit * 1.5, (page.availableWidth - width) / 2)
        spacing: Kirigami.Units.smallSpacing * 2
        Item { implicitHeight: Kirigami.Units.smallSpacing }
    }
}
