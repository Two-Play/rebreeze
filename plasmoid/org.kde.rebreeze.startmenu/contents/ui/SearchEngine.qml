/*
    The search of the start menu: asks the sources (SearchSource.qml: KRunner
    plugins by kind; PagesSource.qml: the pages of the ReBreeze settings),
    ranks what they answer and keeps the list that is shown.

    Order. Every result gets a score from how its title fits the text
    (equal, its first word, starts with it, a word starts with it, contains
    it), from its
    kind and from the order its source gave it; ReBreeze's own apps and
    settings pages get a little more. The highest is the "best match"; the
    others follow in groups: apps, settings, documents, calculator, web,
    system (power, session, windows) and, always last, the command line: it
    offers to run any word that is a program.

    Calm. The plugins answer one after another, some after a second. The
    list is built once, a moment after typing stops (or as soon as every
    source has answered). What comes later for the same text is added at
    the end of its group: the best match stays, the results keep their order,
    and only what is below a new row moves down.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.plasma.plasmoid

Item {
    id: engine

    visible: false

    // ── in ────────────────────────────────────────────────────────────────
    property string query
    // "all", "apps", "documents" or "settings"
    property string filter: "all"
    // the ReBreeze settings app is installed: its pages replace KDE's modules
    property bool ownSettings: false
    // starts a command line (main.qml)
    property var run: null

    // ── out ───────────────────────────────────────────────────────────────
    // rows {key, section}; the rest of a result: entry(key)
    readonly property alias shown: shownModel
    // a source is still searching
    readonly property bool querying: sources.some(s => s.active && s.querying)
    // the list belongs to the text that is typed (false right after typing)
    property bool settled: true
    // results of every kind, whatever the filter
    property int total: 0
    // counts up when a result that is shown may have changed
    property int dataRevision: 0
    signal committed()
    // counts up with every other text or filter: the next list is a new one
    property int generation: 0

    readonly property var kinds: ["apps", "settings", "documents", "calc", "web", "other", "command"]
    readonly property var filters: [
        { id: "all", text: i18n("All") },
        { id: "apps", text: i18n("Apps") },
        { id: "documents", text: i18n("Documents") },
        { id: "settings", text: i18n("Settings") }
    ]
    function sectionName(section) {
        switch (section) {
        case "best": return i18n("Best match");
        case "apps": return i18n("Apps");
        case "settings": return i18n("Settings");
        case "documents": return i18n("Documents");
        case "calc": return i18n("Calculator");
        case "web": return i18n("Web");
        case "command": return i18n("Command line");
        default: return i18n("System");
        }
    }
    // rows of a group while every kind is shown, and with a filter
    readonly property var caps: ({ apps: 6, settings: 4, documents: 6, calc: 2, web: 3, other: 3, command: 1 })
    readonly property int filteredCap: 30

    // ── sources ───────────────────────────────────────────────────────────
    SearchSource {
        id: appsSource
        kind: "apps"
        runners: ["krunner_services"]
        active: Plasmoid.configuration.searchApps
    }
    PagesSource {
        id: pagesSource
        active: Plasmoid.configuration.searchSettings && engine.ownSettings
        run: engine.run
    }
    SearchSource {
        id: kcmSource
        kind: "settings"
        runners: ["krunner_systemsettings"]
        active: Plasmoid.configuration.searchSettings && !engine.ownSettings
    }
    SearchSource {
        id: filesSource
        kind: "documents"
        runners: ["baloosearch", "krunner_recentdocuments", "krunner_placesrunner", "locations"]
        active: Plasmoid.configuration.searchFiles
    }
    SearchSource {
        id: calcSource
        kind: "calc"
        runners: ["calculator", "unitconverter"]
        active: Plasmoid.configuration.searchCalculator
    }
    SearchSource {
        id: webSource
        kind: "web"
        // the web shortcuts answer only if they are switched on in KRunner
        // (and only to their keywords, "gg: …")
        runners: ["krunner_webshortcuts", "krunner_bookmarksrunner"]
        active: Plasmoid.configuration.searchWeb
    }
    SearchSource {
        id: otherSource
        kind: "other"
        runners: ["krunner_sessions", "krunner_powerdevil", "krunner_kwin"]
        active: Plasmoid.configuration.searchCommands
    }
    SearchSource {
        id: commandSource
        kind: "command"
        runners: ["krunner_shell"]
        active: Plasmoid.configuration.searchCommands
    }
    property var sources: [appsSource, pagesSource, kcmSource, filesSource, calcSource, webSource, otherSource, commandSource]

    readonly property int revision: sources.reduce((sum, s) => sum + s.revision, 0)

    // ── ranking ───────────────────────────────────────────────────────────
    function score(e, text, row) {
        // "Run <text>" fits every word that is a program: never before a real result
        if (e.kind === "command")
            return 1;
        const title = e.title.toLowerCase();
        let s;
        if (title === text)
            s = 100;
        else if (title.startsWith(text))
            s = /^[\s\-_.,:/()]/.test(title.substring(text.length)) ? 90 : 80;   // its first word, or the start of it
        else if (title.split(/[\s\-_.,:/()]+/).some(w => w.startsWith(text)))
            s = 65;
        else if (title.indexOf(text) >= 0)
            s = 45;
        else if (text.split(/\s+/).every(w => title.indexOf(w) >= 0))
            s = 40;
        else
            s = 25;     // found by a keyword, a description or the content
        // a calculation is what was asked for
        s += ({ calc: 40, apps: 10, settings: 6, web: 2, documents: 0, other: 0 })[e.kind] || 0;
        if (e.own || String(e.favoriteId || "").indexOf("org.kde.rebreeze.") >= 0)
            s += 8;
        return s - Math.min(row, 20) * 0.5;
    }
    // every result of every source, the best first
    function collect() {
        const text = query.trim().toLowerCase();
        const out = [], seen = {};
        if (text === "")
            return out;
        sources.forEach(s => {
            if (!s.active)
                return;
            s.rows().forEach((e, row) => {
                if (seen[e.key])
                    return;
                seen[e.key] = true;
                e.score = score(e, text, row);
                out.push(e);
            });
        });
        // Array.sort is stable: equal scores keep the order of the sources
        out.sort((a, b) => b.score - a.score);
        return out;
    }

    // ── the list that is shown ────────────────────────────────────────────
    ListModel {
        id: shownModel
    }
    // key → result
    property var entries: ({})
    // [{key, section}] as shown
    property var layout: []
    function entry(key) {
        void dataRevision;
        return entries[key] || null;
    }
    function cap(section) {
        return filter === "all" ? caps[section] : filteredCap;
    }

    // a list from scratch: the best match, then the groups
    function build(all) {
        const out = [], count = {};
        if (all.length > 0)
            out.push({ key: all[0].key, section: "best" });
        kinds.forEach(kind => {
            all.slice(1).forEach(e => {
                if (e.kind !== kind || (count[kind] || 0) >= cap(kind))
                    return;
                count[kind] = (count[kind] || 0) + 1;
                out.push({ key: e.key, section: kind });
            });
        });
        return out;
    }
    // more results for the same text: what is shown stays where it is
    function merge(all) {
        const have = {};
        all.forEach(e => have[e.key] = true);
        const out = layout.filter(l => have[l.key]);
        const shownKeys = {};
        out.forEach(l => shownKeys[l.key] = true);
        if (out.length > 0 && out[0].section !== "best")
            out[0] = { key: out[0].key, section: "best" };     // the best match is gone
        all.forEach(e => {
            if (shownKeys[e.key])
                return;
            if (out.length === 0) {
                out.push({ key: e.key, section: "best" });
                return;
            }
            if (out.filter(l => l.section === e.kind).length >= cap(e.kind))
                return;
            // after the last row of its group, or where the group belongs
            let at = -1;
            for (let i = 0; i < out.length; ++i) {
                if (out[i].section === "best" || kinds.indexOf(out[i].section) <= kinds.indexOf(e.kind))
                    at = i;
            }
            out.splice(at + 1, 0, { key: e.key, section: e.kind });
        });
        return out;
    }
    // bring the model to the layout with as few changes as possible
    function show(next) {
        const wanted = {};
        next.forEach(l => wanted[l.key] = true);
        for (let i = shown.count - 1; i >= 0; --i) {
            if (!wanted[shown.get(i).key])
                shown.remove(i);
        }
        // what is left must be in the new order, else start again
        let at = 0;
        for (let i = 0; i < shown.count; ++i) {
            const key = shown.get(i).key;
            while (at < next.length && next[at].key !== key)
                ++at;
            if (at === next.length) {
                shown.clear();
                break;
            }
        }
        next.forEach((l, i) => {
            if (i < shown.count && shown.get(i).key === l.key) {
                if (shown.get(i).section !== l.section)
                    shown.setProperty(i, "section", l.section);
            } else {
                shown.insert(i, { key: l.key, section: l.section });
            }
        });
        layout = next;
    }

    function commit(fresh) {
        const all = collect();
        total = all.length;
        const mine = all.filter(e => filter === "all" || e.kind === filter);
        const map = {};
        mine.forEach(e => map[e.key] = e);
        // first the results, then the rows that look them up
        const next = fresh || layout.length === 0 ? build(mine) : merge(mine);
        const keep = {};
        next.forEach(l => keep[l.key] = map[l.key]);
        // rows that go away now still find their result until they are gone
        layout.forEach(l => { if (!keep[l.key] && entries[l.key]) keep[l.key] = entries[l.key]; });
        entries = keep;
        show(next);
        const left = {};
        next.forEach(l => left[l.key] = map[l.key]);
        entries = left;
        dataRevision++;
        settled = true;
        committed();
    }

    // ── when ──────────────────────────────────────────────────────────────
    onQueryChanged: {
        generation++;
        sources.forEach(s => s.query = query.trim());
        later.stop();
        if (query.trim() === "") {
            hold.stop();
            deadline.stop();
            filter = "all";
            commit(true);
            return;
        }
        settled = false;
        hold.restart();
        deadline.restart();
    }
    onFilterChanged: {
        generation++;
        if (query.trim() !== "" && settled)
            commit(true);
    }
    onSourcesChanged: sources.forEach(s => s.query = query.trim())
    onRevisionChanged: check()
    onQueryingChanged: check()
    function check() {
        if (query.trim() === "")
            return;
        if (!settled) {
            // the first list: when every source has answered, but not while
            // the text is still being typed
            if (!querying && !hold.running) {
                deadline.stop();
                commit(true);
            }
        } else if (!querying) {
            later.stop();
            commit(false);
        } else if (!later.running) {
            later.start();
        }
    }
    // typing on must not flicker: nothing is shown before this
    Timer {
        id: hold
        interval: 120
        onTriggered: engine.check()
    }
    // slow sources are not waited for longer than this
    Timer {
        id: deadline
        interval: 350
        onTriggered: if (!engine.settled) engine.commit(true)
    }
    // what comes after the first list is added in steps, not row by row
    Timer {
        id: later
        interval: 250
        onTriggered: engine.commit(false)
    }
}
