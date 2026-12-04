/*
    Zustand laufender KDE-Jobs (Kopieren, Herunterladen, Installieren …) je App,
    aus derselben Quelle wie die Fortschrittsanzeigen in den Benachrichtigungen.
    Liefert, was SmartLauncher nicht kennt: angehalten und fehlgeschlagen.

    states: { "<schlüssel>": { state: "paused" | "error", percent: 0–100 } }
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.notificationmanager as NM

Item {
    id: jobs

    // wie lange ein fehlgeschlagener Job die App rot markiert
    readonly property int errorHoldMs: 30000
    property var states: ({})
    property var errorSeen: ({})

    NM.Notifications {
        id: model
        showNotifications: false
        showJobs: true
        showExpired: true
        showDismissed: true
        groupMode: NM.Notifications.GroupDisabled
        onRowsInserted: rebuild.restart()
        onRowsRemoved: rebuild.restart()
        onDataChanged: rebuild.restart()
        onModelReset: rebuild.restart()
        // Beendete Jobs verschwinden sofort aus dem Modell: einen Fehler
        // deshalb beim Entfernen festhalten
        onRowsAboutToBeRemoved: (parent, first, last) => {
            for (let i = first; i <= last; ++i) {
                const idx = model.index(i, 0);
                const error = model.data(idx, NM.Notifications.JobErrorRole) || 0;
                if (error !== 0) jobs.failed.push({ time: Date.now(), keys: jobs.keysOf(idx) });
            }
        }
    }
    // zuletzt fehlgeschlagene Jobs: { time, keys }
    property var failed: []

    function keysOf(idx) {
        return [model.data(idx, NM.Notifications.DesktopEntryRole),
                model.data(idx, NM.Notifications.ApplicationNameRole)]
            .filter(k => !!k).map(k => String(k).toLowerCase());
    }

    Timer { id: rebuild; interval: 150; onTriggered: jobs.update() }
    // läuft nur, solange ein Fehler angezeigt wird, damit er wieder verschwindet
    Timer { id: expire; interval: 5000; repeat: true; onTriggered: jobs.update() }

    function update() {
        const now = Date.now();
        const next = {};
        let anyError = false;
        const rank = { paused: 1, error: 2 };
        for (let i = 0; i < model.rowCount(); ++i) {
            const idx = model.index(i, 0);
            const jobState = model.data(idx, NM.Notifications.JobStateRole);
            const error = model.data(idx, NM.Notifications.JobErrorRole) || 0;
            let state = "";
            if (jobState === NM.Notifications.JobStateSuspended) {
                state = "paused";
            } else if (jobState === NM.Notifications.JobStateStopped && error !== 0) {
                // ab dem ersten Sehen des Fehlers zählen (Zeitstempel fehlen bei Jobs oft)
                const id = String(model.data(idx, NM.Notifications.IdRole));
                if (errorSeen[id] === undefined) errorSeen[id] = now;
                if (now - errorSeen[id] < errorHoldMs) { state = "error"; anyError = true; }
            }
            if (state === "") continue;
            const entry = { state: state, percent: model.data(idx, NM.Notifications.PercentageRole) || 0 };
            keysOf(idx).forEach(k => {
                if (!next[k] || rank[entry.state] > rank[next[k].state]) next[k] = entry;
            });
        }
        failed = failed.filter(f => now - f.time < errorHoldMs);
        failed.forEach(f => f.keys.forEach(k => { next[k] = { state: "error", percent: 100 }; anyError = true; }));
        expire.running = anyError;
        states = next;
    }

    // keys: Kennungen der App (klein geschrieben, siehe Task.appKeys())
    function lookup(keys, all) {
        if (!keys) return null;
        for (const k of keys) {
            for (const j in all) {
                if (j === k || k.endsWith("." + j) || j.endsWith("." + k)) return all[j];
            }
        }
        return null;
    }

    Component.onCompleted: update()
}
