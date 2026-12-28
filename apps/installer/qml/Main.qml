/*
    The setup assistant: the steps on the left as a list,
    the page on the content surface on the right with Back and Next below
    it. The choices live here; the pages only show and change them, and
    plan() turns them into the scripts to run.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 56
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 40
    minimumHeight: Kirigami.Units.gridUnit * 28
    visible: true
    title: i18n("ReBreeze Setup")
    color: Style.windowBackground
    WindowGlass { window: win }

    // ---- the choices ---------------------------------------------------------
    readonly property var system: Installer.system
    // "install" (also: change, update) or "remove"
    property string mode: "install"
    property string accent: "Eisblau"
    property bool light: false
    property string sound: "glas"
    property bool replacePanels: false
    property bool taskbar: true
    property bool startMenu: true
    property bool quickSettings: true
    property bool iconsFluent: false
    // ids of the apps that should be there afterwards
    property var apps: []
    property bool defaultApps: true
    property bool filePicker: false
    // remove mode: also the apps
    property bool removeApps: true

    readonly property var accents: [
        { id: "Eisblau", name: i18nc("accent colour", "Ice blue") },
        { id: "Platin", name: i18nc("accent colour", "Platinum") },
        { id: "Petrol", name: i18nc("accent colour", "Petrol") },
        { id: "Bernstein", name: i18nc("accent colour", "Amber") }
    ]
    readonly property var appCatalog: [
        { id: "settings", name: i18n("Settings"), icon: "preferences-system",
          about: i18n("Clearly laid out, every KDE module on its own page") },
        { id: "files", name: i18n("Files"), icon: "system-file-manager",
          about: i18n("File manager with tabs, breadcrumbs, previews and a details pane") },
        { id: "taskmanager", name: i18n("Task Manager"), icon: "utilities-system-monitor",
          about: i18n("Processes grouped by app, live graphs, Ctrl+Shift+Esc") },
        { id: "store", name: i18n("Store"), icon: "plasmadiscover",
          about: i18n("Fedora packages and Flatpaks, updates with a tray notifier") },
        { id: "terminal", name: i18n("Terminal"), icon: "utilities-terminal",
          about: i18n("Tabs, several shells, find and colour schemes") },
        { id: "mediaplayer", name: i18n("Media Player"), icon: "multimedia-player",
          about: i18n("Music and videos with a library, play queue and media controls") },
        { id: "imageviewer", name: i18n("Photos"), icon: "image-x-generic",
          about: i18n("Pictures with film strip, zoom, slide show and camera details") },
        { id: "notifications", name: i18n("Notifications"), icon: "preferences-desktop-notification",
          about: i18n("Notification popups as toasts at the bottom right, in place of Plasma's") },
        { id: "clock", name: i18n("Clock"), icon: "preferences-system-time",
          about: i18n("Alarms, timers, a stopwatch, a world clock and focus sessions") },
        { id: "calendar", name: i18n("Calendar"), icon: "view-calendar",
          about: i18n("Events in a month, week, day and agenda view, with reminders") },
        { id: "calculator", name: i18n("Calculator"), icon: "accessories-calculator",
          about: i18n("Calculate, convert units and count days between dates") },
        { id: "editor", name: i18n("Editor"), icon: "accessories-text-editor",
          about: i18n("Edit text and code with tabs, highlighting and find in files") },
        { id: "modelviewer", name: i18n("3D Viewer"), icon: "shape-cuboid",
          about: i18n("Look at 3D models, turn them around and play their animations") },
        { id: "widgetstyle", name: i18n("Dialog style"), icon: "preferences-desktop-theme-applications",
          about: i18n("KDE dialogs with wider margins, a footer band and an accent button") },
        { id: "polkitagent", name: i18n("Password prompt"), icon: "dialog-password",
          about: i18n("The administrator password prompt as a ReBreeze dialog") }
    ]
    // not offered for install, but taken away with the rest
    readonly property var removeOnly: [{ id: "gallery", name: i18n("UI Gallery") }]
    // the apps that become the default for their files
    readonly property var defaultCapable: ["imageviewer", "mediaplayer", "files", "terminal"]

    function appInfo(id) { return appCatalog.find(a => a.id === id); }
    function hasApp(id) { return apps.indexOf(id) >= 0; }
    function setApp(id, on) {
        const list = apps.filter(a => a !== id);
        if (on) list.push(id);
        apps = appCatalog.map(a => a.id).filter(a => list.indexOf(a) >= 0);
    }
    function installedApp(id) { return (system.programs || []).indexOf(id) >= 0; }

    // fills the choices in from what is on the system now (once)
    property bool prefilled: false
    function prefill() {
        // not before the first look at the system is through
        if (prefilled || Installer.detecting || Object.keys(system).length === 0) return;
        prefilled = true;
        accent = system.accent || "Eisblau";
        light = !!system.light;
        sound = system.sound || "glas";
        iconsFluent = !!system.iconsFluent;
        // the ReBreeze widgets where KDE's are now (or already ours)
        taskbar = system.taskbar !== "none";
        startMenu = system.startMenu !== "none";
        quickSettings = system.quickSettings !== "none";
        // apps: update what is there; the first time the three most used
        const installed = system.programs || [];
        apps = installed.length > 0 ? installed.slice()
             : system.toolbox ? ["settings", "files", "taskmanager"] : [];
    }
    Connections {
        target: Installer
        function onDetected() { win.prefill(); }
    }
    Component.onCompleted: prefill()

    // ---- what will run ------------------------------------------------------
    function plan() {
        const steps = [];
        const add = (id, title, command) => steps.push({ id: id, title: title, command: command });
        if (mode === "remove") {
            if (removeApps) {
                for (const a of appCatalog.concat(removeOnly)) {
                    if (installedApp(a.id)) add("app-" + a.id, i18n("Remove %1", a.name), [a.id + ".sh", "uninstall"]);
                }
            }
            add("uninstall", i18n("Remove the theme and restore the earlier settings"), ["uninstall.sh"]);
            return steps;
        }
        const theme = ["install.sh", "--accent", accent];
        if (light) theme.push("--light");
        theme.push("--sound", sound);
        if (replacePanels) theme.push("--layout", "--yes");
        add("theme", i18n("Colours, window style, sounds and effects"), theme);
        if (iconsFluent) add("icons", i18n("ReBreeze Fluent icons"), ["icons.sh", "install"]);
        // the default panel of --layout has KDE's widgets: swap them as well
        const swap = (on, now, id, title, enable, disable) => {
            if (on && (now !== "rebreeze" || replacePanels) && (now !== "none" || replacePanels))
                add(id, title, enable);
            else if (!on && now === "rebreeze" && !replacePanels)
                add(id, title, disable);
        };
        swap(taskbar, system.taskbar, "taskbar", taskbar ? i18n("Animated taskbar") : i18n("KDE taskbar"),
             ["taskbar.sh", "enable"], ["taskbar.sh", "disable"]);
        swap(startMenu, system.startMenu, "startmenu", startMenu ? i18n("Start menu") : i18n("KDE launcher"),
             ["startmenu.sh", "enable"], ["startmenu.sh", "disable"]);
        swap(quickSettings, system.quickSettings, "tray", quickSettings ? i18n("Quick settings in the tray") : i18n("KDE tray"),
             ["tray.sh", "quick"], ["tray.sh", "reset"]);
        if (system.toolbox) {
            for (const a of appCatalog) {
                if (hasApp(a.id))
                    add("app-" + a.id, installedApp(a.id) ? i18n("Update %1", a.name) : i18n("Install %1", a.name), [a.id + ".sh", "install"]);
                else if (installedApp(a.id))
                    add("app-" + a.id, i18n("Remove %1", a.name), [a.id + ".sh", "uninstall"]);
            }
            if (hasApp("files") && filePicker)
                add("picker", i18n("Files as the open and save dialog"), ["files.sh", "picker", "on"]);
            const defaults = defaultCapable.filter(a => hasApp(a));
            if (defaultApps && defaults.length > 0)
                add("defaults", i18n("Default apps"), ["tools/default-apps.sh"].concat(defaults));
        }
        return steps;
    }

    // ---- pages ----------------------------------------------------------------
    readonly property var pages: mode === "remove"
        ? [
            { id: "welcome", name: i18n("Welcome"), icon: "go-home" },
            { id: "summary", name: i18n("Summary"), icon: "view-list-details" },
            { id: "progress", name: i18n("Removing"), icon: "edit-delete" }
        ] : [
            { id: "welcome", name: i18n("Welcome"), icon: "go-home" },
            { id: "look", name: i18n("Appearance"), icon: "preferences-desktop-color" },
            { id: "desktop", name: i18n("Desktop"), icon: "preferences-desktop" },
            { id: "apps", name: i18n("Apps"), icon: "applications-all" },
            { id: "summary", name: i18n("Summary"), icon: "view-list-details" },
            { id: "progress", name: i18n("Installing"), icon: "run-build" }
        ]
    property int pageIndex: 0
    // the furthest page reached: the rail lets one go back to any up to it
    property int reached: 0
    readonly property string page: pages[Math.min(pageIndex, pages.length - 1)].id
    readonly property bool started: Installer.running || Installer.finished
    // for tests
    readonly property alias pageItem: pageLoader.item
    readonly property alias nextButton: nextButton
    readonly property alias backButton: backButton

    readonly property bool canGoOn: {
        if (Installer.detecting || !prefilled) return false;
        if (page === "welcome") return mode === "remove" ? !!system.installed : !!system.klassy;
        return true;
    }
    function go(index) {
        if (started || index < 0 || index >= pages.length) return;
        pageIndex = index;
        reached = Math.max(reached, index);
    }
    function next() {
        if (!canGoOn) return;
        if (page === "summary") {
            Installer.run(plan());
            pageIndex = pages.length - 1;
            reached = pageIndex;
            return;
        }
        go(pageIndex + 1);
    }
    onModeChanged: reached = pageIndex

    // a script must not be cut off halfway: the window stays while one runs
    onClosing: close => {
        if (Installer.running) {
            close.accepted = false;
            stillRunning.visible = true;
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        StepRail {
            Layout.fillWidth: false
            Layout.preferredWidth: Style.sidebarWidth
            Layout.fillHeight: true
            pages: win.pages
            current: win.pageIndex
            reached: win.reached
            locked: win.started
            onPageClicked: index => win.go(index)
        }

        ContentSurface {
            Layout.topMargin: Kirigami.Units.smallSpacing

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                Loader {
                    id: pageLoader
                    objectName: "pageLoader"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    source: {
                        switch (win.page) {
                        case "look": return "LookPage.qml";
                        case "desktop": return "DesktopPage.qml";
                        case "apps": return "AppsPage.qml";
                        case "summary": return "SummaryPage.qml";
                        case "progress": return "ProgressPage.qml";
                        default: return "WelcomePage.qml";
                        }
                    }
                    transform: Translate { id: shift }
                    ParallelAnimation {
                        id: enter
                        NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                        NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    }
                    onLoaded: {
                        shift.y = Kirigami.Units.gridUnit;
                        enter.restart();
                    }
                }

                Notice {
                    id: stillRunning
                    objectName: "stillRunning"
                    visible: false
                    type: "warning"
                    text: i18n("Setup is still working. Please wait until the current step is done – you can cancel the steps after it.")
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.largeSpacing
                    Layout.bottomMargin: 0
                    Connections {
                        target: Installer
                        function onRunningChanged() { if (!Installer.running) stillRunning.visible = false; }
                    }
                }

                // ---- Back / Next ----------------------------------------------
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: footer.implicitHeight + Kirigami.Units.largeSpacing * 2
                    visible: !win.started
                    color: Style.alpha(Style.text, Style.dark ? 0.03 : 0.025)
                    Rectangle { width: parent.width; height: 1; color: Style.separator }

                    RowLayout {
                        id: footer
                        anchors.fill: parent
                        anchors.leftMargin: Kirigami.Units.gridUnit * 1.5
                        anchors.rightMargin: Kirigami.Units.gridUnit * 1.5
                        spacing: Kirigami.Units.smallSpacing

                        QQC2.Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: Style.subText
                            text: Installer.dryRun ? i18n("Dry run: nothing is changed, the commands are only shown.")
                                : i18n("Step %1 of %2", win.pageIndex + 1, win.pages.length - 1)
                        }
                        QQC2.Button {
                            id: backButton
                            objectName: "backButton"
                            text: i18n("Back")
                            icon.name: "go-previous"
                            visible: win.pageIndex > 0
                            onClicked: win.go(win.pageIndex - 1)
                        }
                        AccentButton {
                            id: nextButton
                            objectName: "nextButton"
                            enabled: win.canGoOn
                            text: win.page !== "summary" ? i18n("Next")
                                : win.mode === "remove" ? i18n("Remove") : i18n("Install")
                            icon.name: win.page !== "summary" ? "go-next"
                                : win.mode === "remove" ? "edit-delete" : "run-install"
                            onClicked: win.next()
                        }
                    }
                }
            }
        }
    }
}
