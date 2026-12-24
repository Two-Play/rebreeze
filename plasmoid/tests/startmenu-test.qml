    // appended by startmenu.sh to its private copy of StartMenu.qml, so the
    // ids of the menu are in reach. Never triggers a session action: those
    // would reach the real system.
    Timer {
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
                searchField.input.forceActiveFocus();
                searchField.insertText("dolphin");
                // Enter while the runners still search must wait, not start the old best match
                // (cleared again at once: nothing is launched)
                if (root.runnerModel.querying) {
                    searchPage.triggerCurrent();
                    check("Enter waits while searching", searchPage.triggerWhenDone);
                    searchPage.triggerWhenDone = false;
                }
                break;
            case 3: {
                const results = root.runnerModel.count > 0 ? root.runnerModel.modelForRow(0).count : 0;
                if (results === 0 && waited++ < 8) { step--; break; }
                check("typing searches", menu.searching && results > 0, [menu.searching, results]);
                shot("search");
                break;
            }
            case 4:
                searchField.clear();
                check("cleared search shows home again", !menu.searching && menu.page === "home");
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
                    cfg.destroy();
                }
                const cm = Qt.createComponent(Qt.resolvedUrl("../config/config.qml"));
                check("config model loads", cm.status === Component.Ready, cm.errorString());
                break;
            }
            case 21:
                running = false;
                console.warn("RESULT", passed, "passed,", failed, "failed");
                break;
            }
        }
    }
