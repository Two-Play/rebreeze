/*
    Eine Schaltfläche der Anthrazit-Taskleiste.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmaCore.ToolTipArea {
    id: task

    required property int index
    required property var model

    property var tasksModel
    property Item listView: null
    property bool vertical: false
    property int animDuration: 260
    property real iconScale: 0.62

    signal becameActive(Item item)
    signal becameInactive(Item item)

    readonly property bool isActive: model.IsActive === true
    readonly property bool isWindow: model.IsWindow === true
    readonly property bool isStartup: model.IsStartup === true
    readonly property bool isLauncher: model.IsLauncher === true
    readonly property bool isGroup: model.IsGroupParent === true
    readonly property bool isMinimized: model.IsMinimized === true
    readonly property bool demandsAttention: model.IsDemandingAttention === true
    readonly property bool hovered: mouseArea.containsMouse
    readonly property var modelIndex: tasksModel.makeModelIndex(index)

    // Platz am Rand für Pille/Hintergrund
    readonly property real pad: 3

    z: mouseArea.dragging ? 10 : 0

    onIsActiveChanged: isActive ? becameActive(task) : becameInactive(task)
    // Erst nach ListView.onAdd melden, damit die Leiste weiß, ob das Icon
    // noch einfliegt (die Aktiv-Pille wartet dann darauf)
    Component.onCompleted: if (isActive) Qt.callLater(() => { if (isActive) becameActive(task); })

    // true, solange das Icon noch einfliegt (unsichtbar wartet oder fliegt)
    property bool landing: false
    ListView.onAdd: maybeFlyIn()
    ListView.onRemove: {
        if (isStartup) rememberStartup();
        maybeFlyOut();
    }
    Component.onDestruction: becameInactive(task)

    // Kennungen der App (klein geschrieben): App-ID, Name, Starter-Datei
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
    // Ein Lade-Eintrag verschwindet: merken, damit das Fenster derselben App
    // nicht noch einmal einfliegt (es kann deutlich später erscheinen)
    function rememberStartup() {
        if (!listView) return;
        const now = Date.now();
        const list = listView.recentStartups.filter(e => now - e.time < 20000);
        // landed: war der Lade-Eintrag schon zu sehen? Sonst soll das Fenster einfliegen
        list.push({ time: now, keys: appKeys(), pillPos: startupPillPos, landed: !landing });
        listView.recentStartups = list;
    }
    // Gehört dieses Fenster zu einem (laufenden oder gerade beendeten) Lade-Eintrag?
    // Dann übernimmt es dessen Lade-Pille und lässt sie zur Mitte gleiten.
    function continuesStartup() {
        const mine = appKeys();
        const items = listView.contentItem.children;
        for (let i = 0; i < items.length; ++i) {
            const it = items[i];
            if (it !== task && it.isStartup === true && it.appKeys && sharesKey(mine, it.appKeys())) {
                if (it.landing) return false;   // Lade-Eintrag noch nicht gelandet: selbst einfliegen
                startHandoff(it.startupPillPos);
                return true;
            }
        }
        const now = Date.now();
        const list = listView.recentStartups;
        for (let i = 0; i < list.length; ++i) {
            const e = list[i];
            // gleiche App innerhalb von 20 s, oder irgendein Start in den letzten 2,5 s
            if ((now - e.time < 20000 && sharesKey(mine, e.keys)) || now - e.time < 2500) {
                listView.recentStartups = list.filter((x, j) => j !== i);
                // schneller Start (z. B. KWrite): der Lade-Eintrag war noch gar
                // nicht zu sehen – dann fliegt das Fenster ganz normal ein
                if (!e.landed) return false;
                if (now - e.time < 2500) startHandoff(e.pillPos);
                return true;
            }
        }
        return false;
    }

    // --- Ein- und Ausflug nicht angehefteter Apps ---------------------------
    // Reihenfolge wie bei Windows 11: beim Öffnen rücken erst die anderen Apps
    // zur Seite, dann fliegt die neue ein; beim Schließen fliegt sie erst aus,
    // dann rücken die anderen nach (ListView.delayRemove hält den Platz).
    // Ein Fenster, das einen Start-Eintrag derselben App ersetzt, fliegt nicht
    // noch einmal ein. Angeheftete Apps bekommen keine neue Schaltfläche.
    transform: Translate { id: flyShift }

    function maybeFlyIn() {
        // Angeheftete Apps behalten ihren Platz: beim Start/Beenden tauscht
        // KDE nur den Eintrag (Starter <-> Fenster), das soll nicht fliegen
        if (!listView || !listView.ready || pinned) return;
        if (!isStartup && continuesStartup()) return;
        // sofort unsichtbar unten parken, bis die anderen Platz gemacht haben
        landing = true;
        opacity = 0;
        if (vertical) flyShift.x = -width; else flyShift.y = height;
        flyIn.start();
    }

    function maybeFlyOut() {
        // Start-Einträge verschwinden sofort: an ihre Stelle tritt das Fenster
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
        // Pille darf erscheinen, sobald das Icon fast gelandet ist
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

    // --- Tooltip -----------------------------------------------------------
    mainText: model.AppName || model.display || ""
    subText: {
        if (isGroup) return i18np("%1 Fenster", "%1 Fenster", model.ChildCount);
        if (isWindow && model.display !== model.AppName) return model.display;
        if (isStartup) return i18n("Wird gestartet …");
        return "";
    }
    location: Plasmoid.location
    active: !contextMenu.opened

    // --- Hintergrund (Hover / aktiv / Aufmerksamkeit) ---------------------
    Rectangle {
        id: background
        anchors.fill: parent
        anchors.margins: task.pad
        radius: 6
        color: task.demandsAttention ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
        opacity: {
            if (task.demandsAttention) return 0.18;
            if (mouseArea.pressed) return 0.14;
            if (task.hovered) return 0.10;
            if (task.isActive) return 0.07;
            return 0;
        }
        Behavior on opacity { NumberAnimation { duration: task.animDuration * 0.6; easing.type: Easing.OutCubic } }

        // sanftes Pulsieren, solange die App Aufmerksamkeit verlangt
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
        // etwas nach oben versetzt, damit unten Platz für die Pille bleibt
        anchors.verticalCenterOffset: task.vertical ? 0 : -1
        anchors.horizontalCenterOffset: task.vertical ? 1 : 0
        width: Math.round(Math.min(task.width, task.height) * task.iconScale)
        height: width
        source: model.decoration
        active: task.hovered
        roundToIconSize: false
        opacity: task.isStartup ? 0.6 : 1

        // Federn beim Drücken
        scale: mouseArea.pressed ? 0.86 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 3 } }
        Behavior on opacity { NumberAnimation { duration: task.animDuration } }
    }

    // --- Pille für laufende, nicht aktive Apps -----------------------------
    // (die aktive App bekommt die gleitende Pille aus main.qml)
    Rectangle {
        id: runningPill
        readonly property real length: task.isGroup ? task.width * 0.24 : task.width * 0.14
        x: task.vertical ? 2 : (task.width - length) / 2
        y: task.vertical ? (task.height - length) / 2 : task.height - height - 4
        width: task.vertical ? 3 : length
        height: task.vertical ? length : 3
        radius: 1.5
        color: Kirigami.Theme.textColor
        opacity: (task.isWindow && !task.isActive) ? (task.isMinimized ? 0.28 : 0.5) : 0
        Behavior on opacity { NumberAnimation { duration: task.animDuration * 0.6 } }
        Behavior on width { NumberAnimation { duration: task.animDuration; easing.type: Easing.OutCubic } }
    }

    // --- Startanimation: kleine Pille fliegt hin und her -------------------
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

    // --- Übergang Laden -> fertig: Lade-Pille gleitet zur Mitte ---------------
    // Von dort wächst die Aktiv-Pille aus main.qml weiter (handoffGrow = Länge
    // der Lade-Pille im Verhältnis zur Aktiv-Pille). Solange die Pille gleitet,
    // gilt das Icon als „landing“, die Aktiv-Pille wartet.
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
            // langsam genug, dass man das Gleiten sieht (der Weg ist nur ~10 px)
            duration: 420; easing.type: Easing.InOutSine
        }
        ScriptAction {
            script: {
                // Aktiv-Pille startet in dieser Länge und wächst weiter
                task.handoffGrow = handoffPill.length / ((task.vertical ? task.width : task.height) * 0.34);
                handoffPill.opacity = 0;
                task.landing = false;
                handoffReset.restart();
            }
        }
    }
    // wurde die App nicht aktiv, verfällt der Übergang
    Timer { id: handoffReset; interval: 800; onTriggered: task.handoffGrow = 0 }

    // --- Maus ------------------------------------------------------------------
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        // Umsortieren per Ziehen: ab 8 px Bewegung wird gezogen statt geklickt
        property point pressPos
        property bool dragging: false

        onPressed: mouse => {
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
                tasksModel.syncLaunchers();   // neue Reihenfolge der angehefteten Apps speichern
            }
        }

        // Doppelklick wie Einzelklick behandeln (der zweite Klick wird verworfen)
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
                contextMenu.openRelative();
            }
        }
    }

    // Zeitpunkt der letzten Aktivierung/des letzten Starts (gegen Doppelklicks)
    property double lastActivation: 0

    function activate() {
        const now = Date.now();
        // Während die App startet, nichts tun (sonst startet jeder Klick eine weitere Instanz)
        if (isStartup) return;
        // Kurz nach Aktivierung/Start keinen zweiten Befehl annehmen: ein Doppelklick
        // soll nicht erst aktivieren und dann sofort wieder minimieren.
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

    // Gruppe: nächstes Fenster aktivieren; ist keins aktiv, das zuletzt benutzte
    function cycleGroup() {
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
        const next = activeChild >= 0 ? (activeChild + 1) % count : recent;
        tasksModel.requestActivate(tasksModel.makeModelIndex(index, next));
    }

    // Position für Minimier-Animationen an KWin melden
    function publishGeometry() {
        if (!isWindow) return;
        const p = task.mapToGlobal(0, 0);
        tasksModel.requestPublishDelegateGeometry(modelIndex, Qt.rect(p.x, p.y, task.width, task.height), task);
    }
    onXChanged: geometryTimer.restart()
    onYChanged: geometryTimer.restart()
    onIsWindowChanged: geometryTimer.restart()
    Timer { id: geometryTimer; interval: 300; onTriggered: task.publishGeometry() }

    // --- Kontextmenü -----------------------------------------------------------
    readonly property url launcherUrl: model.LauncherUrlWithoutIcon || ""
    readonly property bool pinned: launcherUrl.toString() !== "" && tasksModel.launcherPosition(launcherUrl) !== -1

    PlasmaExtras.Menu {
        id: contextMenu
        readonly property bool opened: status === PlasmaExtras.Menu.Open
        visualParent: task
        placement: {
            switch (Plasmoid.location) {
            case PlasmaCore.Types.TopEdge: return PlasmaExtras.Menu.BottomPosedLeftAlignedPopup;
            case PlasmaCore.Types.LeftEdge: return PlasmaExtras.Menu.RightPosedTopAlignedPopup;
            case PlasmaCore.Types.RightEdge: return PlasmaExtras.Menu.LeftPosedTopAlignedPopup;
            default: return PlasmaExtras.Menu.TopPosedLeftAlignedPopup;
            }
        }

        PlasmaExtras.MenuItem {
            text: i18n("Neues Fenster")
            icon: "window-new"
            visible: model.CanLaunchNewInstance === true && !task.isLauncher
            onClicked: tasksModel.requestNewInstance(task.modelIndex)
        }
        PlasmaExtras.MenuItem {
            text: task.pinned ? i18n("Von der Taskleiste lösen") : i18n("An die Taskleiste anheften")
            icon: task.pinned ? "window-unpin" : "window-pin"
            visible: task.launcherUrl.toString() !== ""
            onClicked: task.pinned ? tasksModel.requestRemoveLauncher(task.launcherUrl)
                                   : tasksModel.requestAddLauncher(task.launcherUrl)
        }
        PlasmaExtras.MenuItem {
            separator: true
            visible: task.isWindow
        }
        PlasmaExtras.MenuItem {
            text: task.isMinimized ? i18n("Wiederherstellen") : i18n("Minimieren")
            icon: task.isMinimized ? "window-restore" : "window-minimize"
            visible: task.isWindow && !task.isGroup && model.IsMinimizable === true
            onClicked: tasksModel.requestToggleMinimized(task.modelIndex)
        }
        PlasmaExtras.MenuItem {
            text: model.IsMaximized ? i18n("Maximierung aufheben") : i18n("Maximieren")
            icon: model.IsMaximized ? "window-restore" : "window-maximize"
            visible: task.isWindow && !task.isGroup && model.IsMaximizable === true
            onClicked: tasksModel.requestToggleMaximized(task.modelIndex)
        }
        PlasmaExtras.MenuItem {
            text: task.isGroup ? i18n("Alle schließen") : i18n("Schließen")
            icon: "window-close"
            visible: task.isWindow
            onClicked: tasksModel.requestClose(task.modelIndex)
        }
    }
}
