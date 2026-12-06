/*
    Tabs like the Windows 11 Explorer: the active tab is part of the
    raised band below it (with soft inner corners), the others sit on the
    window colour, and a + follows the last tab. Middle click closes a tab,
    a double click on the free space opens a new one.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

Item {
    id: strip

    required property Repeater tabs
    // the tabs' model (so tabs keep who they are when moved or closed)
    required property var model
    // the window, and whether this strip is its title bar (own frame)
    property var window: null
    property bool titleBar: false
    property int currentIndex: 0
    signal activated(int index)
    signal closeRequested(int index)
    signal newRequested()
    // a tab dragged to another place, or out of the window
    signal moveRequested(int from, int to)
    signal detachRequested(int index)
    // the tab being dragged (it changes place while dragging), -1 none
    property int dragIndex: -1
    property bool dragOut: false
    // where the dragged tab is drawn (it follows the pointer)
    property real dragX: 0
    property real grabOffset: 0
    function dragStart(index, scenePos) {
        const p = row.mapFromItem(null, scenePos.x, scenePos.y);
        dragIndex = index;
        grabOffset = p.x - index * tabWidth;
        dragX = index * tabWidth;
    }
    function dragTo(scenePos) {
        const p = row.mapFromItem(null, scenePos.x, scenePos.y);
        dragX = Math.max(0, Math.min((tabs.count - 1) * tabWidth, p.x - grabOffset));
        // far enough above or below the strip: it will become a window
        dragOut = tabs.count > 1 && (p.y < -Kirigami.Units.gridUnit * 2 || p.y > row.height + Kirigami.Units.gridUnit * 2.5);
        if (dragOut) return;
        // the slot under the middle of the dragged tab
        const to = Math.max(0, Math.min(tabs.count - 1, Math.floor((dragX + tabWidth / 2) / tabWidth)));
        if (to !== dragIndex) {
            moveRequested(dragIndex, to);
            dragIndex = to;
        }
    }
    // closing slides the tab away first, the others then close the gap
    function closeAnimated(i) {
        const t = tabRepeater.itemAt(i);
        if (t && tabs.count > 1) t.closeAnimated();
        else closeRequested(i);
    }
    function dragEnd() {
        if (dragOut && dragIndex >= 0) detachRequested(dragIndex);
        dragIndex = -1;
        dragOut = false;
    }

    implicitHeight: Math.round(Kirigami.Units.gridUnit * 2.3)

    readonly property real tabWidth: Math.max(Kirigami.Units.gridUnit * 6,
        Math.min(Kirigami.Units.gridUnit * 14, (width - plus.width - Kirigami.Units.gridUnit * 2 - (titleBar ? windowButtons.width + Kirigami.Units.gridUnit * 3 : 0)) / Math.max(1, tabs.count)))

    // free space: a double click opens a new tab, or as title bar maximizes;
    // dragging it moves the window
    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: {
            if (strip.titleBar && strip.window) strip.window.toggleMaximized();
            else strip.newRequested();
        }
    }
    DragHandler {
        enabled: strip.titleBar && strip.window !== null
        target: null
        onActiveChanged: if (active) strip.window.startSystemMove()
    }
    TapHandler {
        enabled: strip.titleBar
        acceptedButtons: Qt.MiddleButton
        onTapped: strip.newRequested()
    }

    // window buttons, as in Windows 11: wide, flat, close turns red
    Row {
        id: windowButtons
        visible: strip.titleBar && strip.window !== null
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height - Kirigami.Units.smallSpacing * 1.5
        WindowButton {
            iconName: "window-minimize-symbolic"
            label: i18n("Minimize")
            onClicked: strip.window.showMinimized()
        }
        WindowButton {
            iconName: strip.window && strip.window.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
            label: strip.window && strip.window.maximized ? i18n("Restore") : i18n("Maximize")
            onClicked: strip.window.toggleMaximized()
        }
        WindowButton {
            iconName: "window-close-symbolic"
            label: i18n("Close window")
            danger: true
            onClicked: strip.window.close()
        }
    }
    component WindowButton: QQC2.AbstractButton {
        id: wb
        property string iconName
        property string label
        property bool danger: false
        width: Kirigami.Units.gridUnit * 2.6
        height: parent.height
        hoverEnabled: true
        Accessible.name: label
        QQC2.ToolTip.text: label
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        background: Rectangle {
            color: wb.danger && (wb.hovered || wb.down) ? (wb.down ? Qt.darker("#c42b1c", 1.15) : "#c42b1c")
                : wb.down ? Style.cardPressed : wb.hovered ? Style.navHover : "transparent"
            Behavior on color { ColorAnimation { duration: Style.fast } }
        }
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.small
                height: width
                source: wb.iconName
                color: wb.danger && wb.hovered ? "white" : Style.text
                isMask: true
            }
        }
    }

    // the tabs are placed by hand (not a Row): every tab glides to its
    // place when tabs are opened, closed or moved, the dragged one follows
    // the pointer
    Item {
        id: row
        x: Kirigami.Units.smallSpacing * 2
        anchors.bottom: parent.bottom
        height: parent.height - Kirigami.Units.smallSpacing * 1.5
        width: strip.tabs.count * strip.tabWidth

        Repeater {
            id: tabRepeater
            model: strip.model
            delegate: QQC2.AbstractButton {
                id: tabButton
                required property int index
                readonly property bool dragged: strip.dragIndex === index
                x: dragged ? strip.dragX : index * strip.tabWidth
                z: dragged ? 2 : current ? 1 : 0
                Behavior on x {
                    enabled: !tabButton.dragged
                    NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                Behavior on width {
                    enabled: !tabButton.closing
                    NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                property bool closing: false
                function closeAnimated() {
                    if (closing) return;
                    closing = true;
                    vanish.start();
                }
                SequentialAnimation {
                    id: vanish
                    ParallelAnimation {
                        NumberAnimation { target: tabButton; property: "shown"; to: 0; duration: Style.animDuration * 0.7; easing.type: Easing.InCubic }
                        NumberAnimation { target: tabButton; property: "scale"; to: 0.92; duration: Style.animDuration * 0.7; easing.type: Easing.InCubic }
                    }
                    ScriptAction { script: strip.closeRequested(tabButton.index) }
                }
                readonly property Item page: strip.tabs.itemAt(index)
                readonly property bool current: index === strip.currentIndex

                width: strip.tabWidth
                height: row.height
                hoverEnabled: true
                Accessible.role: Accessible.PageTab
                Accessible.name: page ? page.title : ""
                onClicked: strip.activated(index)
                QQC2.ToolTip.text: page ? page.title : ""
                QQC2.ToolTip.visible: hovered && label.truncated
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

                TapHandler {
                    acceptedButtons: Qt.MiddleButton
                    onTapped: tabButton.closeAnimated()
                }
                // drag along the strip to reorder, out of it for a new window
                DragHandler {
                    id: tabDrag
                    target: null
                    onActiveChanged: {
                        if (active) {
                            strip.dragStart(tabButton.index, centroid.scenePosition);
                            strip.activated(tabButton.index);
                        } else {
                            strip.dragEnd();
                        }
                    }
                    onCentroidChanged: if (active) strip.dragTo(centroid.scenePosition)
                }
                // the dragged tab shows it would leave the window
                opacity: shown * (strip.dragOut && strip.dragIndex === index ? 0.45 : 1)

                background: Item {
                    // inactive tabs: a faint chip, stronger on hover (fading);
                    // becoming the active tab is immediate, so the tab, its feet
                    // and the band match at once
                    Rectangle {
                        anchors.fill: parent
                        anchors.bottomMargin: Kirigami.Units.smallSpacing
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        radius: Style.radius * 1.4
                        color: Style.navHover
                        opacity: tabButton.current ? 0 : tabButton.hovered ? 1 : 0.65
                        Behavior on opacity { NumberAnimation { duration: Style.fast } }
                    }
                    // the active tab grows out of the band below: one shape with
                    // round top corners and soft curves at its foot, filled
                    // once (separate pieces would show seams and darker
                    // overlaps when see-through), outlined along the top
                    Shape {
                        id: tabShape
                        visible: tabButton.current
                        readonly property real r: Style.radius * 1.4
                        readonly property real w: tabButton.width
                        readonly property real h: tabButton.height
                        x: -r
                        width: w + 2 * r
                        height: h
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: -1
                            fillColor: Style.raised
                            startX: 0; startY: tabShape.h
                            PathArc { x: tabShape.r; y: tabShape.h - tabShape.r; radiusX: tabShape.r; radiusY: tabShape.r; direction: PathArc.Counterclockwise }
                            PathLine { x: tabShape.r; y: tabShape.r }
                            PathArc { x: 2 * tabShape.r; y: 0; radiusX: tabShape.r; radiusY: tabShape.r }
                            PathLine { x: tabShape.w; y: 0 }
                            PathArc { x: tabShape.w + tabShape.r; y: tabShape.r; radiusX: tabShape.r; radiusY: tabShape.r }
                            PathLine { x: tabShape.w + tabShape.r; y: tabShape.h - tabShape.r }
                            PathArc { x: tabShape.w + 2 * tabShape.r; y: tabShape.h; radiusX: tabShape.r; radiusY: tabShape.r; direction: PathArc.Counterclockwise }
                            PathLine { x: 0; y: tabShape.h }
                        }
                        // the outline, open at the bottom where the tab meets the band
                        ShapePath {
                            strokeWidth: Style.glass ? 1 : 0
                            strokeColor: Style.glass ? Style.fieldBorder : "transparent"
                            fillColor: "transparent"
                            startX: 0; startY: tabShape.h - 0.5
                            PathArc { x: tabShape.r + 0.5; y: tabShape.h - tabShape.r; radiusX: tabShape.r - 0.5; radiusY: tabShape.r - 0.5; direction: PathArc.Counterclockwise }
                            PathLine { x: tabShape.r + 0.5; y: tabShape.r }
                            PathArc { x: 2 * tabShape.r; y: 0.5; radiusX: tabShape.r - 0.5; radiusY: tabShape.r - 0.5 }
                            PathLine { x: tabShape.w; y: 0.5 }
                            PathArc { x: tabShape.w + tabShape.r - 0.5; y: tabShape.r; radiusX: tabShape.r - 0.5; radiusY: tabShape.r - 0.5 }
                            PathLine { x: tabShape.w + tabShape.r - 0.5; y: tabShape.h - tabShape.r }
                            PathArc { x: tabShape.w + 2 * tabShape.r; y: tabShape.h - 0.5; radiusX: tabShape.r - 0.5; radiusY: tabShape.r - 0.5; direction: PathArc.Counterclockwise }
                        }
                    }
                }

                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing * 2
                    Kirigami.Icon {
                        source: tabButton.page ? tabButton.page.iconName : ""
                        Layout.leftMargin: Kirigami.Units.largeSpacing
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        Layout.bottomMargin: tabButton.current ? 0 : Kirigami.Units.smallSpacing
                    }
                    QQC2.Label {
                        id: label
                        text: tabButton.page ? tabButton.page.title : ""
                        elide: Text.ElideRight
                        color: tabButton.current ? Style.text : Style.subText
                        Layout.fillWidth: true
                        Layout.bottomMargin: tabButton.current ? 0 : Kirigami.Units.smallSpacing
                    }
                    QQC2.ToolButton {
                        icon.name: "window-close-symbolic"
                        icon.width: Kirigami.Units.iconSizes.small
                        icon.height: Kirigami.Units.iconSizes.small
                        flat: true
                        opacity: tabButton.current || tabButton.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Style.fast } }
                        implicitWidth: Kirigami.Units.gridUnit * 1.4
                        implicitHeight: implicitWidth
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        Layout.bottomMargin: tabButton.current ? 0 : Kirigami.Units.smallSpacing
                        onClicked: tabButton.closeAnimated()
                        Accessible.name: i18n("Close tab")
                        QQC2.ToolTip.text: i18n("Close tab (Ctrl+W)")
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    }
                }

                // a new tab slides in
                scale: 1
                property real shown: 1
                Component.onCompleted: if (strip.tabs.count > 1) appear.start()
                ParallelAnimation {
                    id: appear
                    NumberAnimation { target: tabButton; property: "shown"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: tabButton; property: "scale"; from: 0.9; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: rise; property: "y"; from: Kirigami.Units.smallSpacing * 2; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                transform: Translate { id: rise }
            }
        }

        QQC2.ToolButton {
            id: plus
            icon.name: "list-add"
            icon.width: Kirigami.Units.iconSizes.small
            icon.height: Kirigami.Units.iconSizes.small
            // follows the last tab
            x: row.width + Kirigami.Units.smallSpacing
            Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Kirigami.Units.smallSpacing / 2
            onClicked: strip.newRequested()
            Accessible.name: i18n("New tab")
            QQC2.ToolTip.text: i18n("New tab (Ctrl+T)")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }
}
