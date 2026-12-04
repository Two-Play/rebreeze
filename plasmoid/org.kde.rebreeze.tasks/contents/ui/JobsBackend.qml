/*
    State of running KDE jobs (copying, downloading, installing …) per app,
    from the same source as the progress displays in notifications.
    Provides what SmartLauncher doesn't know: paused and failed.

    states: { "<key>": { state: "paused" | "error", percent: 0–100 } }
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.notificationmanager as NM

Item {
    id: jobs

    // how long a failed job marks the app red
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
        // Finished jobs disappear from the model immediately: so record an
        // error here when it is removed
        onRowsAboutToBeRemoved: (parent, first, last) => {
            for (let i = first; i <= last; ++i) {
                const idx = model.index(i, 0);
                const error = model.data(idx, NM.Notifications.JobErrorRole) || 0;
                if (error !== 0) jobs.failed.push({ time: Date.now(), keys: jobs.keysOf(idx) });
            }
        }
    }
    // recently failed jobs: { time, keys }
    property var failed: []

    function keysOf(idx) {
        return [model.data(idx, NM.Notifications.DesktopEntryRole),
                model.data(idx, NM.Notifications.ApplicationNameRole)]
            .filter(k => !!k).map(k => String(k).toLowerCase());
    }

    Timer { id: rebuild; interval: 150; onTriggered: jobs.update() }
    // only runs while an error is shown, so it disappears again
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
                // count from the first time the error is seen (timestamps are often missing for jobs)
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

    // keys: identifiers of the app (lowercase, see Task.appKeys())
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
