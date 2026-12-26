/*
    Own page "Multitasking": snapping windows, virtual desktops (KDE's
    module kcm_kwin_virtualdesktops: add, rename, remove, rows, wrapping
    around, desktops per screen, switching animation and on-screen
    display) and the task switcher (kcm_kwintabbox: main and alternative
    switcher with layout, filters, order and shortcuts, each on an inner
    level). Desktops are changed live through KWin's desktop manager, the
    rest lives in kwinrc and KWin re-reads it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "system"
    title: i18n("Multitasking")

    // "" = the page, "TabBox" / "TabBoxAlternative" = a task switcher
    property string level: ""
    trail: level === "TabBox" ? [i18n("Task switcher")] : level === "TabBoxAlternative" ? [i18n("Alternative task switcher")] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    readonly property string vdm: "org.kde.KWin.VirtualDesktopManager"
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }
    // ReBreeze's snap layouts (docs/windows.md): a KWin effect that ./windows.sh installs
    readonly property bool snapInstalled: { Sys.revision; return Sys.hasData("kwin/effects/rebreeze-snap/metadata.json"); }
    readonly property bool snapOn: snapInstalled && get("Plugins", "rebreeze-snapEnabled", false)
    function setSnap(on) {
        Sys.write("kwinrc", "Plugins", "rebreeze-snapEnabled", on);
        Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", on ? "loadEffect" : "unloadEffect", ["rebreeze-snap"]);
        Sys.touch();
    }
    function setSnapOption(key, value) {
        Sys.write("kwinrc", "Effect-rebreeze-snap", key, value);
        Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", ["rebreeze-snap"]);
        Sys.touch();
    }
    // [[position, id, name]]
    readonly property var desktops: {
        Sys.revision;
        const list = Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, "desktops") || [];
        return list.slice().sort((a, b) => a[0] - b[0]);
    }
    readonly property string currentDesktop: { Sys.revision; return Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, "current") || ""; }
    readonly property int rows: { Sys.revision; return Number(Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, "rows") || 1); }
    function desktopCall(method, args) {
        Sys.call("session", "org.kde.KWin", "/VirtualDesktopManager", vdm, method, args);
        Sys.touch();
    }

    // ---- switching animation: one effect of the category, or none -------
    readonly property var animations: KWinTools.desktopAnimations()
    readonly property string animation: {
        Sys.revision;
        const on = animations.find(a => get("Plugins", a.id + "Enabled", a.byDefault) === true);
        return on ? on.id : "";
    }
    function setAnimation(id) {
        for (const a of animations) {
            const on = a.id === id;
            Sys.write("kwinrc", "Plugins", a.id + "Enabled", on);
            Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", on ? "loadEffect" : "unloadEffect", [a.id]);
        }
        Sys.touch();
    }

    // ---- on-screen display: a KWin script ------------------------------
    readonly property bool osdOn: get("Plugins", "desktopchangeosdEnabled", false) === true
    function setOsd(on) {
        Sys.write("kwinrc", "Plugins", "desktopchangeosdEnabled", on);
        if (on) Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "start");
        else Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "unloadScript", ["desktopchangeosd"]);
        Sys.touch();
    }
    function osdOption(key, value) {
        Sys.write("kwinrc", "Script-desktopchangeosd", key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }

    // ---- task switcher -------------------------------------------------
    // bumped when the app gets the focus back, e.g. after downloading
    // new layouts in the KDE store window
    property int layoutsRevision: 0
    Connections {
        target: Qt.application
        function onStateChanged() { if (Qt.application.state === Qt.ApplicationActive) page.layoutsRevision++; }
    }
    readonly property var layouts: {
        layoutsRevision;
        const list = KWinTools.tabboxLayouts();
        for (const g of ["TabBox", "TabBoxAlternative"]) {
            const cur = String(get(g, "LayoutName", "thumbnail_grid"));
            if (!list.some(l => l.value === cur)) list.push({ value: cur, text: cur, path: "" });
        }
        return list;
    }
    readonly property bool canPreview: Sys.exists("/usr/libexec/kwin-tabbox-preview")
    readonly property var switcherActions: [
        ["Walk Through Windows", i18n("Next window")],
        ["Walk Through Windows (Reverse)", i18n("Previous window")],
        ["Walk Through Windows of Current Application", i18n("Next window of the current app")],
        ["Walk Through Windows of Current Application (Reverse)", i18n("Previous window of the current app")]
    ]
    readonly property var shortcuts: { Sys.revision; return Sys.shortcuts().filter(s => s.component === "kwin" && s.action.startsWith("Walk Through Windows")); }

    // =====================================================================
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Windows") }
        SwitchCard {
            iconName: "view-split-left-right"
            title: i18n("Snap windows")
            subtitle: i18n("Drag a window to the left or right edge to fill half the screen")
            isOn: page.get("Windows", "ElectricBorderTiling", true)
            onSwitched: on => page.set("Windows", "ElectricBorderTiling", on)
        }
        SwitchCard {
            iconName: "window-maximize"
            title: i18n("Maximize by dragging to the top")
            subtitle: i18n("Drag a window to the top edge to fill the screen")
            isOn: page.get("Windows", "ElectricBorderMaximize", true)
            onSwitched: on => page.set("Windows", "ElectricBorderMaximize", on)
        }
        SwitchCard {
            visible: page.snapInstalled
            iconName: "view-grid"
            title: i18n("Snap layouts")
            subtitle: i18n("Press Meta+Z or drag a window to the top edge to choose an area for it")
            isOn: page.snapOn
            onSwitched: on => page.setSnap(on)
        }
        SwitchCard {
            visible: page.snapOn
            iconName: "view-list-icons"
            title: i18n("Suggest windows for the other areas")
            subtitle: i18n("After a window is placed, choose what fills the rest of the layout")
            isOn: page.get("Effect-rebreeze-snap", "Assist", true)
            onSwitched: on => page.setSnapOption("Assist", on)
        }
        SwitchCard {
            visible: page.snapOn
            iconName: "view-split-top-bottom"
            title: i18n("Show layouts at the top edge")
            subtitle: i18n("While a window is dragged to the top of the screen")
            isOn: page.get("Effect-rebreeze-snap", "TopBar", true)
            onSwitched: on => page.setSnapOption("TopBar", on)
        }

        SectionLabel { text: i18n("Task switcher") }
        ComboCard {
            iconName: "window-duplicate"
            title: i18n("Task switcher (Alt+Tab)")
            subtitle: i18n("How open windows are shown")
            model: page.layouts
            value: String(page.get("TabBox", "LayoutName", "thumbnail_grid"))
            onActivated: v => page.set("TabBox", "LayoutName", v)
        }
        SettingCard {
            iconName: "configure"
            title: i18n("Task switcher settings")
            subtitle: i18n("Which windows, their order, shortcuts")
            onClicked: page.level = "TabBox"
        }
        SettingCard {
            iconName: "window-duplicate"
            title: i18n("Alternative task switcher")
            subtitle: i18n("A second switcher with its own shortcuts and settings")
            onClicked: page.level = "TabBoxAlternative"
        }

        // ---- Desktops --------------------------------------------------
        SectionLabel { text: i18n("Desktops") }
        Repeater {
            model: page.desktops
            delegate: SettingCard {
                id: desk
                required property var modelData
                required property int index
                iconName: "user-desktop"
                title: modelData[2]
                subtitle: modelData[1] === page.currentDesktop ? i18n("Current desktop") : ""
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.ToolButton {
                        icon.name: "edit-rename"
                        onClicked: { renameDialog.desktopId = desk.modelData[1]; renameDialog.open(); }
                        QQC2.ToolTip.text: i18n("Rename")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "edit-delete"
                        enabled: page.desktops.length > 1
                        onClicked: page.desktopCall("removeDesktop", [desk.modelData[1]])
                        QQC2.ToolTip.text: i18n("Remove")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
        SettingCard {
            id: addCard
            iconName: "list-add"
            title: i18n("Add a desktop")
            chevron: false
            onClicked: page.desktopCall("createDesktop", [page.desktops.length, i18n("Desktop %1", page.desktops.length + 1)])
            QQC2.Button {
                text: i18n("Add")
                icon.name: "list-add"
                onClicked: addCard.clicked()
            }
        }
        SpinCard {
            visible: page.desktops.length > 1
            iconName: "view-grid"
            title: i18n("Rows")
            from: 1
            to: Math.max(1, page.desktops.length)
            value: page.rows
            // without waiting; the revision moves on with the answer
            onChanged: v => Sys.setPropAsync("session", "org.kde.KWin", "/VirtualDesktopManager", page.vdm, "rows", v, "u")
        }
        SwitchCard {
            visible: page.desktops.length > 1
            iconName: "media-playlist-repeat"
            title: i18n("Wrap around when switching")
            subtitle: i18n("From the last desktop go on to the first")
            isOn: page.get("Windows", "RollOverDesktops", false) === true
            onSwitched: on => page.set("Windows", "RollOverDesktops", on)
        }
        SwitchCard {
            iconName: "monitor"
            title: i18n("Switch desktops separately on each screen")
            isOn: page.get("Windows", "PerOutputVirtualDesktops", false) === true
            onSwitched: on => page.set("Windows", "PerOutputVirtualDesktops", on)
        }
        ComboCard {
            iconName: "media-playback-start"
            title: i18n("Animation when switching")
            model: [{ value: "", text: i18n("None") }].concat(page.animations.map(a => ({ value: a.id, text: a.name })))
            value: page.animation
            onActivated: v => page.setAnimation(v)
        }
        // the options of the chosen animation (KDE shows them in the
        // effect's own settings dialog)
        ExpanderCard {
            id: animationOptions
            readonly property var opts: page.animation === "" || page.animation === "slide" ? [] : KWinTools.effectOptions(page.animation)
            visible: page.animation === "slide" || opts.length > 0
            iconName: "configure"
            title: i18n("Animation settings")
            function changed() {
                Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
                Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", [page.animation]);
            }
            SpinCard {
                visible: page.animation === "slide"
                title: i18n("Horizontal gap between desktops")
                from: 0
                to: 1000
                suffix: " px"
                value: Number(page.get("Effect-slide", "HorizontalGap", 45))
                onChanged: v => { Sys.write("kwinrc", "Effect-slide", "HorizontalGap", v); animationOptions.changed(); }
            }
            SpinCard {
                visible: page.animation === "slide"
                title: i18n("Vertical gap between desktops")
                from: 0
                to: 1000
                suffix: " px"
                value: Number(page.get("Effect-slide", "VerticalGap", 20))
                onChanged: v => { Sys.write("kwinrc", "Effect-slide", "VerticalGap", v); animationOptions.changed(); }
            }
            SwitchCard {
                visible: page.animation === "slide"
                title: i18n("Slide the desktop background too")
                isOn: page.get("Effect-slide", "SlideBackground", true) === true
                onSwitched: on => { Sys.write("kwinrc", "Effect-slide", "SlideBackground", on); animationOptions.changed(); }
            }
            Repeater {
                model: animationOptions.opts
                delegate: KwinScriptOption {
                    group: "Effect-" + page.animation
                    onEdited: animationOptions.changed()
                }
            }
        }
        ExpanderCard {
            iconName: "dialog-messages"
            title: i18n("Show the desktop name when switching")
            switchable: true
            isOn: page.osdOn
            onSwitched: on => page.setOsd(on)
            SpinCard {
                title: i18n("Shown for")
                enabled: page.osdOn
                from: 0
                to: 10000
                stepSize: 100
                suffix: " ms"
                value: Number(page.get("Script-desktopchangeosd", "PopupHideDelay", 1000))
                onChanged: v => page.osdOption("PopupHideDelay", v)
            }
            SwitchCard {
                title: i18n("Show where the desktop is in the layout")
                enabled: page.osdOn
                isOn: page.get("Script-desktopchangeosd", "TextOnly", false) !== true
                onSwitched: on => page.osdOption("TextOnly", !on)
            }
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "transform-move"
            title: i18n("Screen edges")
            subtitle: i18n("Actions when the pointer reaches a corner")
            onClicked: page.moduleClicked("@screenedges")
        }
        SettingCard {
            iconName: "window"
            title: i18n("Window behaviour")
            subtitle: i18n("Focus, title bar actions, moving windows")
            onClicked: page.moduleClicked("@windows")
        }
    }

    // ===================================================================== a task switcher
    ColumnLayout {
        id: switcher
        visible: page.level !== ""
        spacing: 4
        Layout.fillWidth: true
        readonly property string group: page.level === "TabBoxAlternative" ? "TabBoxAlternative" : "TabBox"
        readonly property string suffix: group === "TabBoxAlternative" ? " Alternative" : ""
        function get(key, fallback) { return page.get(group, key, fallback); }
        function set(key, value) { page.set(group, key, value); }
        readonly property bool listShown: get("ShowTabBox", true) === true
        // KWin's own preview helper, the same KDE's module starts
        function preview() {
            const l = page.layouts.find(x => x.value === String(get("LayoutName", "thumbnail_grid")));
            if (!l || l.path === "") return;
            const args = [l.path];
            if (Number(get("ShowDesktopMode", 0)) === 1) args.push("--show-desktop");
            Sys.start("/usr/libexec/kwin-tabbox-preview", args);
        }

        SectionLabel { first: true; text: i18n("Look") }
        ExpanderCard {
            iconName: "window-duplicate"
            title: i18n("Show a list of the windows")
            subtitle: switcher.listShown ? (page.layouts.find(l => l.value === String(switcher.get("LayoutName", "thumbnail_grid"))) || { text: "" }).text : ""
            switchable: true
            isOn: switcher.listShown
            onSwitched: on => switcher.set("ShowTabBox", on)
            expanded: true
            ComboCard {
                title: i18n("Layout")
                enabled: switcher.listShown
                model: page.layouts
                value: String(switcher.get("LayoutName", "thumbnail_grid"))
                comboWidth: Kirigami.Units.gridUnit * 13
                onActivated: v => switcher.set("LayoutName", v)
            }
            SettingCard {
                visible: page.canPreview
                title: i18n("Preview")
                subtitle: i18n("Shows the layout with the open windows")
                enabled: switcher.listShown
                chevron: false
                onClicked: switcher.preview()
                QQC2.Button {
                    text: i18n("Preview")
                    icon.name: "view-preview"
                    onClicked: switcher.preview()
                }
            }
            SettingCard {
                visible: Sys.hasProgram("knewstuff-dialog6")
                title: i18n("Get new layouts")
                subtitle: i18n("Layouts shared by other people in the KDE store")
                chevron: false
                onClicked: Sys.start("knewstuff-dialog6", ["kwinswitcher.knsrc"])
                QQC2.Button {
                    text: i18n("Get new")
                    icon.name: "get-hot-new-stuff"
                    onClicked: Sys.start("knewstuff-dialog6", ["kwinswitcher.knsrc"])
                }
            }
            SpinCard {
                title: i18n("Wait before showing it")
                enabled: switcher.listShown
                from: 0
                to: 5000
                stepSize: 10
                suffix: " ms"
                value: Number(switcher.get("DelayTime", 90))
                onChanged: v => switcher.set("DelayTime", v)
            }
        }
        SwitchCard {
            iconName: "window"
            title: i18n("Show the selected window")
            subtitle: i18n("Fade out the other windows")
            isOn: switcher.get("HighlightWindows", true) === true
            onSwitched: on => switcher.set("HighlightWindows", on)
        }
        ComboCard {
            iconName: "monitor"
            title: i18n("Show on")
            model: [
                { value: 0, text: i18n("The active screen") },
                { value: 1, text: i18n("The primary screen") }
            ]
            value: Number(switcher.get("ShowScreenMode", 0))
            onActivated: v => switcher.set("ShowScreenMode", v)
        }

        SectionLabel { text: i18n("Which windows") }
        ComboCard {
            iconName: "virtual-desktops"
            title: i18n("Desktops")
            model: [
                { value: 0, text: i18n("All desktops") },
                { value: 1, text: i18n("Current desktop") },
                { value: 2, text: i18n("All other desktops") }
            ]
            value: Number(switcher.get("DesktopMode", 1))
            onActivated: v => switcher.set("DesktopMode", v)
        }
        ComboCard {
            iconName: "activities"
            title: i18n("Activities")
            model: [
                { value: 0, text: i18n("All activities") },
                { value: 1, text: i18n("Current activity") },
                { value: 2, text: i18n("All other activities") }
            ]
            value: Number(switcher.get("ActivitiesMode", 1))
            onActivated: v => switcher.set("ActivitiesMode", v)
        }
        ComboCard {
            iconName: "monitor"
            title: i18n("Screens")
            model: [
                { value: 0, text: i18n("All screens") },
                { value: 1, text: i18n("Current screen") },
                { value: 2, text: i18n("All other screens") }
            ]
            value: Number(switcher.get("MultiScreenMode", 0))
            onActivated: v => switcher.set("MultiScreenMode", v)
        }
        ComboCard {
            iconName: "window-minimize"
            title: i18n("Minimised windows")
            model: [
                { value: 0, text: i18n("Visible and minimised") },
                { value: 1, text: i18n("Only visible windows") },
                { value: 2, text: i18n("Only minimised windows") }
            ]
            value: Number(switcher.get("MinimizedMode", 0))
            onActivated: v => switcher.set("MinimizedMode", v)
        }
        SwitchCard {
            iconName: "application-menu"
            title: i18n("Only one window per app")
            isOn: Number(switcher.get("ApplicationsMode", 0)) === 1
            onSwitched: on => switcher.set("ApplicationsMode", on ? 1 : 0)
        }
        SwitchCard {
            iconName: "user-desktop"
            title: i18n("Include “Peek at the desktop”")
            isOn: Number(switcher.get("ShowDesktopMode", 0)) === 1
            onSwitched: on => switcher.set("ShowDesktopMode", on ? 1 : 0)
        }

        SectionLabel { text: i18n("Order") }
        ComboCard {
            iconName: "view-sort"
            title: i18n("Sort windows by")
            model: [
                { value: 0, text: i18n("Recently used") },
                { value: 1, text: i18n("Stacking order") }
            ]
            value: Number(switcher.get("SwitchingMode", 0))
            onActivated: v => switcher.set("SwitchingMode", v)
        }
        SwitchCard {
            iconName: "window-minimize"
            title: i18n("Minimised windows last")
            isOn: Number(switcher.get("OrderMinimizedMode", 0)) === 1
            onSwitched: on => switcher.set("OrderMinimizedMode", on ? 1 : 0)
        }

        SectionLabel { text: i18n("Shortcuts") }
        Notice {
            visible: page.get("Windows", "FocusPolicy", "ClickToFocus") === "FocusUnderMouse" || page.get("Windows", "FocusPolicy", "ClickToFocus") === "FocusStrictlyUnderMouse"
            type: "warning"
            text: i18n("With the focus always on the window under the pointer, switching windows works only partly.")
        }
        Repeater {
            model: page.level === "" ? [] : page.switcherActions
            delegate: SettingCard {
                id: sc
                required property var modelData
                readonly property string actionName: modelData[0].replace(/^Walk Through Windows( of Current Application)?/, m => m + switcher.suffix)
                readonly property var entry: page.shortcuts.find(s => s.action === actionName) || null
                iconName: "input-keyboard"
                title: modelData[1]
                subtitle: entry && entry.keys.join() !== entry.defaults.join()
                          ? (entry.defaults.length > 0 ? i18n("Default: %1", entry.defaults.map(k => Sys.keyText(k)).join(", ")) : i18n("Default: none")) : ""
                chevron: false
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    KQuickControls.KeySequenceItem {
                        keySequence: sc.entry && sc.entry.keys.length > 0 ? sc.entry.keys[0] : ""
                        showCancelButton: true
                        modifierlessAllowed: false
                        checkForConflictsAgainst: KQuickControls.ShortcutType.GlobalShortcuts | KQuickControls.ShortcutType.StandardShortcuts
                        onKeySequenceModified: {
                            const rest = sc.entry ? sc.entry.keys.slice(1) : [];
                            Sys.setShortcut("kwin", sc.actionName, [Sys.keyPortable(keySequence)].concat(rest).filter(k => k !== ""));
                            Sys.touch();
                        }
                    }
                    QQC2.ToolButton {
                        visible: sc.entry !== null && sc.entry.keys.join() !== sc.entry.defaults.join()
                        icon.name: "edit-undo"
                        onClicked: { Sys.setShortcut("kwin", sc.actionName, sc.entry.defaults); Sys.touch(); }
                        QQC2.ToolTip.text: i18n("Back to default")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
    }

    FormDialog {
        id: renameDialog
        property string desktopId
        title: i18n("Rename desktop")
        acceptText: i18n("Rename")
        acceptIcon: "edit-rename"
        acceptEnabled: nameField.text.trim() !== ""
        onOpened: {
            const d = page.desktops.find(x => x[1] === desktopId);
            nameField.text = d ? d[2] : "";
            nameField.selectAll();
            nameField.forceActiveFocus();
        }
        QQC2.TextField {
            id: nameField
            Layout.fillWidth: true
            onAccepted: if (renameDialog.acceptEnabled) renameDialog.accept()
        }
        onAccepted: page.desktopCall("setDesktopName", [desktopId, nameField.text.trim()])
    }
}
