/*
    A bar that stays at the top of a scrolling page once the page's own
    large title has scrolled away (like the title bars of macOS and iOS):
    it fades in with the title in a smaller size, on a nearly opaque
    background with a hairline below. ScrollPage shows one by itself for
    its PageTitle; other pages put it into their ScrollView:

    QQC2.ScrollView {
        id: view
        PinnedHeader { view: view; shown: view.contentItem.contentY > titleBottom; Label { … } }
    }

    The content is laid out in a row; leftMargin and contentWidth line it
    up with the page's column.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: bar

    // the ScrollView it belongs to (the bar sits on it, not in its content)
    required property Item view
    property bool shown: false
    property real leftMargin: Kirigami.Units.gridUnit * 1.5
    property real contentWidth: width - leftMargin * 2
    default property alias content: row.data

    // on the view itself, above its content (also when declared inside
    // a ScrollPage, whose children go into its column)
    parent: view
    Component.onCompleted: if (parent !== view) parent = view
    z: 10
    x: 0
    y: 0
    // the vertical scroll bar stays usable beside it
    width: view.width - (view.QQC2.ScrollBar.vertical && view.QQC2.ScrollBar.vertical.visible ? view.QQC2.ScrollBar.vertical.width : 0)
    height: row.implicitHeight + Kirigami.Units.gridUnit * 1.3
    // like the surface below, a little more opaque so the page under it
    // only shimmers through
    color: Style.glass ? Style.alpha(Style.content, 0.88) : Style.alpha(Style.content, 0.94)
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2; easing.type: Easing.OutCubic } }

    // clicks on the bar do not reach the page below
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = false }

    RowLayout {
        id: row
        x: bar.leftMargin
        width: bar.contentWidth
        anchors.verticalCenter: parent.verticalCenter
        spacing: Kirigami.Units.smallSpacing * 2
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Style.separator
    }
}
