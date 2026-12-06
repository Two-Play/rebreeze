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

    ColumnLayout {
        id: column
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, page.maximumWidth)
        x: Math.max(Kirigami.Units.gridUnit * 1.5, (page.availableWidth - width) / 2)
        spacing: Kirigami.Units.smallSpacing * 2
        Item { implicitHeight: Kirigami.Units.smallSpacing }
    }
}
