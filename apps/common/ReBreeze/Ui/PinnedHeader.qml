/*
    A bar that stays at the top of a scrolling page once the page's own
    large title has scrolled away (like the title bars of macOS and iOS):
    it fades in with the title in a smaller size, with a hairline below.
    While the glass effect is on (Style.blur) the page scrolling under it
    is really blurred (like the bars of Windows 11 and macOS): the bar
    takes a picture of the content right below itself and blurs it;
    otherwise the bar is solid. ScrollPage shows one by itself for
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
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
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
    // the Flickable that scrolls (a ScrollView's content item, or the
    // view itself for a ListView/GridView) and the item that moves in it
    readonly property Item flickable: view.contentY !== undefined ? view : view.contentItem
    readonly property Item moving: flickable ? flickable.contentItem : null
    readonly property bool blurred: Style.blur && moving !== null

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Style.animDuration / 2; easing.type: Easing.OutCubic } }

    // the content right under the bar, as a picture (only while shown)
    ShaderEffectSource {
        id: below
        visible: false
        sourceItem: bar.blurred ? bar.moving : null
        live: bar.visible && bar.blurred
        // the moving item's position is minus the scroll offset
        sourceRect: bar.moving ? Qt.rect(-bar.moving.x, -bar.moving.y, bar.width, bar.height) : Qt.rect(0, 0, 0, 0)
        width: bar.width
        height: bar.height
    }
    MultiEffect {
        anchors.fill: parent
        visible: bar.blurred
        source: below
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 48
        saturation: 0.2
    }
    // a tint of the surface on top: readable text on any content
    Rectangle {
        anchors.fill: parent
        color: bar.blurred ? Style.alpha(Style.content, Style.dark ? 0.7 : 0.66) : Style.content
    }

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
