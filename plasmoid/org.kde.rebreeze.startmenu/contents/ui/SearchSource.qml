/*
    One source of the search: a set of KRunner plugins that answer with one
    kind of result (apps, documents, the calculator …), through the model
    Kickoff uses (Kicker.RunnerModel, results of the plugins merged).

    A source per kind, not one model for everything: the kind of a result is
    then known for certain (the models only tell a translated category name),
    a source can be switched off in the settings, and each one says by itself
    whether it is still searching.

    The search (SearchEngine.qml) reads rows() and listens to revision and
    querying. The same interface is all a stand-in needs (plasmoid/tests).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQml.Models

import org.kde.plasma.private.kicker as Kicker

Item {
    id: source

    property string kind
    property var runners: []
    // switched on in the settings of the menu
    property bool active: true
    property string query

    readonly property bool querying: active && query !== "" && model.querying
    // counts up whenever the results change
    property int revision: 0

    readonly property var matches: model.count > 0 ? model.modelForRow(0) : null

    visible: false

    // [{kind, key, title, subtitle, group, icon, favoriteId, url, actions, source}]
    function rows() {
        const out = [];
        if (!active || query === "")
            return out;
        for (let i = 0; i < mirror.count; ++i) {
            const m = mirror.objectAt(i);
            if (m)
                out.push(entry(m.model));
        }
        return out;
    }
    function entry(m) {
        const url = String(m.url || "");
        const favoriteId = String(m.favoriteId || "");
        const title = String(m.display || "");
        const subtitle = String(m.description || "");
        return {
            kind: source.kind,
            key: source.kind + "\n" + (favoriteId || url || title + "\n" + subtitle),
            title: title,
            subtitle: subtitle,
            group: String(m.group || ""),
            icon: m.decoration,
            favoriteId: favoriteId,
            url: url,
            actions: m.actionList || [],
            source: source
        };
    }
    // The rows of the model move while the plugins answer: a result is
    // looked up again when it is started
    function rowOf(key) {
        for (let i = 0; i < mirror.count; ++i) {
            const m = mirror.objectAt(i);
            if (m && entry(m.model).key === key)
                return i;
        }
        return -1;
    }
    // true when something was started
    function trigger(key, actionId, argument) {
        const row = rowOf(key);
        return row >= 0 && matches !== null && matches.trigger(row, actionId || "", argument === undefined ? null : argument);
    }

    Kicker.RunnerModel {
        id: model
        appletInterface: root
        mergeResults: true
        runners: source.runners
        query: source.active ? source.query : ""
    }

    Instantiator {
        id: mirror
        model: source.matches
        delegate: QtObject {
            required property int index
            required property var model
        }
        onObjectAdded: source.revision++
        onObjectRemoved: source.revision++
    }
    Connections {
        target: source.matches
        ignoreUnknownSignals: true
        function onDataChanged() { source.revision++; }
        function onModelReset() { source.revision++; }
        function onRowsMoved() { source.revision++; }
    }
}
