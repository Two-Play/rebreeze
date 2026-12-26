    // appended by startmenu.sh to its private copy of StartMenu.qml, so the
    // ids of the menu are in reach. Never triggers a session action: those
    // would reach the real system.
    TestCase {
        id: keys
        name: "keys"
        when: false
        visible: false
    }
    Timer {
        id: driver
        property int step: 0
        property int waited: 0
        property int passed: 0
        property int failed: 0
        property var order: []
        interval: 1000
        repeat: true
        running: true
        function check(name, ok, detail) {
            if (ok) { passed++; console.warn("PASS", name); }
            else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
        }
        function shot(name) {
            if (TEST_SHOTS === "") return;
            menu.grabToImage(r => r.saveToFile(TEST_SHOTS + "/" + name + ".png"));
        }
        function pinned() { return Array.from(root.pinnedModel.favorites).map(String); }
        onTriggered: {
            switch (step++) {
            case 0:
                break;
            case 1:
                check("opens on the home page", menu.page === "home" && !menu.searching, menu.page);
                check("pinned apps", root.pinnedModel.count > 0, root.pinnedModel.count);
                check("apps that are not installed are dropped", pinned().indexOf("firefox-not-there.desktop") < 0, pinned());
                const apps = root.appsModel, labels = [];
                for (let i = 0; apps && i < apps.count; ++i) labels.push(apps.labelForRow(i));
                check("all apps lists the programs, not the categories", labels.indexOf("Dolphin") >= 0 && labels.indexOf("Konsole") >= 0, labels.slice(0, 12));
                check("session actions offered", root.systemModel.count > 0, root.systemModel.count);
                shot("home");
                check("category blocks on the home page", homePage.blocks().length > 2
                      && homePage.blocks().every(b => b.title !== "" && b.apps && b.apps.count > 0), homePage.blocks().length);
                const block = homePage.blocks()[0];
                block.opened();
                check("a block opens its category", menu.page === "all" && !allAppsPage.overview && allAppsPage.listModel === block.apps, [menu.page, allAppsPage.categoryRow]);
                check("back from it leads home", !allAppsPage.goBack());
                menu.reset();
                break;
            case 2:
            case 3:
                break;
            case 4:
                menu.page = "all";
                break;
            case 5:
                check("all apps page", allAppsPage.visible && !homePage.visible, [allAppsPage.x, homePage.x]);
                shot("all-apps");
                allAppsPage.setByCategory(true);
                break;
            case 6: {
                check("category overview", allAppsPage.overview && root.rootModel.count > 2, root.rootModel.count);
                shot("categories");
                break;
            }
            case 7: {
                // the category that holds Konsole
                for (let i = allAppsPage.firstCategory(); i < root.rootModel.count; ++i) {
                    allAppsPage.openCategory(i);
                    const m = allAppsPage.listModel, names = [];
                    for (let k = 0; k < m.count; ++k) names.push(m.labelForRow(k));
                    if (names.indexOf("Konsole") >= 0) break;
                }
                check("a category lists its apps", !allAppsPage.overview && allAppsPage.listModel.count > 0
                      && allAppsPage.listModel.count < root.appsModel.count, [allAppsPage.categoryRow, root.appsModel.count]);
                break;
            }
            case 8:
                shot("category-apps");
                break;
            case 9:
                check("back to the categories", allAppsPage.goBack() && allAppsPage.overview && !allAppsPage.goBack());
                allAppsPage.setByCategory(false);
                menu.reset();
                check("reset goes home", menu.page === "home");
                break;
            case 10: {
                const first = pinned()[0];
                const before = pinned().length;
                root.unpin(root.appId(first));
                check("unpin", !root.isPinned(first) && pinned().length === before - 1 && pinned().indexOf(first) < 0, pinned());
                root.pin("applications:" + root.appId(first));
                check("pin again, at the end", root.isPinned(first) && root.appId(pinned()[pinned().length - 1]) === root.appId(first), pinned());
                break;
            }
            case 11:
                order = pinned();
                root.pinnedModel.moveRow(0, 1);
                break;
            case 12:
                check("reorder", pinned()[1] === order[0] && pinned()[0] === order[1], pinned().slice(0, 3));
                check("order is saved", String(Plasmoid.configuration.pinned) === String(root.pinnedModel.favorites), String(Plasmoid.configuration.pinned));
                break;
            case 13:
                // a menu in a window of its own needs a real click (KWin
                // dismisses it otherwise): here it is drawn inside the menu
                actionMenu.menu.popupType = 0; // Popup.Item
                check("dropdown opens", actionMenu.show(menu, 40, 200, [{ text: "Sleep", icon: "system-suspend", run: () => {} },
                      { text: "Restart", icon: "system-reboot", run: () => {} }], [], null) && actionMenu.menu.count === 2, actionMenu.menu.count);
                break;
            case 14:
                check("dropdown visible", actionMenu.menu.visible);
                actionMenu.menu.currentIndex = 0;
                break;
            case 15:
                if (TEST_SHOTS !== "") actionMenu.menu.background.parent.grabToImage(r => r.saveToFile(TEST_SHOTS + "/dropdown.png"));
                break;
            case 16:
                actionMenu.close();
                break;
            case 17: {
                check("dropdown closes", !actionMenu.menu.visible);
                // entries of the launcher model (jump list actions)
                let got = null;
                actionMenu.menu.popupType = 0;
                check("model actions open", actionMenu.show(menu, 40, 200, [], [{ text: "New Window", icon: "window-new", actionId: "newwin", actionArgument: 7 }],
                      (id, arg) => { got = [id, arg]; }) && actionMenu.menu.count === 1, actionMenu.menu.count);
                const item = actionMenu.menu.itemAt(0);
                check("model action shows its text", item && item.text === "New Window", item ? item.text : null);
                if (item) item.clicked();
                check("model action reaches the handler", got !== null && got[0] === "newwin" && got[1] === 7, got);
                actionMenu.close();
                break;
            }
            case 18: {
                // letter grid: keyboard (state and functions, no key events)
                menu.reset();
                menu.page = "all";
                allAppsPage.setByCategory(false);
                break;
            }
            case 19: {
                const find = (item, name) => {
                    if (item.objectName === name) return item;
                    for (const c of item.children) { const f = find(c, name); if (f) return f; }
                    return null;
                };
                const picker = find(allAppsPage, "letterPicker"), grid = find(allAppsPage, "letterGrid");
                check("letter grid exists", picker !== null && grid !== null);
                if (picker && grid) {
                    picker.visible = true;
                    check("grid has the focus", grid.activeFocus, grid.activeFocus);
                    check("grid starts on the first letter with apps", grid.present(grid.current), [grid.current, Object.keys(allAppsPage.letterRows)]);
                    const first = grid.current;
                    grid.move(1, 0);
                    check("Right goes on, skipping letters without apps", grid.current > first && grid.present(grid.current), [first, grid.current]);
                    grid.move(-1, 0);
                    check("Left goes back", grid.current === first);
                    grid.move(0, 1);
                    check("Down jumps a row", grid.current >= first + 4 || grid.current === first, [first, grid.current]);
                    picker.choose(grid.letters[grid.current]);
                    check("choosing a letter closes the grid", !picker.visible, picker.visible);
                }
                break;
            }
            case 20: {
                // configuration page "General" loads
                const comp = Qt.createComponent("ConfigGeneral.qml");
                const cfg = comp.status === Component.Ready ? comp.createObject(menu, {}) : null;
                check("config page loads", cfg !== null, comp.errorString());
                if (cfg) {
                    cfg.cfg_allAppsByCategory = true; cfg.cfg_showRecommended = false;
                    check("config page: values reach the controls", cfg.cfg_allAppsByCategory === true && cfg.cfg_showRecommended === false
                          && cfg.cfg_showRecommendedDefault === true && cfg.cfg_iconDefault === "start-here-kde-symbolic");
                    const sources = ["Apps", "Settings", "Files", "Calculator", "Web", "Commands"];
                    check("config page: a switch for every source of the search, on by default",
                          sources.every(n => cfg["cfg_search" + n] !== undefined && cfg["cfg_search" + n + "Default"] === true
                                             && Plasmoid.configuration["search" + n] === true),
                          sources.map(n => [cfg["cfg_search" + n], cfg["cfg_search" + n + "Default"], Plasmoid.configuration["search" + n]]));
                    sources.forEach(n => cfg["cfg_search" + n] = true);
                    cfg.cfg_searchFiles = false;
                    check("config page: a source can be switched off", cfg.cfg_searchFiles === false && cfg.cfg_searchApps === true);
                    cfg.destroy();
                }
                const cm = Qt.createComponent(Qt.resolvedUrl("../config/config.qml"));
                check("config model loads", cm.status === Component.Ready, cm.errorString());
                break;
            }
            case 21:
                running = false;
                menu.reset();
                searchTest.running = true;
                break;
            }
        }
    }

    // ── the search ────────────────────────────────────────────────────────
    // First with the real KRunner plugins on the test data startmenu.sh
    // prepares (test apps, test documents with a file index of their own),
    // then with stand-ins for the sources, where the test decides when
    // which source answers. A step that returns false is asked again.
    Component {
        id: fakeSource
        QtObject {
            property string kind
            property bool active: true
            property string query
            property bool querying: false
            property int revision: 0
            property var titles: []
            property string triggered: ""
            function rows() {
                const me = this;
                return query === "" ? [] : titles.map(t => ({ kind: kind, key: kind + "\n" + t, title: t, subtitle: "", group: "", icon: "",
                                                              favoriteId: kind === "apps" ? "applications:" + t.toLowerCase().replace(/ /g, "-") + ".desktop" : "",
                                                              url: "", actions: [], source: me }));
            }
            function trigger(key, actionId, argument) { triggered = key; return true; }
        }
    }
    Timer {
        id: searchTest
        property int at: 0
        property int tries: 0
        property var realSources: null
        property var fake: ({})
        property var before: []
        readonly property var engine: root.search
        interval: 150
        repeat: true

        function check(name, ok, detail) { driver.check(name, ok, detail); }
        function shot(name) { driver.shot(name); }
        function rows() {
            const out = [];
            for (let i = 0; i < engine.shown.count; ++i) {
                const r = engine.shown.get(i);
                out.push({ key: r.key, section: r.section, e: engine.entry(r.key) });
            }
            return out;
        }
        function titles(section) { return rows().filter(r => !section || r.section === section).map(r => r.e ? r.e.title : null); }
        function sections() { return rows().map(r => r.section).filter((s, i, all) => all.indexOf(s) === i); }
        function idle() { return engine.settled && !engine.querying; }
        function type(text) { searchField.clear(); searchField.input.forceActiveFocus(); searchField.insertText(text); }
        function actionTexts() { return searchPage.actions.map(a => a.text); }
        function selectTitle(title) {
            const i = rows().findIndex(r => r.e && r.e.title === title);
            if (i >= 0) searchPage.select(i);
            return i >= 0;
        }
        function walk(item, visit) {
            if (!item) return;
            visit(item);
            Array.from(item.children || []).forEach(c => walk(c, visit));
        }
        // the PanelHighlight inside a chip or an action
        function highlight(item) {
            let found = null;
            walk(item, i => { if (!found && i !== item && i.hoverLevel !== undefined && i.focused !== undefined) found = i; });
            return found;
        }
        function useFakes(kinds) {
            const made = {};
            kinds.forEach(k => made[k] = fakeSource.createObject(menu, { kind: k }));
            fake = made;
            engine.sources = kinds.map(k => made[k]);
        }

        property var steps: [
            // ── typing anywhere searches ──────────────────────────────────
            () => {
                menu.reset();
                menu.currentPage().enterFromTop();
                check("the pinned grid has the keys, not the search field", !searchField.input.activeFocus);
                keys.keyClick(Qt.Key_Q);
                check("a key typed in the grid starts the search", searchField.text === "q" && searchField.input.activeFocus && menu.searching, searchField.text);
                searchField.insertText("uillfeather");
                // Enter right after typing: the list is not that of this text yet
                searchPage.triggerCurrent();
                check("Enter right after typing waits for the results", searchPage.triggerWhenDone && !engine.settled, [searchPage.triggerWhenDone, engine.settled]);
                searchPage.triggerWhenDone = false;
            },
            // ── real plugins: apps and documents (Baloo) ──────────────────
            () => {
                if (!idle() || titles().length < 6) return false;
                const r = rows();
                check("apps and indexed documents are found", titles().indexOf("Quillfeather Viewer") >= 0 && titles().indexOf("quillfeather-report.txt") >= 0
                      && titles().indexOf("quillfeather budget.txt") >= 0, titles());
                check("the best match is on top, the ReBreeze app before the other", r[0].section === "best" && r[0].e.title === "Quillfeather Notes", [r[0].section, r[0].e.title]);
                // (KRunner's web shortcuts offer the default search engine for any text)
                check("grouped by kind: apps, then documents, then the web", JSON.stringify(sections()) === JSON.stringify(["best", "apps", "documents", "web"]), sections());
                check("groups have names", engine.sectionName("best") !== "" && engine.sectionName("documents") !== engine.sectionName("apps"));
                check("the best match is selected and shown large", searchPage.list.currentIndex === 0 && searchPage.card.visible && searchPage.current.title === "Quillfeather Notes");
                const a = actionTexts();
                check("actions of an app", a.indexOf("Open") === 0 && a.indexOf("Run as administrator") > 0 && a.indexOf("Pin to Start") > 0
                      && a.indexOf("Open file location") > 0 && a.indexOf("Edit Application…") > 0, a);
                check("no task bar in reach: no pinning to it", a.indexOf("Pin to task bar") < 0, a);
                shot("search");
            },
            // ── keyboard: results ─────────────────────────────────────────
            () => {
                check("no focus ring before the keyboard is used", !searchPage.list.currentItem.ring);
                keys.keyClick(Qt.Key_Down);
                check("Down selects the next result", searchPage.list.currentIndex === 1 && searchPage.current.title === titles()[1], searchPage.list.currentIndex);
                check("the selected result shows the focus ring", searchPage.list.currentItem.ring === true);
                check("the typing stays in the search field", searchField.input.activeFocus);
                const name = searchPage.list.currentItem.Accessible.name;
                check("a result tells screen readers its name and group", name.indexOf(titles()[1]) === 0 && name.indexOf(engine.sectionName("apps")) > 0, name);
                keys.keyClick(Qt.Key_Up);
                keys.keyClick(Qt.Key_Up);
                check("Up goes back and stops at the top", searchPage.list.currentIndex === 0);
                shot("search-keyboard");
            },
            // ── keyboard: actions ─────────────────────────────────────────
            () => {
                keys.keyClick(Qt.Key_Tab);
                const first = searchPage.actionRows.itemAt(0);
                check("Tab leads to the actions of the selected result", first.activeFocus && !searchField.input.activeFocus);
                check("the action shows the focus ring", highlight(first) !== null && highlight(first).focused === true);
                check("an action is a button with a name", first.Accessible.role === Accessible.Button && first.Accessible.name.indexOf("Open") === 0, first.Accessible.name);
                const pin = actionTexts().indexOf("Pin to Start");
                for (let i = 0; i < pin; ++i) keys.keyClick(Qt.Key_Down);
                check("Down moves through the actions", searchPage.actionRows.itemAt(pin).activeFocus);
                keys.keyClick(Qt.Key_Return);
                check("Enter runs the action: pinned to Start", root.isPinned(searchPage.current.favoriteId) && actionTexts()[pin] === "Unpin from Start", actionTexts());
                shot("search-actions");
            },
            () => {
                const pin = actionTexts().indexOf("Unpin from Start");
                check("the focus stays on the action that changed", pin > 0 && searchPage.actionRows.itemAt(pin).activeFocus);
                keys.keyClick(Qt.Key_Space);
                check("Space runs it too: unpinned", !root.isPinned(searchPage.current.favoriteId), actionTexts());
            },
            () => {
                keys.keyClick(Qt.Key_Left);
                check("Left leads back to the search field", searchField.input.activeFocus && searchField.text === "quillfeather");
                keys.keyClick(Qt.Key_Tab);
                keys.keyClick(Qt.Key_Escape);
                check("Escape in the actions leads back and keeps the text", searchField.input.activeFocus && searchField.text === "quillfeather");
                // as administrator: the command line is recorded, not run
                searchPage.runAction(searchPage.current, searchPage.actions.find(a => a.id === "admin"));
                const cmd = root.testRan[root.testRan.length - 1] || "";
                check("run as administrator asks kdesu (or pkexec) with the quoted desktop file",
                      cmd.indexOf("/applications/org.kde.rebreeze.quillfeather.desktop'; ") > 0 && cmd.indexOf("f='/") === 0 && cmd.indexOf("exec kdesu -c \"$c\"") > 0 && cmd.indexOf("pkexec") > 0, cmd);
                check("text from outside is quoted for the shell", root.shellQuote("a'b $(c) \"d\"") === "'a'\\''b $(c) \"d\"'", root.shellQuote("a'b $(c) \"d\""));
            },
            // ── documents: location, plain text ───────────────────────────
            // (starting something closed the menu and cleared the search)
            () => { type("quillfeather"); },
            () => {
                if (!idle() || titles().length < 6) return false;
                const name = "quillfeather <b>bold<b> & 'q' $(x).txt";
                check("a document with markup in its name is found", selectTitle(name), titles("documents"));
                const formats = [];
                walk(searchPage, i => { if (i.textFormat !== undefined && i.text !== undefined && i.visible) formats.push(i.textFormat); });
                check("every text of the search page is plain text", formats.length > 10 && formats.every(f => f === Text.PlainText), formats);
                check("the name is shown as it is", searchPage.list.currentItem.title === name && searchPage.current.title === name);
                const a = actionTexts();
                check("actions of a document", a[0] === "Open" && a.indexOf("Open location") === 1 && a.indexOf("Open Containing Folder") < 0 && a.indexOf("Run as administrator") < 0, a);
                const hint = searchPage.actionRows.itemAt(1).Accessible.name;
                check("the action tells its key", hint.indexOf("Ctrl+Enter") > 0, hint);
                shot("search-document");
            },
            () => {
                searchField.input.forceActiveFocus();
                keys.keyClick(Qt.Key_Return, Qt.ControlModifier);
                const opened = root.testOpened[root.testOpened.length - 1] || "";
                check("Ctrl+Enter opens the folder of the document", opened.startsWith("file:///") && opened.endsWith("/home/Documents"), opened);
            },
            // ── filter chips ──────────────────────────────────────────────
            () => {
                type("quillfeather");
            },
            () => {
                if (!idle() || titles().length < 5) return false;
                keys.keyClick(Qt.Key_Backtab);
                const all = searchPage.chipRows.itemAt(0);
                check("Shift+Tab leads to the filter chips", all.activeFocus && all.checked && highlight(all).focused === true);
                check("a chip tells screen readers its name and state", all.Accessible.name === "All" && all.Accessible.checked === true && searchPage.chipRows.itemAt(1).Accessible.checked === false);
                check("chips: All, Apps, Documents, Settings", JSON.stringify(engine.filters.map(f => f.id)) === JSON.stringify(["all", "apps", "documents", "settings"]));
                keys.keyClick(Qt.Key_Right);
                check("Right chooses Apps", engine.filter === "apps" && searchPage.chipRows.itemAt(1).activeFocus);
                check("Apps: only apps, the best first", rows().length === 2 && rows().every(r => r.e.kind === "apps") && rows()[0].section === "best", rows().map(r => [r.section, r.e.title]));
                keys.keyClick(Qt.Key_Right);
                check("Documents: only documents", engine.filter === "documents" && rows().length === 3 && rows().every(r => r.e.kind === "documents"), titles());
                shot("search-filter-documents");
            },
            () => {
                keys.keyClick(Qt.Key_Right);
                check("Settings: nothing of that kind, and it says so", engine.filter === "settings" && rows().length === 0 && searchPage.emptyState.visible && engine.total >= 5, engine.total);
                shot("search-filter-empty");
            },
            () => {
                keys.keyClick(Qt.Key_Escape);
                check("Escape in the chips leads back and keeps text and filter", searchField.input.activeFocus && searchField.text === "quillfeather" && engine.filter === "settings");
                let button = null;
                walk(searchPage.emptyState, i => { if (i.button === true) button = i; });
                check("the empty filter offers all results", button !== null && button.visible);
                if (button) button.clicked();
                check("and shows them", engine.filter === "all" && rows().length >= 5 && !searchPage.emptyState.visible);
            },
            // ── calculator and units (real plugins) ───────────────────────
            () => { type("2+3"); },
            () => {
                if (!idle() || rows().length === 0) return false;
                const r = rows()[0];
                check("a calculation is answered on top", r.section === "best" && r.e.kind === "calc" && r.e.title === "5", [r.section, r.e.kind, r.e.title]);
                check("its action copies the result", actionTexts()[0] === "Copy result", actionTexts());
                shot("search-calculator");
            },
            () => { type("10 km in miles"); },
            () => {
                if (!idle() || rows().length === 0) return false;
                const r = rows()[0];
                check("units are converted", r.e.kind === "calc" && r.e.title.indexOf("mi") > 0, r.e.title);
                type("display");
            },
            // ── settings: the pages of the ReBreeze settings ──────────────
            () => {
                if (!idle() || rows().length === 0) return false;
                check("the stand-in for the ReBreeze settings app is seen as installed", engine.ownSettings === true);
                const r = rows()[0];
                check("a ReBreeze settings page is the best match", r.e.kind === "settings" && r.e.page === "@display" && r.e.title === "Display", [r.e.kind, r.e.title]);
                check("KDE's module for it is not listed beside it", titles().indexOf("Display Configuration") < 0, titles());
                // ("display" is also a program on many systems: the command line offers to run it)
                check("a command line is never before a real result", rows().every((x, i) => x.e.kind !== "command" || i === rows().length - 1), rows().map(x => x.e.kind));
                keys.keyClick(Qt.Key_Return);
                const cmd = root.testRan[root.testRan.length - 1] || "";
                check("Enter opens that page in the settings app", cmd.endsWith("exec rebreeze-settings '@display'"), cmd);
            },
            () => { type("display"); },
            () => {
                if (!idle() || rows().length === 0) return false;
                shot("search-settings");
            },
            () => {
                keys.keyClick(Qt.Key_Backtab);
                for (let i = 0; i < 3; ++i) keys.keyClick(Qt.Key_Right);
                check("Settings chip: only settings", engine.filter === "settings" && rows().length > 0 && rows().every(x => x.e.kind === "settings"), titles());
                type("wifi");
            },
            () => {
                if (!idle() || rows().length === 0) return false;
                check("a page is found by its search words", titles().indexOf("Network") >= 0, titles());
                check("and by its English words whatever the language", root.search.sources[1].pages.every(p => p.english.indexOf(p.id === "@display" ? "resolution" : "") >= 0));
                check("every page of the list has what a result needs", root.search.sources[1].pages.length > 60
                      && root.search.sources[1].pages.every(p => p.id.charAt(0) === "@" && p.title !== "" && p.text !== "" && p.icon !== ""));
                // without the ReBreeze settings app: KDE's modules
                engine.ownSettings = false;
                type("display");
            },
            () => {
                if (!idle() || rows().length === 0) return false;
                check("without the ReBreeze settings app KDE's settings modules are found", rows().some(r => r.e.kind === "settings" && r.e.url.indexOf("kcm_") > 0) && !rows().some(r => r.e.page), titles());
                engine.ownSettings = true;
                type("gg:quillfeather");
            },
            // ── web shortcuts, and switching sources off ──────────────────
            () => {
                if (!idle()) return false;
                if (rows().length === 0 && tries < 20) return false;
                check("a web shortcut answers to its keyword (switched on in KRunner by default)", rows().length > 0 && rows()[0].e.kind === "web", titles());
                Plasmoid.configuration.searchWeb = false;
                Plasmoid.configuration.searchApps = false;
                type("gg:quillfeather");
            },
            () => {
                if (!idle()) return false;
                check("switched off in the settings: no web results", rows().every(r => r.e.kind !== "web"), titles());
                type("quillfeather");
            },
            () => {
                if (!idle() || rows().length < 3) return false;
                check("switched off in the settings: no apps", rows().every(r => r.e.kind !== "apps") && rows().some(r => r.e.kind === "documents"), titles());
                Plasmoid.configuration.searchWeb = true;
                Plasmoid.configuration.searchApps = true;
                type("zzqxv quillfeatherless");
            },
            // ── nothing found; Escape ─────────────────────────────────────
            () => {
                if (!idle()) return false;
                let text = "";
                walk(searchPage.emptyState, i => { if (i.text !== undefined && i.font && i.font.weight === Font.DemiBold) text = i.text; });
                check("nothing found says so, with the text", rows().length === 0 && searchPage.emptyState.visible && !searchPage.card.visible && text.indexOf("zzqxv quillfeatherless") > 0, text);
                shot("search-nothing");
            },
            () => { type("quillfeather"); },
            () => {
                if (!idle() || rows().length < 5) return false;
                // a result is started (the test apps run "true")
                check("Enter opens the result", searchPage.current.source.trigger(searchPage.current.key, "", null) === true);
            },
            () => {
                type("quillfeather");
                root.expanded = true;
                searchField.input.forceActiveFocus();
                searchField.insertText("s");
                const open = root.expanded;
                keys.keyClick(Qt.Key_Escape);
                check("Escape clears the search and leaves the menu open", searchField.text === "" && !menu.searching && root.expanded === open, [searchField.text, open, root.expanded]);
                keys.keyClick(Qt.Key_Escape);
                check("a second Escape closes the menu", open === true && root.expanded === false, [open, root.expanded]);
            },

            // ── stand-ins: when which source answers ──────────────────────
            () => {
                realSources = engine.sources;
                useFakes(["apps", "documents", "command"]);
                fake.command.titles = ["Run alpha"];
                fake.apps.titles = ["Alphabet", "Alpha Editor"];
                fake.documents.querying = true;        // slow: still searching
                type("alpha");
                check("while the first list is on its way nothing is shown as found or missing", !engine.settled && !searchPage.emptyState.visible);
            },
            () => {
                if (!engine.settled) return false;
                check("the first list does not wait for a slow source", engine.querying && JSON.stringify(titles()) === JSON.stringify(["Alpha Editor", "Alphabet", "Run alpha"]), titles());
                check("the word that starts the title wins", rows()[0].section === "best" && rows()[0].e.title === "Alpha Editor");
                searchPage.select(1);
                before = rows().map(r => r.key);
                // the slow source answers with a better match than everything shown
                fake.documents.titles = ["alpha"];
                fake.documents.revision++;
            },
            () => {
                if (rows().length < 4) return false;
                const now = rows();
                check("late results do not move what is shown", now[0].key === before[0] && now[1].key === before[1] && now[0].section === "best", now.map(r => [r.section, r.e.title]));
                check("they are added in their group below", now[2].section === "documents" && now[2].e.title === "alpha");
                check("the selection stays on its result", searchPage.currentKey === before[1] && searchPage.list.currentIndex === 1, searchPage.list.currentIndex);
                before = now.map(r => r.key);
                fake.apps.titles = ["Alphabet", "Alpha Editor", "Alpha Zed"];
                fake.apps.revision++;
                fake.documents.titles = ["alpha", "alpha two"];
                fake.documents.revision++;
                fake.documents.querying = false;
            },
            () => {
                if (rows().length < 6) return false;
                check("more results join the end of their group, in one step",
                      JSON.stringify(rows().map(r => r.section + ":" + r.e.title)) === JSON.stringify(["best:Alpha Editor", "apps:Alphabet", "apps:Alpha Zed", "documents:alpha", "documents:alpha two", "command:Run alpha"]),
                      rows().map(r => r.section + ":" + r.e.title));
                check("the selection is still the same", searchPage.currentKey === before[1]);
                // Enter right after other text: never the best match of the old text
                fake.apps.titles = ["Beta Player"];
                fake.documents.titles = [];
                fake.command.titles = [];
                searchField.clear();
                searchField.insertText("beta");
                keys.keyClick(Qt.Key_Return);
                check("Enter right after typing starts nothing yet", fake.apps.triggered === "" && searchPage.triggerWhenDone);
            },
            () => {
                if (fake.apps.triggered === "") return false;
                check("then it starts the best match of the new text", fake.apps.triggered === "apps\nBeta Player", fake.apps.triggered);
            },
            // quiet loading, then nothing found
            () => {
                fake.apps.titles = [];
                fake.apps.querying = true;
                fake.documents.querying = true;
                type("gamma");
                before = [Date.now()];
            },
            () => {
                if (Date.now() - before[0] < 1000) return false;
                check("searching: a quiet line, no “nothing found”", searchPage.busyLine.shown && engine.settled && !searchPage.emptyState.visible && rows().length === 0,
                      [searchPage.busyLine.shown, engine.settled, searchPage.emptyState.visible]);
                shot("search-loading");
            },
            () => {
                fake.apps.querying = false;
                fake.documents.querying = false;
            },
            () => {
                check("every source answered with nothing: nothing found", searchPage.emptyState.visible && !searchPage.busyLine.shown);
                // more results than a group shows
                const many = [];
                for (let i = 1; i <= 12; ++i) many.push("Delta " + i);
                fake.apps.titles = many;
                fake.documents.titles = ["delta notes"];
                type("delta");
            },
            () => {
                if (!idle() || rows().length === 0) return false;
                check("a group is cut short while every kind is shown", titles("apps").length === engine.caps.apps && titles("documents").length === 1, titles());
                engine.filter = "apps";
                check("its filter shows all of them", rows().length === 12, rows().length);
                engine.filter = "all";
                // pinning to the task bar: a stand-in for the ReBreeze task bar of the panel
                const bar = { pluginName: "org.kde.rebreeze.tasks", configuration: { launchers: ["applications:other.desktop"] } };
                root.taskBars = [bar];
                const pin = searchPage.actions.find(a => a.id === "taskpin");
                check("with a ReBreeze task bar in the panel an app can be pinned to it", pin !== undefined && pin.text === "Pin to task bar", actionTexts());
                searchPage.runAction(searchPage.current, pin);
                check("pinning adds the app to the task bar's list", JSON.stringify(bar.configuration.launchers) === JSON.stringify(["applications:other.desktop", "applications:delta-1.desktop"]), bar.configuration.launchers);
                const unpin = searchPage.actions.find(a => a.id === "taskunpin");
                check("then it offers to unpin", unpin !== undefined && searchPage.actions.find(a => a.id === "taskpin") === undefined, actionTexts());
                if (unpin) searchPage.runAction(searchPage.current, unpin);
                check("unpinning takes it out again", JSON.stringify(bar.configuration.launchers) === JSON.stringify(["applications:other.desktop"]), bar.configuration.launchers);
                root.taskBars = [];
                engine.sources = realSources;
                menu.reset();
            }
        ]
        onTriggered: {
            let done;
            try {
                done = steps[at]() !== false;
            } catch (e) {
                check("search test step " + at + " runs", false, String(e) + " " + (e.stack || ""));
                done = true;
            }
            if (!done && tries++ < 60)
                return;
            if (!done)
                check("search test step " + at + " got what it waited for", false, titles());
            tries = 0;
            if (++at >= steps.length) {
                running = false;
                console.warn("RESULT", driver.passed, "passed,", driver.failed, "failed");
            }
        }
    }
