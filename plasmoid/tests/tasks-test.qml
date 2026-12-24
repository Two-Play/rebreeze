        // appended by panel.sh inside the full representation of the task bar,
        // so `content`, `taskList`, `root` and `tasksModelObject` are in reach.
        // The windows are calculators (kcalc) that panel.sh opened in its own nested KWin.
        TestCase {
            id: wheelTest
            name: "wheel"
            when: false
            visible: false
        }
        Timer {
            property int step: 0
            property int waited: 0
            property int passed: 0
            property int failed: 0
            interval: 700
            repeat: true
            running: true
            function check(name, ok, detail) {
                if (ok) { passed++; console.warn("PASS", name); }
                else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
            }
            function hint(name) {
                for (const c of content.children) if (c.objectName === name) return c;
                return null;
            }
            function near(a, b) { return Math.abs(a - b) < 2; }
            onTriggered: {
                const win = content.Window.window;
                const cell = root.cellSize;
                switch (step++) {
                case 0:
                    if (taskList.count < 6 && waited++ < 12) { step--; break; }
                    check("windows are listed", taskList.count >= 6, taskList.count);
                    check("filter by screen is off by default", tasksModelObject.filterByScreen === false && Plasmoid.configuration.filterByScreen === false);
                    check("everything fits at first: no scrolling, no hints", !content.overflowing || win.width < content.fullLength, [content.overflowing, win.width, content.fullLength]);
                    // narrow window: three and a half cells
                    win.width = Math.round(cell * 3.5);
                    break;
                case 1:
                    // the active window (the last calculator) may have scrolled the bar: start at the left
                    content.scrollTo(0);
                    break;
                case 2:
                    check("narrow bar: cells keep their size", near(taskList.width, cell * 3.5) && near(taskList.itemAtIndex(0).width, cell),
                          [taskList.width, cell, taskList.itemAtIndex(0) ? taskList.itemAtIndex(0).width : null]);
                    check("narrow bar scrolls", content.overflowing && content.maxScroll > cell, [content.maxScroll, taskList.count]);
                    check("hint only on the side with more", hint("hintAfter").opacity > 0.5 && hint("hintBefore").opacity < 0.5,
                          [hint("hintBefore").opacity, hint("hintAfter").opacity]);
                    wheelTest.mouseWheel(taskList, cell * 1.5, cell / 2, 0, -120);
                    break;
                case 3:
                    check("wheel down scrolls by a cell (over a button)", near(content.scrollPos, cell), content.scrollPos);
                    check("hints on both sides in the middle", hint("hintBefore").opacity > 0.5 && hint("hintAfter").opacity > 0.5);
                    wheelTest.mouseWheel(taskList, cell * 1.5, cell / 2, 0, 120);
                    break;
                case 4:
                    check("wheel up scrolls back", near(content.scrollPos, 0), content.scrollPos);
                    wheelTest.mouseWheel(taskList, cell * 1.5, cell / 2, 0, -120 * 40);
                    break;
                case 5:
                    check("scrolling stops at the end", near(content.scrollPos, content.maxScroll), [content.scrollPos, content.maxScroll]);
                    check("no hint beyond the end", hint("hintAfter").opacity < 0.5 && hint("hintBefore").opacity > 0.5);
                    content.scrollTo(0);
                    break;
                case 6: {
                    check("at the start again", near(content.scrollPos, 0));
                    // the active task is scrolled into view
                    const last = taskList.count - 1;
                    content.activeItem = null;
                    content.reveal(taskList.itemAtIndex(last));
                    break;
                }
                case 7: {
                    check("reveal brings the last button fully into view", near(content.scrollPos, content.maxScroll), [content.scrollPos, content.maxScroll]);
                    content.scrollTo(0);
                    break;
                }
                case 8:
                    // really activate windows: first the first one, then one far down the bar
                    tasksModelObject.requestActivate(tasksModelObject.makeModelIndex(0));
                    break;
                case 9:
                    check("the first window is active and in view", taskList.itemAtIndex(0).isActive && near(content.scrollPos, 0),
                          [taskList.itemAtIndex(0).isActive, content.scrollPos]);
                    tasksModelObject.requestActivate(tasksModelObject.makeModelIndex(taskList.count - 1));
                    break;
                case 10: {
                    const it = taskList.itemAtIndex(taskList.count - 1);
                    check("an activated window far down is scrolled into view",
                          it.isActive && near(content.scrollPos, content.maxScroll) && it.x + it.width - taskList.contentX <= taskList.width + 2,
                          [it.isActive, content.scrollPos, content.maxScroll]);
                    // wide window: all fit again
                    win.width = Math.round(content.fullLength + 40);
                    break;
                }
                case 11:
                    check("wide bar: nothing to scroll, no hints", !content.overflowing && hint("hintAfter").opacity < 0.5 && hint("hintBefore").opacity < 0.5,
                          [content.overflowing, content.maxScroll]);
                    check("wide bar: back at the start", near(content.scrollPos, 0), content.scrollPos);
                    Plasmoid.configuration.filterByScreen = true;
                    break;
                case 12:
                    check("filter by screen follows the setting", tasksModelObject.filterByScreen === true);
                    Plasmoid.configuration.filterByScreen = false;
                    // configuration page "General" loads and shows the keys
                    {
                        const comp = Qt.createComponent("ConfigGeneral.qml");
                        const cfg = comp.status === Component.Ready ? comp.createObject(content, {}) : null;
                        check("config page loads", cfg !== null, comp.errorString());
                        if (cfg) {
                            // (Plasma fills the cfg_ values from main.xml; here they are set by hand)
                            cfg.cfg_filterByScreen = true; cfg.cfg_iconScale = 0.8; cfg.cfg_animationDuration = 100;
                            check("config page: values reach the controls", cfg.cfg_filterByScreen === true && near(cfg.cfg_iconScale, 0.8) && cfg.cfg_animationDuration === 100
                                  && cfg.cfg_animationDurationDefault === 260 && cfg.cfg_filterByScreenDefault === false,
                                  [cfg.cfg_filterByScreen, cfg.cfg_iconScale, cfg.cfg_animationDuration]);
                            cfg.destroy();
                        }
                        const cm = Qt.createComponent(Qt.resolvedUrl("../config/config.qml"));
                        check("config model loads", cm.status === Component.Ready, cm.errorString());
                    }
                    // keyboard on the buttons
                    win.width = Math.round(cell * 3.5);
                    break;
                case 13: {
                    content.scrollTo(0);
                    const t0 = taskList.itemAtIndex(0), t1 = taskList.itemAtIndex(1), tl = taskList.itemAtIndex(taskList.count - 1);
                    check("button is a focusable button with a name", t0.activeFocusOnTab && t0.Accessible.role === Accessible.Button && t0.Accessible.name !== "", t0.Accessible.name);
                    check("the active window says so", tl.isActive && tl.Accessible.name.indexOf(", active") > 0, tl.Accessible.name);
                    t0.forceActiveFocus(Qt.TabFocusReason);
                    wheelTest.keyClick(Qt.Key_Right);
                    check("Right moves the focus to the next button", t1.activeFocus, t1.activeFocus);
                    wheelTest.keyClick(Qt.Key_Left);
                    check("Left moves it back", t0.activeFocus);
                    wheelTest.keyClick(Qt.Key_Return);
                    break;
                }
                case 14: {
                    const t0 = taskList.itemAtIndex(0);
                    check("Return activates the window", t0.isActive, t0.isActive);
                    // focus a button out of sight: the bar scrolls to it
                    taskList.itemAtIndex(taskList.count - 1).forceActiveFocus(Qt.TabFocusReason);
                    break;
                }
                case 15:
                    check("focus scrolls the bar to the button", near(content.scrollPos, content.maxScroll), [content.scrollPos, content.maxScroll]);
                    win.width = Math.round(content.fullLength + 40);
                    break;
                case 16: {
                    // pinned follows the launcher list
                    const pinnedNow = () => { for (const c of taskList.contentItem.children) if (c.pinned === true) return true; return false; };
                    check("nothing is pinned at first", !pinnedNow());
                    tasksModelObject.requestAddLauncher("file:///usr/share/applications/org.kde.kcalc.desktop");
                    break;
                }
                case 17: {
                    const pinnedNow = () => { for (const c of taskList.contentItem.children) if (c.pinned === true) return true; return false; };
                    check("a pinned app reports pinned (no re-read needed)", pinnedNow(), tasksModelObject.launcherList);
                    tasksModelObject.requestRemoveLauncher("file:///usr/share/applications/org.kde.kcalc.desktop");
                    break;
                }
                case 18: {
                    const pinnedNow = () => { for (const c of taskList.contentItem.children) if (c.pinned === true) return true; return false; };
                    check("unpinned again", !pinnedNow(), tasksModelObject.launcherList);
                    running = false;
                    console.warn("RESULT", passed, "passed,", failed, "failed");
                    break;
                }
                }
            }
        }
