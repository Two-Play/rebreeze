/*
    One button of the ReBreeze taskbar.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

Item {
    id: task

    required property int index
    required property var model

    property var tasksModel
    property Item listView: null
    property bool vertical: false
    property int animDuration: 260
    property real iconScale: 0.62
    property var kde: null          // KdeBackend.qml (progress, counters, jump lists) or null
    property var media: null        // MediaBackend.qml or null
    property var jobs: null         // JobsBackend.qml or null

    signal becameActive(Item item)
    signal becameInactive(Item item)

    readonly property bool isActive: model.IsActive === true
    readonly property bool isWindow: model.IsWindow === true
    readonly property bool isStartup: model.IsStartup === true
    readonly property bool isLauncher: model.IsLauncher === true
    readonly property bool isGroup: model.IsGroupParent === true
    readonly property bool isMinimized: model.IsMinimized === true
    readonly property bool demandsAttention: model.IsDemandingAttention === true
                                             || (smart !== null && smart.urgent === true)
    readonly property bool hovered: mouseArea.containsMouse
    readonly property var modelIndex: tasksModel.makeModelIndex(index)

    // Padding at the edge for pill/background
    readonly property real pad: 3

    z: mouseArea.dragging ? 10 : 0

    // keyboard and screen reader: a button that is focusable with Tab
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: (model.display || "") + (isWindow ? (isActive ? ", " + i18n("active") : isMinimized ? ", " + i18n("minimized") : "") : isLauncher ? ", " + i18n("pinned") : "")
    Accessible.focusable: true
    Accessible.onPressAction: task.activate()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            task.activate();
            event.accepted = true;
        } else if (event.key === Qt.Key_Menu) {
            task.openContextMenu();
            event.accepted = true;
        } else if (event.key === (task.vertical ? Qt.Key_Down : Qt.Key_Right) || event.key === (task.vertical ? Qt.Key_Up : Qt.Key_Left)) {
            // arrow keys: to the neighbouring button (the bar scrolls along, see main.qml)
            const next = task.listView ? task.listView.itemAtIndex(task.index + (event.key === Qt.Key_Right || event.key === Qt.Key_Down ? 1 : -1)) : null;
            if (next) next.forceActiveFocus(Qt.TabFocusReason);
            event.accepted = true;
        }
    }

    onIsActiveChanged: isActive ? becameActive(task) : becameInactive(task)
    // Only report after ListView.onAdd, so the bar knows whether the icon is
    // still flying in (the active pill then waits for it)
    Component.onCompleted: if (isActive) Qt.callLater(() => { if (isActive) becameActive(task); })

    // true while the icon is still flying in (waiting invisibly or flying)
    property bool landing: false
    ListView.onAdd: maybeFlyIn()
    ListView.onRemove: {
        if (isStartup) rememberStartup();
        maybeFlyOut();
    }
    Component.onDestruction: becameInactive(task)

    // Identifiers of the app (lowercase): app ID, name, launcher file
    function appKeys() {
        const keys = [];
        const add = v => { if (v) keys.push(String(v).toLowerCase()); };
        add(model.AppId);
        add(model.AppName);
        const url = String(model.LauncherUrlWithoutIcon || "");
        const m = url.match(/([^/:]+?)(\.desktop)?$/);
        if (m) add(m[1]);
        return keys;
    }
    function sharesKey(a, b) {
        return a.some(k => b.indexOf(k) !== -1);
    }
    // A loading entry disappears: remember it, so the window of the same app
    // does not fly in again (it may appear much later)
    function rememberStartup() {
        if (!listView) return;
        const now = Date.now();
        const list = listView.recentStartups.filter(e => now - e.time < 20000);
        // landed: was the loading entry already visible? If not, the window should fly in
        list.push({ time: now, keys: appKeys(), pillPos: startupPillPos, landed: !landing });
        listView.recentStartups = list;
    }
    // Does this window belong to a (running or just ended) loading entry?
    // Then it takes over its loading pill and glides it to the center.
    function continuesStartup() {
        const mine = appKeys();
        const items = listView.contentItem.children;
        for (let i = 0; i < items.length; ++i) {
            const it = items[i];
            if (it !== task && it.isStartup === true && it.appKeys && sharesKey(mine, it.appKeys())) {
                if (it.landing) return false;   // loading entry not yet landed: fly in by itself
                startHandoff(it.startupPillPos);
                return true;
            }
        }
        const now = Date.now();
        const list = listView.recentStartups;
        for (let i = 0; i < list.length; ++i) {
            const e = list[i];
            // same app within 20 s, or any start in the last 2.5 s
            if ((now - e.time < 20000 && sharesKey(mine, e.keys)) || now - e.time < 2500) {
                listView.recentStartups = list.filter((x, j) => j !== i);
                // quick start (e.g. KWrite): the loading entry was not even visible yet –
                // then the window flies in normally
                if (!e.landed) return false;
                if (now - e.time < 2500) startHandoff(e.pillPos);
                return true;
            }
        }
        return false;
    }

    // --- Fly in and out of non-pinned apps ----------------------------------
    // Order: when opening, the other apps first move aside,
    // then the new one flies in; when closing, it flies out first, then the
    // others move up (ListView.delayRemove holds the space).
    // A window that replaces a startup entry of the same app does not fly in
    // again. Pinned apps get no new button.
    transform: Translate { id: flyShift }

    function maybeFlyIn() {
        // Pinned apps keep their place: on start/exit KDE only swaps the entry
        // (launcher <-> window), which must not fly
        if (!listView || !listView.ready || pinned) return;
        if (!isStartup && continuesStartup()) return;
        // immediately park invisibly at the bottom until the others have made room
        landing = true;
        opacity = 0;
        if (vertical) flyShift.x = -width; else flyShift.y = height;
        flyIn.start();
    }

    function maybeFlyOut() {
        // Startup entries disappear immediately: the window takes their place
        if (!listView || !listView.ready || isStartup || pinned) return;
        task.ListView.delayRemove = true;
        flyIn.stop();
        landing = false;
        flyOut.start();
    }

    SequentialAnimation {
        id: flyIn
        PauseAnimation { duration: task.animDuration }
        ParallelAnimation {
            NumberAnimation {
                target: flyShift; property: task.vertical ? "x" : "y"
                to: 0
                duration: task.animDuration * 1.5; easing.type: Easing.OutBack; easing.overshoot: 1.3
            }
            NumberAnimation { target: task; property: "opacity"; to: 1; duration: task.animDuration; easing.type: Easing.OutCubic }
        }
        // pill may appear as soon as the icon has almost landed
        ScriptAction { script: task.landing = false }
    }

    SequentialAnimation {
        id: flyOut
        ParallelAnimation {
            NumberAnimation {
                target: flyShift; property: task.vertical ? "x" : "y"
                to: task.vertical ? -task.width : task.height
                duration: task.animDuration; easing.type: Easing.InBack; easing.overshoot: 1.2
            }
            NumberAnimation { target: task; property: "opacity"; to: 0; duration: task.animDuration; easing.type: Easing.InCubic }
        }
        ScriptAction { script: task.ListView.delayRemove = false }
    }

    // --- Preview ------------------------------------------------------------
    // The preview is a shared popup in main.qml (spaced from the bar like the
    // volume popup). The button only reports whether the preview is currently allowed.
    readonly property bool previewAllowed: !menuOpen && !mouseArea.dragging && !mouseArea.pressed && !previewBlocked
    // After a click, no preview until the mouse has really left the button.
    // Otherwise it sometimes appeared although you were already in the window:
    // if a window opens under the pointer, the bar does not always notice that
    // the mouse is gone.
    property bool previewBlocked: false
    onHoveredChanged: if (!hovered) previewBlocked = false
    signal hideRequested()

    // --- Progress and counters (via KDE's SmartLauncher) --------------------
    property QtObject smart: null
    function updateSmart() {
        if (smart) {
            smart.destroy();
            smart = null;
        }
        if (kde && launcherUrl.toString() !== "") {
            smart = kde.smartLauncher(launcherUrl, task);
        }
    }
    onKdeChanged: updateSmart()
    onLauncherUrlChanged: updateSmart()
    // paused or failed KDE job of this app
    readonly property var job: jobs ? jobs.lookup(appKeys(), jobs.states) : null
    readonly property bool smartProgress: smart !== null && smart.progressVisible === true
    readonly property bool showProgress: smartProgress || job !== null
    readonly property real progress: {
        if (smartProgress) return Math.max(0, Math.min(100, smart.progress)) / 100;
        if (job) return job.state === "error" && job.percent <= 0 ? 1 : Math.max(0, Math.min(100, job.percent)) / 100;
        return 0;
    }
    // green running, orange paused or waiting for you, red error
    readonly property string progressState: job && job.state === "error" ? "error"
        : (job && job.state === "paused") || demandsAttention ? "paused" : "normal"
    readonly property int badgeCount: smart !== null && smart.countVisible === true ? smart.count : 0

    // --- Stack behind the background (multiple windows) -------------------
    // On the right (or bottom with a vertical bar) a narrow edge of a second
    // surface peeks out – only this edge is drawn, so the semi-transparent
    // surfaces don't overlap.
    Item {
        id: stackEdge
        readonly property real gap: 1
        readonly property real thickness: 2.5
        readonly property real inset: 4
        visible: task.isGroup
        opacity: background.opacity * 0.75
        x: task.vertical ? background.x + inset : background.x + background.width + gap
        y: task.vertical ? background.y + background.height + gap : background.y + inset
        width: task.vertical ? background.width - inset * 2 : thickness
        height: task.vertical ? thickness : background.height - inset * 2
        clip: true
        Rectangle {
            x: task.vertical ? 0 : -(width - stackEdge.thickness)
            y: task.vertical ? -(height - stackEdge.thickness) : 0
            width: task.vertical ? parent.width : 20
            height: task.vertical ? 20 : parent.height
            radius: 5
            color: background.color
        }
        Behavior on opacity { NumberAnimation { duration: task.animDuration * 0.6; easing.type: Easing.OutCubic } }
    }

    // --- Background (hover / active / attention) ----------------------------
    Rectangle {
        id: background
        anchors.fill: parent
        anchors.margins: task.pad
        radius: 6
        // with progress, a hint of the state color (green / orange / red)
        readonly property color stateColor: task.progressState === "error" ? Kirigami.Theme.negativeTextColor
            : task.progressState === "paused" ? Kirigami.Theme.neutralTextColor
            : Kirigami.Theme.positiveTextColor
        readonly property bool tinted: task.showProgress || task.demandsAttention
        color: tinted ? stateColor : Kirigami.Theme.textColor
        opacity: {
            if (tinted) {
                if (mouseArea.pressed) return 0.26;
                if (task.hovered) return 0.22;
                return task.progressState === "normal" ? 0.12 : 0.18;
            }
            if (mouseArea.pressed) return 0.14;
            if (task.hovered) return 0.10;
            if (task.isActive) return 0.07;
            return 0;
        }
        Behavior on opacity { NumberAnimation { duration: task.animDuration * 0.6; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 200 } }

        // gentle pulsing while the app demands attention
        SequentialAnimation on scale {
            running: task.demandsAttention
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { to: 0.9; duration: 600; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
        }
    }

    // --- Icon ----------------------------------------------------------------
    Kirigami.Icon {
        id: icon
        anchors.centerIn: parent
        // offset slightly upward, so there is room for the pill below
        anchors.verticalCenterOffset: task.vertical ? 0 : -1
        anchors.horizontalCenterOffset: task.vertical ? 1 : 0
        width: Math.round(Math.min(task.width, task.height) * task.iconScale)
        height: width
        source: model.decoration
        active: task.hovered
        roundToIconSize: false
        opacity: task.isStartup ? 0.6 : 1

        // Springs when pressed
        scale: mouseArea.pressed ? 0.86 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 3 } }
        Behavior on opacity { NumberAnimation { duration: task.animDuration } }
    }

    // --- Focus ring: only for the keyboard (a mouse click does not focus) -----
    Rectangle {
        anchors.fill: parent
        anchors.margins: task.pad
        radius: 6
        color: "transparent"
        border.width: 2
        border.color: Kirigami.Theme.focusColor
        visible: task.activeFocus
    }

    // --- Pill for running, non-active apps ----------------------------------
    // (the active app gets the gliding pill from main.qml)
    Rectangle {
        id: runningPill
        readonly property real length: task.isGroup ? task.width * 0.24 : task.width * 0.14
        x: task.vertical ? 2 : (task.width - length) / 2
        y: task.vertical ? (task.height - length) / 2 : task.height - height - 4
        width: task.vertical ? 3 : length
        height: task.vertical ? length : 3
        radius: 1.5
        color: Kirigami.Theme.textColor
        opacity: (task.isWindow && !task.isActive && !task.showProgress) ? (task.isMinimized ? 0.28 : 0.5) : 0
        Behavior on opacity { NumberAnimation { duration: task.animDuration * 0.6 } }
        Behavior on width { NumberAnimation { duration: task.animDuration; easing.type: Easing.OutCubic } }
    }

    // --- Progress: bar below the icon (instead of the pill) -----------------
    // Installation, download, copying … The track is subtle, the fill glides
    // softly: green running, orange paused, red failed.
    Item {
        id: progressBar
        readonly property real length: task.width * 0.56
        x: task.vertical ? 2 : (task.width - length) / 2
        y: task.vertical ? (task.height - length) / 2 : task.height - height - 4
        width: task.vertical ? 3 : length
        height: task.vertical ? length : 3
        opacity: task.showProgress ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: task.animDuration } }

        Rectangle {
            anchors.fill: parent
            radius: 1.5
            color: Kirigami.Theme.textColor
            opacity: 0.18
        }
        Rectangle {
            id: progressFill
            property real amount: task.progress
            Behavior on amount { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            x: 0
            y: task.vertical ? parent.height * (1 - amount) : 0
            width: task.vertical ? parent.width : Math.max(height, parent.width * amount)
            height: task.vertical ? Math.max(width, parent.height * amount) : parent.height
            radius: 1.5
            color: background.stateColor
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    // --- Counter (unread messages, mails …) ---------------------------------
    Rectangle {
        id: badge
        readonly property string label: task.badgeCount > 99 ? "99+" : String(task.badgeCount)
        height: Math.round(Math.max(14, task.height * 0.34))
        width: Math.max(height, badgeText.implicitWidth + height * 0.5)
        radius: height / 2
        x: Math.min(task.width - width - 1, icon.x + icon.width - width * 0.55)
        y: Math.max(1, icon.y - height * 0.3)
        color: Kirigami.Theme.focusColor
        border.width: 1.5
        border.color: Qt.rgba(0, 0, 0, 0.35)
        scale: task.badgeCount > 0 ? 1 : 0
        visible: scale > 0.01
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2 } }

        Text {
            id: badgeText
            anchors.centerIn: parent
            text: badge.label
            textFormat: Text.PlainText
            color: Kirigami.Theme.backgroundColor
            font.pixelSize: Math.round(badge.height * 0.68)
            font.weight: Font.Bold
        }

        // short bounce when the number rises
        property int lastCount: 0
        Connections {
            target: task
            function onBadgeCountChanged() {
                if (task.badgeCount > badge.lastCount && badge.lastCount > 0) bump.restart();
                badge.lastCount = task.badgeCount;
            }
        }
        SequentialAnimation {
            id: bump
            NumberAnimation { target: badge; property: "scale"; to: 1.25; duration: 110; easing.type: Easing.OutCubic }
            NumberAnimation { target: badge; property: "scale"; to: 1.0; duration: 220; easing.type: Easing.OutBack }
        }
    }

    // --- Startup animation: small pill flies back and forth -----------------
    Rectangle {
        id: startupPill
        readonly property real length: task.width * 0.18
        readonly property real travelStart: task.width * 0.22
        readonly property real travelEnd: task.width * 0.78 - length
        visible: task.isStartup

        y: task.vertical ? travelStart : task.height - height - 4
        x: task.vertical ? 2 : travelStart
        width: task.vertical ? 3 : length
        height: task.vertical ? length : 3
        radius: 1.5
        color: Kirigami.Theme.focusColor

        SequentialAnimation {
            running: task.isStartup
            loops: Animation.Infinite
            NumberAnimation {
                target: startupPill; property: task.vertical ? "y" : "x"
                from: startupPill.travelStart; to: startupPill.travelEnd
                duration: 520; easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: startupPill; property: task.vertical ? "y" : "x"
                from: startupPill.travelEnd; to: startupPill.travelStart
                duration: 520; easing.type: Easing.InOutSine
            }
        }
    }

    // --- Transition loading -> done: loading pill glides to the center ------
    // From there the active pill in main.qml keeps growing (handoffGrow = length
    // of the loading pill relative to the active pill). While the pill glides,
    // the icon counts as "landing", and the active pill waits.
    readonly property real startupPillPos: task.vertical ? startupPill.y : startupPill.x
    property real handoffGrow: 0
    onIsStartupChanged: if (!isStartup) startHandoff(startupPillPos)

    function startHandoff(fromPos) {
        handoffPill.pos = fromPos;
        handoffPill.opacity = 1;
        landing = true;
        handoff.restart();
    }

    Rectangle {
        id: handoffPill
        property real pos: 0
        readonly property real length: startupPill.length
        readonly property real center: (task.vertical ? task.height : task.width) / 2 - length / 2
        x: task.vertical ? 2 : pos
        y: task.vertical ? pos : task.height - height - 4
        width: task.vertical ? 3 : length
        height: task.vertical ? length : 3
        radius: 1.5
        color: Kirigami.Theme.focusColor
        opacity: 0
        visible: opacity > 0
    }

    SequentialAnimation {
        id: handoff
        NumberAnimation {
            target: handoffPill; property: "pos"; to: handoffPill.center
            // slow enough that the gliding is visible (the distance is only ~10 px)
            duration: 420; easing.type: Easing.InOutSine
        }
        ScriptAction {
            script: {
                // Active pill starts at this length and keeps growing
                task.handoffGrow = handoffPill.length / ((task.vertical ? task.width : task.height) * 0.34);
                handoffPill.opacity = 0;
                task.landing = false;
                handoffReset.restart();
            }
        }
    }
    // if the app did not become active, the transition lapses
    Timer { id: handoffReset; interval: 800; onTriggered: task.handoffGrow = 0 }

    // --- Mouse ---------------------------------------------------------------
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        // Reordering by dragging: from 8 px of movement it's a drag instead of a click
        property point pressPos
        property bool dragging: false

        onPressed: mouse => {
            task.previewBlocked = true;
            pressPos = Qt.point(mouse.x, mouse.y);
            dragging = false;
        }
        onPositionChanged: mouse => {
            if (!pressed || !(pressedButtons & Qt.LeftButton) || !task.listView) return;
            const dist = task.vertical ? mouse.y - pressPos.y : mouse.x - pressPos.x;
            if (!dragging && Math.abs(dist) < 8) return;
            dragging = true;
            const p = mapToItem(task.listView.contentItem, mouse.x, mouse.y);
            const along = task.vertical ? p.y : p.x;
            const target = Math.max(0, Math.min(task.listView.count - 1, Math.floor(along / task.width)));
            if (target !== task.index) {
                tasksModel.move(task.index, target);
            }
        }
        onReleased: {
            if (dragging) {
                tasksModel.syncLaunchers();   // save the new order of pinned apps
                // reset "dragging" only after the (discarded) click. Without this it
                // got stuck after a drag, and the preview never came back.
                Qt.callLater(() => mouseArea.dragging = false);
            }
        }
        onCanceled: dragging = false

        // Treat double-click like single click (the second click is discarded)
        onDoubleClicked: {}

        onClicked: mouse => {
            if (dragging) {
                dragging = false;
                return;
            }
            if (mouse.button === Qt.LeftButton) {
                task.activate();
            } else if (mouse.button === Qt.MiddleButton) {
                tasksModel.requestNewInstance(task.modelIndex);
            } else if (mouse.button === Qt.RightButton) {
                task.openContextMenu();
            }
        }

        // Mouse wheel: switch between the windows of the app (for a single window: bring it forward)
        property int wheelDelta: 0
        onWheel: wheel => {
            // while the bar scrolls, the wheel belongs to the bar (main.qml)
            if (task.listView && task.listView.overflowing) {
                wheel.accepted = false;
                return;
            }
            wheelDelta += wheel.angleDelta.y || -wheel.angleDelta.x;
            const steps = Math.trunc(wheelDelta / 120);
            if (steps === 0) return;
            wheelDelta -= steps * 120;
            if (task.isGroup) {
                task.cycleGroup(steps > 0 ? -1 : 1);
            } else if (task.isWindow && !task.isActive) {
                tasksModel.requestActivate(task.modelIndex);
            }
        }
    }

    // --- Drag a file onto the button ----------------------------------------
    // Holding it briefly over the button brings the window to the front (drop it
    // there); on a pinned, non-running app, releasing opens the file with it.
    DropArea {
        anchors.fill: parent
        onEntered: drag => {
            if (task.isWindow) dragActivate.restart();
            drag.accept(Qt.CopyAction);
        }
        onExited: dragActivate.stop()
        onDropped: drop => {
            dragActivate.stop();
            if (drop.hasUrls && task.isLauncher) {
                tasksModel.requestOpenUrls(task.modelIndex, drop.urls);
                drop.accept(Qt.CopyAction);
            }
        }
    }
    Timer {
        id: dragActivate
        interval: 500
        onTriggered: {
            if (task.isGroup) task.cycleGroup(0);
            else tasksModel.requestActivate(task.modelIndex);
        }
    }

    // Time of the last activation/start (against double-clicks)
    property double lastActivation: 0

    function activate() {
        const now = Date.now();
        // While the app is starting, do nothing (otherwise every click starts another instance)
        if (isStartup) return;
        // Shortly after activation/start, don't accept a second command: a double-click
        // should not activate and then immediately minimize again.
        if (now - lastActivation < (isLauncher ? 1500 : 450)) return;
        lastActivation = now;
        if (isGroup) {
            cycleGroup();
        } else if (isWindow && isActive) {
            tasksModel.requestToggleMinimized(modelIndex);
        } else {
            tasksModel.requestActivate(modelIndex);
        }
    }

    // Group: activate next (step 1) / previous (-1) window; if none is active –
    // or step 0 –, the most recently used one
    function cycleGroup(step) {
        if (step === undefined) step = 1;
        const count = model.ChildCount;
        let activeChild = -1;
        let recent = 0;
        let recentTime = 0;
        for (let i = 0; i < count; ++i) {
            const idx = tasksModel.makeModelIndex(index, i);
            if (tasksModel.data(idx, TaskManager.AbstractTasksModel.IsActive)) {
                activeChild = i;
            }
            const last = tasksModel.data(idx, TaskManager.AbstractTasksModel.LastActivated);
            const t = last ? new Date(last).getTime() : 0;
            if (t > recentTime) { recentTime = t; recent = i; }
        }
        const next = activeChild >= 0 && step !== 0 ? (activeChild + step + count) % count : recent;
        tasksModel.requestActivate(tasksModel.makeModelIndex(index, next));
    }

    // report position to KWin for minimize animations
    function publishGeometry() {
        if (!isWindow) return;
        const p = task.mapToGlobal(0, 0);
        tasksModel.requestPublishDelegateGeometry(modelIndex, Qt.rect(p.x, p.y, task.width, task.height), task);
    }
    onXChanged: geometryTimer.restart()
    onYChanged: geometryTimer.restart()
    onIsWindowChanged: geometryTimer.restart()
    Timer { id: geometryTimer; interval: 300; onTriggered: task.publishGeometry() }

    // --- Context menu --------------------------------------------------------
    readonly property url launcherUrl: model.LauncherUrlWithoutIcon || ""
    // (launcherList is read so that the binding follows pinning and unpinning)
    readonly property bool pinned: {
        const pinnedLaunchers = tasksModel.launcherList;
        return launcherUrl.toString() !== "" && pinnedLaunchers !== undefined && tasksModel.launcherPosition(launcherUrl) !== -1;
    }

    property bool menuOpen: false
    function openContextMenu() {
        task.hideRequested();
        const menu = contextMenuComponent.createObject(task, {
            task: task, tasksModel: tasksModel, modelIndex: modelIndex, kde: kde
        });
        menuOpen = true;
        menu.statusChanged.connect(() => {
            if (menu.status === PlasmaExtras.Menu.Closed) task.menuOpen = false;
        });
        menu.show();
    }
    Component {
        id: contextMenuComponent
        ContextMenu {}
    }
}
