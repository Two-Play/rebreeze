/*
    What rings, and how. Lives in the main window's process, also while
    the window is closed (the background part).

    - An alarm: a notification with Snooze and Dismiss (critical, so it
      shows during do not disturb), the ring window over everything, and
      its sound in a loop until it is answered or falls silent after the
      ring length of the settings (then "Missed alarm").
    - A timer: a notification with Restart and Stop, and the default
      sound, for at most the ring length. During do not disturb only the
      notification, which the server keeps quiet: alarms always ring,
      timers do not.
    - The end of a focus phase: a short notification and a chime (not
      during do not disturb).
    - Mini windows of timers, always on top.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Clock

Item {
    id: ringer

    property var mainWindow: null
    // notification ids: "alarm:<id>" / "timer:<id>" → id
    property var notes: ({})
    // what was sent (tests): [{kind, key, summary, body, urgency, actions}]
    property var sent: []
    // timer ids shown in a mini window
    property var minis: []
    readonly property alias ringWindow: ringWindow
    readonly property alias miniWindows: miniWindows

    // ---- sound ------------------------------------------------------------------------
    // timers fall silent after the ring length, even if nobody stops them
    property bool timersQuiet: false
    Timer {
        id: timerRingLength
        interval: Config.ringMinutes * 60000
        running: Timers.ringingCount > 0 && !ringer.timersQuiet
        onTriggered: ringer.timersQuiet = true
    }
    readonly property var firstAlarm: Alarms.ringing.length > 0 ? Alarms.ringing[0] : null
    readonly property string sound: firstAlarm ? System.resolveSound(firstAlarm.sound)
        : Timers.ringingCount > 0 && !timersQuiet && !System.doNotDisturb ? System.resolveSound("") : ""
    onSoundChanged: {
        System.playing = sound;
        if (player.item && sound !== "") player.item.source = System.soundUrl(sound);
    }
    Component.onCompleted: System.playing = sound

    Loader {
        id: player
        // QtMultimedia only at run time, and never in the tests
        active: !System.muted && ringer.sound !== ""
        source: "SoundPlayer.qml"
        onLoaded: {
            item.loop = true;
            item.source = System.soundUrl(ringer.sound);
            // a file that cannot be decoded: the default sound, not silence
            item.failed.connect(() => {
                const standard = System.soundUrl(System.resolveSound(""));
                if (item.source.toString() !== standard.toString()) item.source = standard;
            });
        }
    }

    // a short sound once (focus)
    property string chime: ""
    Loader {
        id: chimePlayer
        active: !System.muted && ringer.chime !== ""
        source: "SoundPlayer.qml"
        onLoaded: {
            item.loop = false;
            item.source = "file://" + ringer.chime;
        }
    }
    Timer {
        id: chimeEnd
        interval: 6000
        onTriggered: ringer.chime = ""
    }
    function playChime(name) {
        if (System.doNotDisturb) return;
        chime = "";
        chime = System.themeSound(name);
        chimeEnd.restart();
    }

    // ---- notifications ------------------------------------------------------------------
    function send(kind, key, summary, body, icon, actions, urgency, resident) {
        const id = System.notify(summary, body, icon, actions, urgency, resident, 0);
        if (key !== "") {
            const n = Object.assign({}, notes);
            n[key] = id;
            notes = n;
        }
        sent = sent.concat([{ kind: kind, key: key, summary: summary, body: body, urgency: urgency, actions: actions, id: id }]);
        return id;
    }
    function closeNote(key) {
        if (notes[key] === undefined) return;
        System.closeNotification(notes[key]);
        const n = Object.assign({}, notes);
        delete n[key];
        notes = n;
    }
    function keyOf(notificationId) {
        for (const k in notes)
            if (notes[k] === notificationId) return k;
        return "";
    }

    Connections {
        target: Alarms
        function onStartedRinging(id) {
            const r = Alarms.ringing.find(x => x.alarmId === id);
            if (!r) return;
            const title = r.name !== "" ? r.name : i18n("Alarm");
            const body = r.late ? i18n("%1, late: the computer was asleep", r.timeText) : r.timeText;
            const actions = r.snooze > 0 ? ["snooze", i18np("Snooze 1 min", "Snooze %1 min", r.snooze), "dismiss", i18n("Dismiss")]
                                         : ["dismiss", i18n("Dismiss")];
            ringer.closeNote("alarm:" + id);
            ringer.send("alarm", "alarm:" + id, title, body, "alarm-symbolic", actions, 2, true);
            ringer.showRingWindow();
        }
        function onStoppedRinging(id, silenced) {
            ringer.closeNote("alarm:" + id);
            if (silenced) {
                const a = Alarms.get(id);
                ringer.send("missed", "", i18n("Missed alarm"),
                            i18n("%1 at %2: nobody answered", a.name ? a.name : i18n("Alarm"), Config.timeOfDay(a.hour, a.minute)),
                            "alarm-symbolic", [], 1, false);
            }
            if (Alarms.ringing.length === 0) ringWindow.hide();
        }
        function onMissed(id, name, due) {
            ringer.send("missed", "", i18n("Missed alarm"),
                        i18n("%1 at %2, while the computer was off or asleep", name !== "" ? name : i18n("Alarm"), Config.timeText(due)),
                        "alarm-symbolic", [], 1, false);
        }
    }
    Connections {
        target: Timers
        function onFinished(id, name) {
            ringer.timersQuiet = false;
            timerRingLength.restart();
            ringer.closeNote("timer:" + id);
            ringer.send("timer", "timer:" + id, i18n("Time is up"), name, "player-time",
                        ["restart", i18n("Restart"), "stop", i18n("Stop")], 1, true);
        }
        function onSilenced(id) {
            ringer.closeNote("timer:" + id);
        }
    }
    Connections {
        target: Focus
        function onPhaseEnded(ended, next) {
            const title = ended === "work" ? i18n("Time for a break") : i18n("Back to focus");
            const body = next === "longBreak" ? i18np("A long break of 1 minute", "A long break of %1 minutes", Config.focusLongBreak)
                       : next === "break" ? i18np("A break of 1 minute", "A break of %1 minutes", Config.focusBreak)
                       : i18np("Focus for 1 minute", "Focus for %1 minutes", Config.focusWork);
            ringer.send("focus", "", title, body, "view-time-schedule", [], 1, false);
            ringer.playChime("complete");
        }
    }
    Connections {
        target: System
        function onNotificationAction(notificationId, action) {
            const key = ringer.keyOf(notificationId);
            if (key === "") return;
            const id = key.substring(key.indexOf(":") + 1);
            if (key.startsWith("alarm:")) {
                if (action === "snooze") Alarms.snooze(id);
                else if (action === "dismiss") Alarms.dismiss(id);
                else ringer.showRingWindow();
            } else if (key.startsWith("timer:")) {
                if (action === "restart") Timers.start(id);
                else if (action === "stop") Timers.reset(id);
                else if (ringer.mainWindow) ringer.mainWindow.bringUp("timer");
            }
        }
        function onNotificationClosed(notificationId) {
            const key = ringer.keyOf(notificationId);
            if (key === "") return;
            const n = Object.assign({}, ringer.notes);
            delete n[key];
            ringer.notes = n;
        }
    }

    // ---- the ring window ----------------------------------------------------------------
    function showRingWindow() {
        if (Alarms.ringing.length === 0) return;
        if (!ringWindow.visible) ringWindow.showMaximized();
        System.keepAbove(ringWindow, true);
        System.activate(ringWindow);
    }
    RingWindow {
        id: ringWindow
    }

    // ---- mini timers ------------------------------------------------------------------
    function showMini(id) {
        if (minis.indexOf(id) < 0) minis = minis.concat([id]);
    }
    function hideMini(id) {
        minis = minis.filter(m => m !== id);
    }
    Connections {
        target: Timers
        function onCountChanged() {
            ringer.minis = ringer.minis.filter(m => Timers.indexOf(m) >= 0);
        }
    }
    Instantiator {
        id: miniWindows
        model: ringer.minis
        delegate: MiniTimer {
            required property var modelData
            timerId: modelData
            onCloseRequested: ringer.hideMini(modelData)
        }
    }
}
