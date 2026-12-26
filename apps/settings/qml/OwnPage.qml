/*
    Frame of an own page: breadcrumb and title, then the content in a
    column of fixed maximum width; scrolls as a whole. Once the title has
    scrolled away, a smaller one stays at the top (PinnedHeader).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

QQC2.ScrollView {
    id: root

    property string area
    property string title
    // the page is the area itself (no breadcrumb back to it)
    // (only the landing page itself: another page of the same area, such as
    // the on-screen keyboard, has its breadcrumb)
    readonly property bool landing: Nav.landing[area] !== undefined && Nav.entry(Nav.landing[area]) !== null
                                    && Nav.entry(Nav.landing[area]).title === title
    default property alias content: column.data
    signal categoryClicked(string id)
    signal moduleClicked(string id)
    // deeper levels inside the page (e.g. one app's shortcuts), shown in
    // the title path; goToLevel(0) returns to the page itself. Going back
    // (Alt+Left, mouse button) leaves them first.
    property var trail: []
    property string description
    function goToLevel(index) {}
    readonly property bool innerBack: trail.length > 0
    function goBack() { goToLevel(trail.length - 1); }
    // a deeper level starts at its top, going back returns to the place left
    property var levelScroll: []
    property int depth: 0
    onTrailChanged: {
        const d = trail.length;
        if (d > depth) {
            levelScroll[depth] = contentItem.contentY;
            contentItem.contentY = 0;
        } else if (d < depth) {
            backScroll.target = levelScroll[d] || 0;
            backScroll.restart();
        }
        depth = d;
    }
    Timer {
        id: backScroll
        property real target
        interval: 60
        onTriggered: root.contentItem.contentY = Math.max(0, Math.min(target, root.contentItem.contentHeight - root.contentItem.height))
    }

    contentWidth: availableWidth
    // fixed implicit size: the page is sized by the window, this breaks the
    // implicitWidth ↔ availableWidth loop of ScrollView
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    PinnedHeader {
        objectName: "pinnedHeader"
        view: root
        leftMargin: pageColumn.x
        contentWidth: pageColumn.width
        shown: root.contentItem.contentY > fullHeader.y + fullHeader.height - Kirigami.Units.largeSpacing
        PageHeader {
            compact: true
            category: root.area
            title: root.title
            crumb: !root.landing
            trail: root.trail
            onCategoryClicked: id => root.categoryClicked(id)
            onLevelClicked: index => root.goToLevel(index)
        }
    }

    ColumnLayout {
        id: pageColumn
        width: Math.min(root.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        PageHeader {
            id: fullHeader
            category: root.area
            title: root.title
            crumb: !root.landing
            trail: root.trail
            description: root.description
            onCategoryClicked: id => root.categoryClicked(id)
            onLevelClicked: index => root.goToLevel(index)
        }
        ColumnLayout {
            id: column
            spacing: 4
            Layout.fillWidth: true
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
