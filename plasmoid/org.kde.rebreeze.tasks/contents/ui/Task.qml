/*
    Eine Schaltfläche der ReBreeze-Taskleiste.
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
    property var kde: null          // KdeBackend.qml (Fortschritt, Zähler, Sprunglisten) oder null
    property var media: null        // MediaBackend.qml oder null
    property var jobs: null         // JobsBackend.qml oder null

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

    // --- Vorschau ------------------------------------------------------------
    // Die Vorschau ist ein gemeinsames Popup in main.qml (mit Abstand zur
    // Leiste wie die Lautstärke). Die Schaltfläche meldet nur, ob die Vorschau
    // gerade erlaubt ist.
    readonly property bool previewAllowed: !menuOpen && !mouseArea.dragging && !mouseArea.pressed && !previewBlocked
    // Nach einem Klick keine Vorschau mehr, bis die Maus die Schaltfläche
    // wirklich verlassen hat. Sonst tauchte sie manchmal auf, obwohl man schon
    // im Fenster war: Öffnet sich ein Fenster unter dem Zeiger, erfährt die
    // Leiste nicht immer, dass die Maus weg ist.
    property bool previewBlocked: false
    onHoveredChanged: if (!hovered) previewBlocked = false
    signal hideRequested()

    // --- Fortschritt und Zähler (über KDEs SmartLauncher) -------------------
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
    // angehaltener oder fehlgeschlagener KDE-Job dieser App
    readonly property var job: jobs ? jobs.lookup(appKeys(), jobs.states) : null
    readonly property bool smartProgress: smart !== null && smart.progressVisible === true
    readonly property bool showProgress: smartProgress || job !== null
    readonly property real progress: {
        if (smartProgress) return Math.max(0, Math.min(100, smart.progress)) / 100;
        if (job) return job.state === "error" && job.percent <= 0 ? 1 : Math.max(0, Math.min(100, job.percent)) / 100;
        return 0;
    }
    // wie bei Windows: grün läuft, orange angehalten oder wartet auf dich, rot Fehler
    readonly property string progressState: job && job.state === "error" ? "error"
        : (job && job.state === "paused") || demandsAttention ? "paused" : "normal"
    readonly property int badgeCount: smart !== null && smart.countVisible === true ? smart.count : 0

    // --- Stapel hinter dem Hintergrund (mehrere Fenster, wie bei Windows 11) --
    // Rechts (bzw. unten bei senkrechter Leiste) schaut ein schmaler Rand einer
    // zweiten Fläche hervor – nur dieser Rand wird gezeichnet, damit sich die
    // halbdurchsichtigen Flächen nicht überlagern.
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
        opacity: (task.isWindow && !task.isActive && !task.showProgress) ? (task.isMinimized ? 0.28 : 0.5) : 0
        Behavior on opacity { NumberAnimation { duration: task.animDuration * 0.6 } }
        Behavior on width { NumberAnimation { duration: task.animDuration; easing.type: Easing.OutCubic } }
    }

    // --- Fortschritt: Leiste unter dem Symbol (statt der Pille) --------------
    // Installation, Download, Kopieren … Die Spur ist dezent, die Füllung
    // gleitet weich nach: grün läuft, orange angehalten, rot fehlgeschlagen.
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
            color: task.progressState === "error" ? Kirigami.Theme.negativeTextColor
                 : task.progressState === "paused" ? Kirigami.Theme.neutralTextColor
                 : Kirigami.Theme.positiveTextColor
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    // --- Zähler (ungelesene Nachrichten, Mails …) -----------------------------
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
            color: Kirigami.Theme.backgroundColor
            font.pixelSize: Math.round(badge.height * 0.68)
            font.weight: Font.Bold
        }

        // kurzes Aufhüpfen, wenn die Zahl steigt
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
                tasksModel.syncLaunchers();   // neue Reihenfolge der angehefteten Apps speichern
                // „dragging“ erst nach dem (verworfenen) Klick zurücksetzen. Ohne das
                // blieb es nach einem Ziehen hängen, und die Vorschau kam nie wieder.
                Qt.callLater(() => mouseArea.dragging = false);
            }
        }
        onCanceled: dragging = false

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
                task.openContextMenu();
            }
        }

        // Mausrad: zwischen den Fenstern der App wechseln (bei einem Fenster: holen)
        property int wheelDelta: 0
        onWheel: wheel => {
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

    // --- Datei auf die Schaltfläche ziehen ----------------------------------
    // Kurz darüber halten holt das Fenster nach vorn (dort ablegen);
    // auf einer angehefteten, nicht laufenden App öffnet Loslassen die Datei damit.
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

    // Gruppe: nächstes (step 1) / voriges (-1) Fenster aktivieren; ist keins
    // aktiv – oder step 0 –, das zuletzt benutzte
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
