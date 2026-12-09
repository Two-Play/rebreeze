/*
    A bar that stays at the top of a scrolling page once the page's own
    large title has scrolled away (like the title bars of macOS and iOS):
    it fades in with the title in a smaller size, with a hairline below.
    While the glass effect is on (Style.blur) and the window is active,
    the page scrolling under it is really blurred (like the bars of Windows 11 and macOS): the bar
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
    Component.onCompleted: {
        if (parent !== view) parent = view;
        Qt.callLater(findCorner);
    }
    z: 10
    // in the rounded corner of the content surface: rounded the same way.
    // Flush with the top: any gap shows the page scrolling by
    property real corner: 0
    function findCorner() {
        let s = view;
        while (s && s.isContentSurface !== true) s = s.parent;
        const p = s ? view.mapToItem(s, 0, 0) : null;
        corner = p && Math.abs(p.x) < 1 && Math.abs(p.y) < 1 ? s.radius : 0;
    }
    onShownChanged: findCorner()
    Connections {
        target: bar.view
        function onWidthChanged() { bar.findCorner(); }
    }
    x: 0
    y: 0
    // over the whole width; the vertical scroll bar begins below it
    width: view.width
    readonly property Item scrollBar: view.QQC2.ScrollBar.vertical
    Binding {
        target: bar.scrollBar
        property: "topPadding"
        value: bar.height
        when: bar.shown && bar.scrollBar !== null
    }
    height: row.implicitHeight + Kirigami.Units.gridUnit * 1.3
    // the Flickable that scrolls (a ScrollView's content item, or the
    // view itself for a ListView/GridView) and the item that moves in it
    readonly property Item flickable: view.contentY !== undefined ? view : view.contentItem
    readonly property Item moving: flickable ? flickable.contentItem : null
    readonly property bool blurred: Style.blur && moving !== null && Window.active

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
        // a small picture: the blur reaches much further on it
        readonly property real shrink: 1 + 3 * Style.blurStrength
        textureSize: Qt.size(Math.ceil(bar.width / shrink), Math.ceil(bar.height / shrink))
        smooth: true
        width: bar.width
        height: bar.height
    }
    // covers the page itself: else it shows through the blurred picture
    // (which is see-through wherever the page is) still sharp
    Rectangle {
        anchors.fill: parent
        visible: bar.blurred
        topLeftRadius: bar.corner
        color: Style.content
    }
    MultiEffect {
        anchors.fill: parent
        visible: bar.blurred
        source: below
        autoPaddingEnabled: false
        blurEnabled: true
        blur: Math.min(1, Style.blurStrength * 1.5)
        blurMax: 64
        blurMultiplier: 1
        saturation: 0.2
        maskEnabled: bar.corner > 0
        maskSource: cornerMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }
    Item {
        id: cornerMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            topLeftRadius: bar.corner
        }
    }
    // a tint of the surface on top: readable text on any content
    Rectangle {
        anchors.fill: parent
        topLeftRadius: bar.corner
        color: bar.blurred ? Style.alpha(Style.content, Style.dark ? 0.55 : 0.5) : Style.content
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
