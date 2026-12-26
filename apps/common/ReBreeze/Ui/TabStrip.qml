/*
    The tabs at the top of a window with several pages (files, documents,
    terminals). The active tab grows out of the page below it (one shape
    with round top corners and soft curves at its foot) in the page's
    colour, so tab and page are one surface; the others are faint chips.
    A + follows the last tab, optionally a ⌄ beside it with a menu. Tabs
    glide to their place, slide in when opened and can be dragged to
    another position (or, if allowed, out of the window). More tabs than
    fit: the row scrolls with the current tab in view, the wheel over the
    tabs goes to the neighbour. As title bar (window with its own frame) the
    free space moves the window, a double click maximizes it, and the window
    buttons sit on the right.

    TabStrip {
        model: tabModel                 // a ListModel: one entry per tab
        pages: pageRepeater             // the pages made from it (optional)
        currentIndex: win.currentIndex
        window: win; titleBar: win.ownFrame
        // what a tab shows; default: the roles title, iconName, modified, toolTip
        tabInfo: (index, model, page) => ({ title: page.title, icon: page.iconName })
        onActivated: i => win.currentIndex = i
        onCloseRequested: i => win.closeTab(i)
        onNewRequested: win.newTab()
        onMoveRequested: (from, to) => tabModel.move(from, to, 1)
    }

    Keyboard: the arrow keys go to the neighbour tab, Home and End to the
    first and last, the menu key opens the tab's menu (tabMenuRequested).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import ReBreeze.Ui.Native as Native

Item {
    id: strip

    // ---- the tabs ----
    // one entry per tab (needs count, like a ListModel)
    required property var model
    // the pages made from the model, if any: tabInfo gets the page of a tab
    property Repeater pages: null
    property int currentIndex: 0
    // what a tab shows: a function (index, model, page) returning an object
    // with title, icon (theme name or file), modified (a dot instead of the
    // close button), toolTip (else the title when it does not fit) and
    // surface (the colour of the page, for the active tab). Each one may be
    // left out. null: the model's roles title, iconName, modified, toolTip.
    property var tabInfo: null

    // ---- the window ----
    property var window: null
    // the strip is the window's title bar (own frame): moves the window,
    // double click maximizes, window buttons on the right
    property bool titleBar: false

    // ---- how it behaves ----
    property real minTabWidth: Kirigami.Units.gridUnit * 4
    property real maxTabWidth: Kirigami.Units.gridUnit * 13
    // space left of the first tab
    property real leadingSpace: Kirigami.Units.smallSpacing * 3
    // tabs have a close button (and close on middle click)
    property bool closable: true
    // closing slides the tab away before closeRequested
    property bool animateClose: false
    // a tab dragged far above or below the strip asks for a window of its own
    property bool detachable: false
    // a middle click on the free space opens a new tab
    property bool newOnMiddleClick: true
    // the active tab outlined when the window is see-through
    property bool outline: false
    // how strongly inactive tabs show their chip when not hovered (0 – 1)
    property real idleChipOpacity: 0
    // the + button and its tool tip
    property bool showNewButton: true
    property string newText: i18n("New tab")
    property string newShortcut: ""
    property string closeShortcut: ""
    // the ⌄ beside +: a function returning NativeMenu entries; null: no ⌄
    property var moreEntries: null
    property string moreText: ""

    signal activated(int index)
    signal closeRequested(int index)
    signal newRequested()
    signal moveRequested(int from, int to)
    // a tab dragged out of the strip (detachable)
    signal detachRequested(int index)
    // right click or the menu key on a tab: where to open its menu
    signal tabMenuRequested(int index, Item item, real x, real y)
    // an entry of the ⌄ menu was chosen
    signal moreTriggered(string id)

    // ---- state, for the app and its tests ----
    readonly property int count: model ? model.count : 0
    readonly property real buttonsWidth: (showNewButton ? plus.width : 0) + (more.visible ? more.width : 0)
        + Kirigami.Units.smallSpacing * 4
        + (titleBar && window ? windowButtons.width + Kirigami.Units.gridUnit * 3 : 0)
    // room for the tabs: the buttons beside them keep their place
    readonly property real tabsRoom: Math.max(0, width - leadingSpace - buttonsWidth - Kirigami.Units.smallSpacing)
    readonly property real tabWidth: count === 0 ? 0
        : Math.max(minTabWidth, Math.min(maxTabWidth, tabsRoom / count))
    // more tabs than fit at their smallest width: the row scrolls, with the
    // current tab (or the one being dragged) in view
    readonly property real tabsOverflow: Math.max(0, count * tabWidth - tabsRoom)
    readonly property real scrollX: tabsOverflow <= 0 ? 0
        : Math.max(0, Math.min(tabsOverflow, currentIndex * tabWidth - (tabsRoom - tabWidth) / 2))
    // the tab being dragged (it changes place while dragging), -1 none
    property int dragIndex: -1
    // the dragged tab is far enough out to become a window
    property bool dragOut: false
    // where the dragged tab is drawn (it follows the pointer)
    property real dragX: 0
    property real grabOffset: 0
    readonly property alias moreMenu: moreMenu
    readonly property alias windowButtons: windowButtons

    function tabAt(i) { return tabRepeater.itemAt(i); }
    // closes a tab, sliding it away first if animateClose
    function closeAnimated(i) {
        const t = tabRepeater.itemAt(i);
        if (animateClose && t && count > 1) t.closeAnimated();
        else closeRequested(i);
    }
    function openMoreMenu() {
        if (moreEntries) moreMenu.toggle(more, 0, more.height, moreEntries());
    }
    // keyboard focus to a tab (and make it the current one)
    function focusTab(i) {
        if (i < 0 || i >= count) return;
        activated(i);
        const t = tabRepeater.itemAt(i);
        if (t) t.forceActiveFocus(Qt.TabFocusReason);
    }

    function dragStart(index, scenePos) {
        const p = tabsContent.mapFromItem(null, scenePos.x, scenePos.y);
        grabOffset = p.x - index * tabWidth;
        dragX = index * tabWidth;
        dragIndex = index;
        dragOut = false;
    }
    function dragTo(scenePos) {
        if (dragIndex < 0) return;
        const p = tabsContent.mapFromItem(null, scenePos.x, scenePos.y);
        dragX = Math.max(0, Math.min((count - 1) * tabWidth, p.x - grabOffset));
        // far enough above or below the strip: it will become a window
        dragOut = detachable && count > 1
            && (p.y < -Kirigami.Units.gridUnit * 2 || p.y > tabsContent.height + Kirigami.Units.gridUnit * 2.5);
        if (dragOut) return;
        // the slot under the middle of the dragged tab
        const to = Math.max(0, Math.min(count - 1, Math.round(dragX / tabWidth)));
        if (to !== dragIndex) {
            const from = dragIndex;
            dragIndex = to;
            moveRequested(from, to);
        }
    }
    function dragEnd() {
        if (dragOut && dragIndex >= 0) detachRequested(dragIndex);
        dragIndex = -1;
        dragOut = false;
    }

    function info(index, m, page) {
        const i = tabInfo ? tabInfo(index, m, page) : null;
        if (i) return i;
        return { title: m.title, icon: m.iconName, modified: m.modified, toolTip: m.toolTip };
    }

    implicitHeight: Kirigami.Units.gridUnit * 2.5
    Accessible.role: Accessible.PageTabList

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
        enabled: strip.newOnMiddleClick
        acceptedButtons: Qt.MiddleButton
        onTapped: strip.newRequested()
    }

    WindowButtons {
        id: windowButtons
        window: strip.window
        visible: strip.titleBar && strip.window !== null
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height - Kirigami.Units.smallSpacing * 1.5
    }

    Item {
        id: row
        x: strip.leadingSpace
        anchors.bottom: parent.bottom
        height: parent.height - Kirigami.Units.smallSpacing * 1.5
        width: Math.min(strip.count * strip.tabWidth, strip.tabsRoom)
        clip: strip.tabsOverflow > 0
        // turning the wheel over the tabs goes to the neighbour
        WheelHandler {
            enabled: strip.tabsOverflow > 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: wheel => {
                const d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
                const to = strip.currentIndex + (d < 0 ? 1 : -1);
                if (d !== 0 && to >= 0 && to < strip.count) strip.activated(to);
            }
        }

        // the tabs are placed by hand (not a Row): every tab glides to its
        // place when tabs are opened, closed or moved, the dragged one
        // follows the pointer
        Item {
            id: tabsContent
            objectName: "tabsContent"
            x: -strip.scrollX
            Behavior on x {
                enabled: strip.dragIndex < 0
                NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic }
            }
            width: strip.count * strip.tabWidth
            height: parent.height

            Repeater {
                id: tabRepeater
                model: strip.model
                // one tab: icon, title, close button (or the dot of unsaved changes)
                delegate: QQC2.AbstractButton {
                    id: tab

                    required property int index
                    required property var model
                    readonly property Item page: {
                        if (!strip.pages) return null;
                        strip.pages.count;
                        return strip.pages.itemAt(index);
                    }
                    readonly property var info: strip.info(index, model, page) || {}
                    readonly property string title: info.title ?? ""
                    readonly property var iconSource: info.icon ?? ""
                    readonly property bool modified: !!info.modified
                    readonly property string toolTip: info.toolTip ?? ""
                    readonly property color surface: info.surface ?? Style.raised
                    readonly property bool current: index === strip.currentIndex
                    readonly property bool dragged: strip.dragIndex === index

                    objectName: "tab-" + index
                    width: strip.tabWidth
                    height: row.height
                    x: dragged ? strip.dragX : index * strip.tabWidth
                    z: dragged ? 2 : current ? 1 : 0
                    Behavior on x {
                        enabled: !tab.dragged
                        NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic }
                    }
                    Behavior on width {
                        enabled: !tab.closing
                        NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic }
                    }
                    hoverEnabled: true
                    Accessible.role: Accessible.PageTab
                    Accessible.name: title
                    Accessible.description: toolTip
                    Accessible.selectable: true
                    Accessible.selected: current
                    // titles come from the programs (file names, terminal
                    // titles): shown as plain text, never as rich text. With
                    // so many tabs that only the icon is left, the tip
                    // shows the title.
                    readonly property bool titleCut: label.truncated || label.width < Kirigami.Units.gridUnit
                    readonly property alias tip: tabTip
                    QQC2.ToolTip {
                        id: tabTip
                        objectName: "tabTip"
                        text: tab.toolTip !== "" ? tab.toolTip : tab.title
                        visible: tab.hovered && (tab.titleCut || tab.toolTip !== "") && !tab.dragged && text !== ""
                        delay: Kirigami.Units.toolTipDelay
                        contentItem: QQC2.Label {
                            text: tabTip.text
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                            width: Math.min(implicitWidth, Kirigami.Units.gridUnit * 30)
                            color: Kirigami.Theme.textColor
                        }
                    }

                    onClicked: strip.activated(index)
                    Keys.onLeftPressed: strip.focusTab(index - 1)
                    Keys.onRightPressed: strip.focusTab(index + 1)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Home) strip.focusTab(0);
                        else if (event.key === Qt.Key_End) strip.focusTab(strip.count - 1);
                        else if (event.key === Qt.Key_Menu) strip.tabMenuRequested(index, tab, tab.width / 2, tab.height);
                        else return;
                        event.accepted = true;
                    }

                    TapHandler {
                        enabled: strip.closable
                        acceptedButtons: Qt.MiddleButton
                        onTapped: strip.closeAnimated(tab.index)
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: eventPoint => strip.tabMenuRequested(tab.index, tab, eventPoint.position.x, eventPoint.position.y)
                    }
                    // drag along the strip to reorder (out of it for a new window)
                    DragHandler {
                        target: null
                        xAxis.enabled: true
                        yAxis.enabled: strip.detachable
                        onActiveChanged: {
                            if (active) {
                                strip.dragStart(tab.index, centroid.scenePosition);
                                strip.activated(tab.index);
                            } else {
                                strip.dragEnd();
                            }
                        }
                        onCentroidChanged: if (active) strip.dragTo(centroid.scenePosition)
                    }

                    // closing: the tab fades and shrinks a little, then it goes
                    property bool closing: false
                    function closeAnimated() {
                        if (closing) return;
                        closing = true;
                        vanish.start();
                    }
                    SequentialAnimation {
                        id: vanish
                        ParallelAnimation {
                            NumberAnimation { target: tab; property: "shown"; to: 0; duration: Style.animDuration * 0.7; easing.type: Easing.InCubic }
                            NumberAnimation { target: tab; property: "scale"; to: 0.92; duration: Style.animDuration * 0.7; easing.type: Easing.InCubic }
                        }
                        ScriptAction { script: strip.closeRequested(tab.index) }
                    }

                    // a new tab slides in
                    property real shown: 1
                    // the dragged tab shows it would leave the window
                    opacity: shown * (strip.dragOut && tab.dragged ? 0.45 : 1)
                    Component.onCompleted: if (strip.count > 1) appear.start()
                    ParallelAnimation {
                        id: appear
                        NumberAnimation { target: tab; property: "shown"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                        NumberAnimation { target: tab; property: "scale"; from: 0.9; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                        NumberAnimation { target: rise; property: "y"; from: Kirigami.Units.smallSpacing * 2; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    }
                    transform: Translate { id: rise }

                    // inactive tabs: a faint chip, stronger on hover (fading); becoming
                    // the active tab is immediate, so the tab, its feet and the page
                    // below match at once
                    property real chip: hovered ? 1 : strip.idleChipOpacity
                    Behavior on chip { NumberAnimation { duration: Style.fast } }

                    background: Item {
                        Rectangle {
                            anchors.fill: parent
                            anchors.bottomMargin: Kirigami.Units.smallSpacing
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
                            radius: Style.radius * 1.4
                            color: Style.navHover
                            opacity: tab.current ? 0 : tab.chip
                            border.width: tab.visualFocus ? 2 : 0
                            border.color: Style.accent
                        }
                        // the active tab grows out of the page below: one shape with
                        // round top corners and soft curves at its foot, filled once
                        // (separate pieces would show seams and darker overlaps when
                        // see-through), outlined along the top if asked
                        Shape {
                            id: shape
                            visible: tab.current
                            readonly property real r: Style.radius * 1.4
                            readonly property real w: tab.width
                            readonly property real h: tab.height
                            x: -r
                            width: w + 2 * r
                            height: h
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: -1
                                fillColor: tab.surface
                                startX: 0; startY: shape.h
                                PathArc { x: shape.r; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                                PathLine { x: shape.r; y: shape.r }
                                PathArc { x: 2 * shape.r; y: 0; radiusX: shape.r; radiusY: shape.r }
                                PathLine { x: shape.w; y: 0 }
                                PathArc { x: shape.w + shape.r; y: shape.r; radiusX: shape.r; radiusY: shape.r }
                                PathLine { x: shape.w + shape.r; y: shape.h - shape.r }
                                PathArc { x: shape.w + 2 * shape.r; y: shape.h; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
                                PathLine { x: 0; y: shape.h }
                            }
                            // the outline, open at the bottom where the tab meets the page
                            ShapePath {
                                readonly property bool on: strip.outline && Style.glass
                                strokeWidth: on ? 1 : 0
                                strokeColor: on ? Style.fieldBorder : "transparent"
                                fillColor: "transparent"
                                startX: 0; startY: shape.h - 0.5
                                PathArc { x: shape.r + 0.5; y: shape.h - shape.r; radiusX: shape.r - 0.5; radiusY: shape.r - 0.5; direction: PathArc.Counterclockwise }
                                PathLine { x: shape.r + 0.5; y: shape.r }
                                PathArc { x: 2 * shape.r; y: 0.5; radiusX: shape.r - 0.5; radiusY: shape.r - 0.5 }
                                PathLine { x: shape.w; y: 0.5 }
                                PathArc { x: shape.w + shape.r - 0.5; y: shape.r; radiusX: shape.r - 0.5; radiusY: shape.r - 0.5 }
                                PathLine { x: shape.w + shape.r - 0.5; y: shape.h - shape.r }
                                PathArc { x: shape.w + 2 * shape.r; y: shape.h - 0.5; radiusX: shape.r - 0.5; radiusY: shape.r - 0.5; direction: PathArc.Counterclockwise }
                            }
                            // keyboard focus on the active tab
                            Rectangle {
                                visible: tab.visualFocus
                                x: shape.r + 1
                                y: 1
                                width: shape.w - 2
                                height: shape.h - Kirigami.Units.smallSpacing - 2
                                radius: Style.radius
                                color: "transparent"
                                border.width: 2
                                border.color: Style.accent
                            }
                        }
                    }

                    contentItem: RowLayout {
                        spacing: Kirigami.Units.smallSpacing * 2
                        Kirigami.Icon {
                            source: tab.iconSource
                            visible: tab.iconSource !== ""
                            Layout.leftMargin: Kirigami.Units.largeSpacing
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            Layout.bottomMargin: tab.current ? 0 : Kirigami.Units.smallSpacing
                        }
                        QQC2.Label {
                            id: label
                            text: tab.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.italic: tab.modified
                            color: tab.current ? Style.text : Style.subText
                            Layout.fillWidth: true
                            Layout.leftMargin: tab.iconSource === "" ? Kirigami.Units.largeSpacing : 0
                            Layout.bottomMargin: tab.current ? 0 : Kirigami.Units.smallSpacing
                        }
                        Item {
                            visible: strip.closable || tab.modified
                            implicitWidth: Kirigami.Units.gridUnit * 1.4
                            implicitHeight: implicitWidth
                            Layout.rightMargin: Kirigami.Units.smallSpacing
                            Layout.bottomMargin: tab.current ? 0 : Kirigami.Units.smallSpacing

                            // unsaved changes: a dot, until the pointer comes
                            Rectangle {
                                objectName: "modifiedDot"
                                anchors.centerIn: parent
                                width: Kirigami.Units.gridUnit * 0.45
                                height: width
                                radius: width / 2
                                color: tab.current ? Style.accent : Style.subText
                                visible: tab.modified && !closeButton.hovered && !tab.hovered
                            }
                            QQC2.ToolButton {
                                id: closeButton
                                objectName: "closeTab"
                                anchors.fill: parent
                                visible: strip.closable
                                icon.name: "window-close-symbolic"
                                icon.width: Kirigami.Units.iconSizes.small
                                icon.height: Kirigami.Units.iconSizes.small
                                flat: true
                                focusPolicy: Qt.NoFocus
                                opacity: (tab.current && !tab.modified) || tab.hovered ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Style.fast } }
                                onClicked: strip.closeAnimated(tab.index)
                                Accessible.name: i18n("Close tab")
                                QQC2.ToolTip.text: strip.closeShortcut !== "" ? i18nc("tooltip: action (shortcut)", "%1 (%2)", i18n("Close tab"), strip.closeShortcut) : i18n("Close tab")
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        x: row.x + row.width + Kirigami.Units.smallSpacing * 2
        Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
        anchors.verticalCenter: row.verticalCenter
        anchors.verticalCenterOffset: -Kirigami.Units.smallSpacing / 2
        spacing: 0

        QQC2.ToolButton {
            id: plus
            objectName: "newTab"
            visible: strip.showNewButton
            icon.name: "list-add"
            icon.width: Kirigami.Units.iconSizes.small
            icon.height: Kirigami.Units.iconSizes.small
            onClicked: strip.newRequested()
            Accessible.name: strip.newText
            QQC2.ToolTip.text: strip.newShortcut !== "" ? i18nc("tooltip: action (shortcut)", "%1 (%2)", strip.newText, strip.newShortcut) : strip.newText
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        QQC2.ToolButton {
            id: more
            objectName: "moreMenu"
            visible: strip.moreEntries !== null
            implicitWidth: Kirigami.Units.gridUnit * 1.6
            contentItem: Item {
                Chevron {
                    anchors.centerIn: parent
                    color: Style.text
                    open: moreMenu.opened
                }
            }
            onClicked: strip.openMoreMenu()
            Accessible.name: strip.moreText
            QQC2.ToolTip.text: strip.moreText
            QQC2.ToolTip.visible: hovered && strip.moreText !== ""
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    Native.NativeMenu {
        id: moreMenu
        onTriggered: id => strip.moreTriggered(id)
    }
}
