/*
    ReBreeze Taskbar

    Own taskbar based on KDE's task model (org.kde.taskmanager).
    All indicators are drawn and animated in QML:
      - a single active pill slides to the new app when the window changes,
        the leading edge faster than the trailing one (it stretches)
      - while an app is starting, a small pill flies back and forth beneath it
      - new/closed apps fade in/out softly, the others move up
      - progress (installation, download …) as a bar, counters as a badge
      - tooltip with live preview of the windows and media controls
      - right-click: jump list, places, recently used, window commands

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    // Edge length of a button = panel thickness
    readonly property real cellSize: vertical ? width : height
    readonly property int animDuration: Plasmoid.configuration.animationDuration

    preferredRepresentation: fullRepresentation
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    // KDE's taskbar library: load it first (LoadKdeTasks), then SmartLauncher and
    // jump lists are usable (KdeBackend). If any of this is missing, the loaders
    // stay empty and the taskbar runs without these extras.
    Loader { id: kdeTasksLoader; source: "LoadKdeTasks.qml"; visible: false }
    Loader {
        id: kdeBackendLoader
        active: false
        visible: false
        source: "KdeBackend.qml"
        Component.onCompleted: Qt.callLater(() => active = true)
    }
    readonly property var kde: kdeBackendLoader.status === Loader.Ready ? kdeBackendLoader.item : null
    Loader { id: mediaLoader; source: "MediaBackend.qml"; visible: false }
    readonly property var media: mediaLoader.status === Loader.Ready ? mediaLoader.item : null
    // KDE jobs: paused and failed operations (orange / red)
    Loader { id: jobsLoader; source: "JobsBackend.qml"; visible: false }
    readonly property var jobs: jobsLoader.status === Loader.Ready ? jobsLoader.item : null
    // Start menu button gets the same hover area as the app icons
    LauncherHover { from: root; animDuration: root.animDuration }

    TaskManager.VirtualDesktopInfo { id: virtualDesktopInfo }
    TaskManager.ActivityInfo { id: activityInfo }

    TaskManager.TasksModel {
        id: tasksModelObject

        virtualDesktop: virtualDesktopInfo.currentDesktop
        activity: activityInfo.currentActivity
        screenGeometry: Plasmoid.containment.screenGeometry

        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: Plasmoid.configuration.filterByScreen
        // not true: minimized windows count as "hidden" and would disappear along with their icon
        filterHidden: false

        groupMode: TaskManager.TasksModel.GroupApplications
        groupInline: false
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        hideActivatedLaunchers: true
        taskReorderingEnabled: true

        launcherList: Plasmoid.configuration.launchers
        onLauncherListChanged: {
            if (Plasmoid.configuration.launchers.join() !== launcherList.join()) {
                Plasmoid.configuration.launchers = launcherList;
            }
        }
    }

    fullRepresentation: Item {
        id: content

        Layout.fillWidth: root.vertical
        Layout.fillHeight: !root.vertical
        // Number of slots, softly adjusted. When opening, the bar grows immediately
        // (the other apps move aside); when closing, only after the button has flown out.
        property real slots: 0
        property bool growing: true
        Behavior on slots {
            SequentialAnimation {
                PauseAnimation { duration: content.growing ? 0 : root.animDuration }
                NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic }
            }
        }
        Connections {
            target: taskList
            function onCountChanged() {
                content.growing = taskList.count >= content.slots;
                content.slots = taskList.count;
                Qt.callLater(content.resyncActive);
            }
        }
        Component.onCompleted: slots = taskList.count

        // Safety net: if a switch delivered no signal (e.g. when a splash window is
        // replaced by the main window), look up the active button directly.
        function resyncActive() {
            if (activeItem && activeItem.isActive && activeItem.index >= 0) return;
            const items = taskList.contentItem.children;
            for (let i = 0; i < items.length; ++i) {
                const it = items[i];
                if (it.isActive === true && it.index >= 0) {
                    activeItem = it;
                    return;
                }
            }
        }
        Connections {
            target: tasksModelObject
            function onDataChanged() { Qt.callLater(content.resyncActive); }
            function onRowsInserted() { Qt.callLater(content.resyncActive); }
            function onRowsRemoved() { Qt.callLater(content.resyncActive); }
        }

        // The bar wants room for all cells (preferred), but may get less: the cells
        // keep their size then and the bar scrolls (see taskList). Only one cell
        // is the minimum; a minimum of all cells would make the panel cut them off.
        readonly property real fullLength: slots * root.cellSize
        Layout.minimumWidth: root.vertical ? 0 : Math.min(fullLength, root.cellSize)
        Layout.preferredWidth: root.vertical ? 0 : fullLength
        Layout.maximumWidth: root.vertical ? Infinity : fullLength
        Layout.minimumHeight: root.vertical ? Math.min(fullLength, root.cellSize) : 0
        Layout.preferredHeight: root.vertical ? fullLength : 0
        Layout.maximumHeight: root.vertical ? fullLength : Infinity

        // ---- Overflow: scrolling instead of shrinking ------------------------
        // Length of the visible part and of all cells along the bar
        readonly property real viewLength: root.vertical ? taskList.height : taskList.width
        readonly property real totalLength: taskList.count * root.cellSize
        readonly property real maxScroll: Math.max(0, totalLength - viewLength)
        readonly property bool overflowing: maxScroll > 1
        readonly property real scrollPos: root.vertical ? taskList.contentY : taskList.contentX
        readonly property bool moreBefore: scrollPos > 1
        readonly property bool moreAfter: scrollPos < maxScroll - 1
        onMaxScrollChanged: if (scrollPos > maxScroll) scrollTo(maxScroll)

        function clampScroll(pos) { return Math.max(0, Math.min(maxScroll, pos)); }
        function scrollTo(pos) {
            const to = clampScroll(pos);
            scrollAnim.stop();
            scrollAnim.property = root.vertical ? "contentY" : "contentX";
            scrollAnim.to = to;
            scrollAnim.start();
        }
        // One step further from where the scrolling ends (also while it still runs)
        function scrollBy(delta) {
            scrollTo((scrollAnim.running ? scrollAnim.to : scrollPos) + delta);
        }
        // Bring a button fully into view (the active one, or the one with focus)
        function reveal(item) {
            if (!item || !overflowing || item.index < 0) return;
            const start = item.index * root.cellSize;
            const end = start + root.cellSize;
            const from = scrollAnim.running ? scrollAnim.to : scrollPos;
            if (start < from) scrollTo(start);
            else if (end > from + viewLength) scrollTo(end - viewLength);
        }
        NumberAnimation {
            id: scrollAnim
            target: taskList
            duration: 160
            easing.type: Easing.OutCubic
        }
        onOverflowingChanged: if (overflowing) Qt.callLater(() => reveal(activeItem))

        // The button of the active app (or null)
        property Item activeItem: null
        onActiveItemChanged: reveal(activeItem)

        ListView {
            id: taskList
            anchors.fill: parent
            orientation: root.vertical ? ListView.Vertical : ListView.Horizontal
            interactive: false
            // only while scrolled: otherwise things that reach beyond a cell stay as before
            clip: content.overflowing
            // keep every button alive, also those out of sight: the active one must be
            // found (and scrolled to) wherever it is
            cacheBuffer: Math.max(0, content.totalLength)
            readonly property bool overflowing: content.overflowing

            // Mouse wheel scrolls the bar by a cell per notch (only while cells don't fit;
            // otherwise the wheel on a button switches windows, see Task.qml)
            WheelHandler {
                enabled: content.overflowing
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                    // wheel down / right: further along the bar
                    content.scrollBy(-d / 120 * root.cellSize);
                }
            }

            // Only let them fly in after the build-up at Plasma start
            property bool ready: false
            // Recently vanished startup entries {time, keys} (see Task.qml)
            property var recentStartups: []
            Timer { interval: 1500; running: true; onTriggered: taskList.ready = true }
            spacing: 0
            model: tasksModelObject

            delegate: Task {
                id: delegateTask
                width: root.cellSize
                height: root.cellSize
                tasksModel: tasksModelObject
                listView: taskList
                vertical: root.vertical
                animDuration: root.animDuration
                iconScale: Plasmoid.configuration.iconScale
                kde: root.kde
                media: root.media
                jobs: root.jobs
                onHoveredChanged: preview.taskHover(delegateTask)
                // after a click/menu/drag, only again on the next hover
                onPreviewAllowedChanged: if (!previewAllowed) preview.hideFor(delegateTask)
                onHideRequested: preview.hideFor(delegateTask)
                onActiveFocusChanged: if (activeFocus) content.reveal(delegateTask)
                onBecameActive: item => content.activeItem = item
                onBecameInactive: item => {
                    if (content.activeItem === item) content.activeItem = null;
                }
            }

            // Entry and exit are controlled by Task.qml (flyIn/flyOut).
            // The other apps move softly aside or up.
            displaced: Transition {
                NumberAnimation { properties: "x,y"; duration: root.animDuration; easing.type: Easing.OutCubic }
            }
        }

        // ---- Preview popup --------------------------------------------------
        // One shared popup for all buttons, spaced from the bar like the volume
        // popup. Appears after a short hover; if it is already open, it switches
        // immediately to the next app on hover. Stays open as long as the mouse
        // is on the button or in the popup.
        PlasmaCore.Dialog {
            id: preview
            type: PlasmaCore.Dialog.Tooltip
            location: Plasmoid.location
            flags: Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
            hideOnWindowDeactivate: false
            floating: 1
            visible: false

            property Item task: null
            property Item pending: null
            // The reference point is not the button itself, but an invisible point
            // somewhat outside the bar: so the popup floats further away. It glides
            // over when switching to the next app, and the popup follows it.
            visualParent: previewAnchor
            onTaskChanged: if (!task && visible) hide()

            mainItem: ToolTipContent {
                id: previewContent
                task: preview.task
                tasksModel: tasksModelObject
                media: root.media
                // softly adjust the size (other app, other window count)
                width: implicitWidth
                height: implicitHeight
                Behavior on width { enabled: preview.visible; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: preview.visible; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                onHoveredChanged: if (!hovered) previewHide.restart()
                onDone: preview.hide()
            }

            function taskHover(t) {
                if (t.hovered && t.previewAllowed) {
                    previewHide.stop();
                    if (visible) {
                        showFor(t);
                    } else {
                        pending = t;
                        previewShow.restart();
                    }
                } else if (!t.hovered) {
                    if (pending === t) previewShow.stop();
                    if (visible) previewHide.restart();
                }
            }
            function showFor(t) {
                if (task === t && visible) return;
                const switching = visible;
                task = t;
                previewContent.open = true;
                previewContent.refresh();
                if (switching) {
                    // briefly fade out the content while the popup glides over
                    switchFade.restart();
                } else {
                    previewAnchor.jump();
                    visible = true;
                }
            }
            function hide() {
                previewHide.stop();
                previewAnchor.glide = false;
                visible = false;
                previewContent.open = false;
            }
            function hideFor(t) {
                if (pending === t) previewShow.stop();
                if (task === t) hide();
            }
        }
        // invisible reference point for the popup (see above)
        Item {
            id: previewAnchor
            readonly property real gap: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            readonly property Item t: preview.task
            readonly property real along: t ? (root.vertical ? t.y - taskList.contentY : t.x - taskList.contentX) : 0
            property bool glide: false
            width: root.vertical ? 1 : root.cellSize
            height: root.vertical ? root.cellSize : 1
            x: root.vertical ? (Plasmoid.location === PlasmaCore.Types.RightEdge ? -gap : content.width + gap) : along
            y: root.vertical ? along : (Plasmoid.location === PlasmaCore.Types.TopEdge ? content.height + gap : -gap)
            Behavior on x { enabled: previewAnchor.glide && !root.vertical; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: previewAnchor.glide && root.vertical; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            // on first opening, jump to the position without gliding
            function jump() {
                glide = false;
                Qt.callLater(() => previewAnchor.glide = true);
            }
        }
        SequentialAnimation {
            id: switchFade
            NumberAnimation { target: previewContent; property: "opacity"; to: 0.35; duration: 70 }
            NumberAnimation { target: previewContent; property: "opacity"; to: 1; duration: 180; easing.type: Easing.OutCubic }
        }
        Timer {
            id: previewShow
            interval: 550
            onTriggered: {
                const t = preview.pending;
                if (t && t.hovered && t.previewAllowed) preview.showFor(t);
            }
        }
        Timer {
            id: previewHide
            interval: 280
            onTriggered: {
                // don't close while the mouse is on the button, in the popup
                // or already on the next button
                if (!preview.visible || previewContent.hovered) return;
                if (preview.task && preview.task.hovered) return;
                if (preview.pending && preview.pending.hovered && preview.pending !== preview.task) return;
                preview.hide();
            }
        }

        // ---- Overflow hints -----------------------------------------------------
        // A soft fade with a small arrow at the side that has more buttons.
        // Clicking it scrolls on by a cell.
        Repeater {
            model: [true, false]   // before (start), after (end)
            delegate: Item {
                id: hint
                required property bool modelData
                readonly property bool atStart: modelData
                readonly property bool shown: content.overflowing && (atStart ? content.moreBefore : content.moreAfter)
                readonly property real size: Math.round(root.cellSize * 0.34)
                objectName: atStart ? "hintBefore" : "hintAfter"
                visible: opacity > 0
                opacity: shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                width: root.vertical ? content.width : size
                height: root.vertical ? size : content.height
                x: root.vertical ? 0 : (atStart ? 0 : content.width - width)
                y: root.vertical ? (atStart ? 0 : content.height - height) : 0
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.alpha(Kirigami.Theme.textColor, hint.atStart ? 0.22 : 0) }
                        GradientStop { position: 1; color: Qt.alpha(Kirigami.Theme.textColor, hint.atStart ? 0 : 0.22) }
                    }
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Math.min(hint.size, Kirigami.Units.iconSizes.small)
                    height: width
                    isMask: true
                    color: Kirigami.Theme.textColor
                    source: root.vertical ? (hint.atStart ? "go-up-symbolic" : "go-down-symbolic")
                                          : (hint.atStart ? "go-previous-symbolic" : "go-next-symbolic")
                }
                TapHandler {
                    enabled: hint.shown
                    onTapped: content.scrollBy((hint.atStart ? -1 : 1) * root.cellSize * 2)
                }
            }
        }

        // ---- Active pill ----------------------------------------------------
        // Switch to the directly adjacent app: the pill glides over, the edge in
        // the direction of movement runs faster, the trailing one follows.
        // A more distant app: shrink to the center at the old position, grow out
        // of the center to full width at the new one.
        Rectangle {
            id: activePill

            property Item target: null
            property bool slideEnabled: false
            property bool movingForward: true

            readonly property real pillLength: root.cellSize * 0.34
            // 0 = shrunk to a point, 1 = full length
            property real grow: 0
            readonly property real thickness: 3
            // If the target app is closed, target is immediately null: then stay at
            // the last position and shrink there instead of jumping to the edge.
            property real lastCenter: 0
            readonly property real targetCenter: target
                ? (root.vertical ? target.y + target.height / 2 - taskList.contentY
                                 : target.x + target.width / 2 - taskList.contentX)
                : lastCenter
            onTargetCenterChanged: if (target) lastCenter = targetCenter

            property real startEdge: targetCenter - pillLength * grow / 2
            property real endEdge: targetCenter + pillLength * grow / 2

            Behavior on startEdge {
                enabled: activePill.slideEnabled
                NumberAnimation {
                    duration: activePill.movingForward ? root.animDuration * 1.35 : root.animDuration * 0.75
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on endEdge {
                enabled: activePill.slideEnabled
                NumberAnimation {
                    duration: activePill.movingForward ? root.animDuration * 0.75 : root.animDuration * 1.35
                    easing.type: Easing.OutCubic
                }
            }

            x: root.vertical ? 2 : startEdge
            y: root.vertical ? startEdge : content.height - thickness - 4
            width: root.vertical ? thickness : endEdge - startEdge
            height: root.vertical ? endEdge - startEdge : thickness
            radius: thickness / 2
            color: Kirigami.Theme.focusColor
            // not while its button is scrolled out of sight
            visible: grow > 0.01 && targetCenter >= 0 && targetCenter <= content.viewLength
            opacity: target && target.showProgress ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: root.animDuration } }

            // Target whose icon is still flying in: show the pill only after landing
            property Item waitFor: null
            Connections {
                target: activePill.waitFor
                function onLandingChanged() {
                    const it = activePill.waitFor;
                    if (it && !it.landing) {
                        activePill.waitFor = null;
                        if (content.activeItem === it) activePill.retarget(it);
                    }
                }
            }

            function retarget(item) {
                hideTimer.stop();
                waitFor = null;
                if (item && item.landing) {
                    // shrink the old pill first, then wait for the landing
                    waitFor = item;
                    swap.stop(); expand.stop();
                    if (grow > 0) shrink.restart();
                    return;
                }
                if (item === target && grow > 0 && !shrink.running) return;
                const visibleNow = target !== null && grow > 0.5 && !swap.running;
                const adjacent = visibleNow && item && Math.abs(item.index - target.index) === 1;
                if (adjacent) {
                    movingForward = item.index > target.index;
                    slideEnabled = true;
                    target = item;
                    slideEndTimer.restart();
                } else if (visibleNow) {
                    swap.nextTarget = item;
                    swap.restart();
                } else {
                    swap.stop();
                    shrink.stop();
                    slideEnabled = false;
                    if (target !== item) {
                        // after a loading process: keep growing where the loading pill ended
                        grow = item.handoffGrow || 0;
                        item.handoffGrow = 0;
                    }
                    target = item;
                    expand.restart();
                }
            }

            // On a switch, the old app becomes inactive shortly before the new one.
            // Only fade out if afterwards really no app becomes active.
            Connections {
                target: content
                function onActiveItemChanged() {
                    if (content.activeItem) {
                        activePill.retarget(content.activeItem);
                    } else {
                        hideTimer.restart();
                    }
                }
            }
            Timer {
                id: hideTimer
                interval: 120
                onTriggered: {
                    content.resyncActive();
                    if (content.activeItem) return;
                    swap.stop(); expand.stop(); shrink.restart();
                }
            }
            Timer {
                id: slideEndTimer
                interval: root.animDuration * 1.4
                onTriggered: activePill.slideEnabled = false
            }

            NumberAnimation { id: expand; target: activePill; property: "grow"; to: 1; duration: root.animDuration * 0.8; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            NumberAnimation { id: shrink; target: activePill; property: "grow"; to: 0; duration: root.animDuration * 0.5; easing.type: Easing.InCubic }
            SequentialAnimation {
                id: swap
                property Item nextTarget: null
                NumberAnimation { target: activePill; property: "grow"; to: 0; duration: root.animDuration * 0.4; easing.type: Easing.InCubic }
                ScriptAction { script: { activePill.slideEnabled = false; activePill.target = swap.nextTarget; } }
                NumberAnimation { target: activePill; property: "grow"; to: 1; duration: root.animDuration * 0.8; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
        }
    }
}
