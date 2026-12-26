/*
    A source of the search (see SearchSource.qml) that knows the pages of the
    ReBreeze settings app: "display", "wifi", "dark mode" lead straight to
    the page. It answers at once, from the list in SettingsPages.qml.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

Item {
    id: source

    readonly property string kind: "settings"
    property bool active: true
    property string query
    readonly property bool querying: false
    property int revision: 0
    onQueryChanged: revision++
    onActiveChanged: revision++

    // set by the menu: starts a command line
    property var run: null

    visible: false

    SettingsPages {
        id: catalog
    }
    readonly property var pages: catalog.pages

    // every word of the query must be in the title, the description or the
    // search words of a page (in the language of the desktop or in English)
    function rows() {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        if (!active || words.length === 0 || query.trim().length < 2)
            return [];
        const out = [];
        pages.forEach(p => {
            const hay = (p.title + " " + p.text + " " + p.words).toLowerCase() + " " + p.english;
            if (!words.every(w => hay.indexOf(w) >= 0))
                return;
            out.push({
                kind: source.kind,
                key: source.kind + "\n" + p.id,
                title: p.title,
                subtitle: p.text,
                group: "",
                icon: p.icon,
                favoriteId: "",
                url: "",
                actions: [],
                own: true,
                page: p.id,
                source: source
            });
        });
        return out;
    }
    function trigger(key, actionId, argument) {
        const page = pages.find(p => source.kind + "\n" + p.id === key);
        if (!page || !run)
            return false;
        // the apps are in ~/.local/bin, often not in the PATH of Plasma; the
        // id is one of the list above, never text from outside
        run("PATH=\"$HOME/.local/bin:$PATH\"; exec rebreeze-settings '" + page.id + "'");
        return true;
    }
}
