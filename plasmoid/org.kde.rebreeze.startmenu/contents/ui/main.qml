/*
    ReBreeze Start Menu

    A start menu: search on top (apps, settings, files, calculations and
    more through KRunner, see SearchEngine.qml), a grid of pinned apps, recently used files
    ("Recommended"), an alphabetical list of all apps, and a footer with the
    user and the power options.

    All data comes from Plasma's own launcher models (org.kde.plasma.private.kicker),
    the same ones Kickoff uses: no compiling, no extra services.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.kicker as Kicker
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // ── models ────────────────────────────────────────────────────────────
    // Pinned apps. The list lives in the plasmoid configuration ("pinned");
    // the model resolves names and icons and drops apps that are gone.
    Kicker.SimpleFavoritesModel {
        id: pinnedModel
        Component.onCompleted: favorites = Plasmoid.configuration.pinned
        onFavoritesChanged: {
            if (String(favorites) !== String(Plasmoid.configuration.pinned))
                Plasmoid.configuration.pinned = favorites;
        }
    }
    Connections {
        target: Plasmoid.configuration
        function onPinnedChanged() {
            if (String(pinnedModel.favorites) !== String(Plasmoid.configuration.pinned))
                pinnedModel.favorites = Plasmoid.configuration.pinned;
        }
    }
    readonly property alias pinnedModel: pinnedModel

    // All applications, flat and sorted by name: the "All Applications"
    // entry of the launcher's root model (a plain AppsModel lists only the
    // categories at its top)
    Kicker.RootModel {
        id: rootModel
        appletInterface: root
        autoPopulate: false
        flat: true
        sorted: true
        showSeparators: false
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        onRefreshed: root.appsModel = modelForRow(0)
        Component.onCompleted: refresh()
    }
    property var appsModel: null
    // its other rows are the categories
    readonly property alias rootModel: rootModel

    // Recently used files (KActivities statistics)
    Kicker.RecentUsageModel {
        id: recentModel
        shownItems: Kicker.RecentUsageModel.OnlyDocs
        ordering: Kicker.RecentUsageModel.Recent
    }
    readonly property alias recentModel: recentModel

    // Search: KRunner plugins by kind and the pages of the ReBreeze
    // settings, ranked and grouped (SearchEngine.qml)
    SearchEngine {
        id: search
        ownSettings: ownSettingsApp.count > 0
        run: root.run
    }
    readonly property alias search: search
    // is the ReBreeze settings app installed? (the model drops apps that are not)
    Kicker.SimpleFavoritesModel {
        id: ownSettingsApp
        Component.onCompleted: favorites = ["org.kde.rebreeze.settings.desktop"]
    }

    // Lock, log out, switch user, sleep, hibernate, restart, shut down
    Kicker.SystemModel {
        id: systemModel
    }
    readonly property alias systemModel: systemModel

    Kicker.ProcessRunner {
        id: processRunner
    }
    function editApplications() {
        processRunner.runMenuEditor();
        root.expanded = false;
    }

    // ── starting things ─────────────────────────────────────────────────────
    P5Support.DataSource {
        id: launcher
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }
    // A shell command line. Text from outside (paths, names) goes in only
    // through shellQuote().
    function run(command) {
        launcher.connectSource(command);
    }
    function shellQuote(text) {
        return "'" + String(text).replace(/'/g, "'\\''") + "'";
    }
    function openUrl(url) {
        Qt.openUrlExternally(url);
    }
    // "file:///a/b%20c" → "/a/b c"; "" for anything that is not a local file
    function localPath(url) {
        const u = String(url || "");
        if (!u.startsWith("file://"))
            return "";
        try {
            return decodeURIComponent(u.substring(7));
        } catch (e) {
            return "";
        }
    }
    // the folder a local file is in, as a URL
    function folderOf(url) {
        const u = String(url || "");
        const cut = u.lastIndexOf("/");
        return u.startsWith("file:///") && cut > 7 ? u.substring(0, cut) : u.startsWith("file:///") ? "file:///" : "";
    }
    // An app with the rights of the administrator: its command line (the
    // first Exec line of its desktop file, without the %-fields) through
    // kdesu, which asks for the password; pkexec where kdesu is missing.
    function runAsAdministrator(desktopFile) {
        if (desktopFile === "")
            return false;
        run("f=" + shellQuote(desktopFile) + "; c=$(sed -n 's/^Exec=//p' \"$f\" | head -n 1 | sed 's/ *%[a-zA-Z]//g'); [ -n \"$c\" ] || exit 1; "
            + "if command -v kdesu >/dev/null 2>&1; then exec kdesu -c \"$c\"; "
            + "else exec pkexec env DISPLAY=\"$DISPLAY\" WAYLAND_DISPLAY=\"$WAYLAND_DISPLAY\" XDG_RUNTIME_DIR=\"$XDG_RUNTIME_DIR\" sh -c \"$c\"; fi");
        return true;
    }

    // ── pinning ────────────────────────────────────────────────────────────
    // Ids from the app and search models may carry an "applications:" prefix
    function appId(favoriteId) {
        const id = String(favoriteId || "");
        return id.startsWith("applications:") ? id.substring(13) : id;
    }
    function canPin(favoriteId) {
        return appId(favoriteId).endsWith(".desktop");
    }
    // the model keeps its ids as "applications:x.desktop" even when added
    // without the prefix: the entry of this app as the model has it
    function pinnedEntry(favoriteId) {
        const id = appId(favoriteId);
        return Array.from(pinnedModel.favorites).map(String).find(f => appId(f) === id);
    }
    function isPinned(favoriteId) {
        return canPin(favoriteId) && pinnedEntry(favoriteId) !== undefined;
    }
    function pin(favoriteId) {
        if (canPin(favoriteId) && !isPinned(favoriteId))
            pinnedModel.addFavorite(appId(favoriteId), -1);
    }
    function unpin(favoriteId) {
        const entry = pinnedEntry(favoriteId);
        if (entry !== undefined)
            pinnedModel.removeFavorite(entry);
    }

    // ── pinning to the task bar ────────────────────────────────────────────
    // The ReBreeze task bars in the same panel: their list of pinned apps
    // ("launchers") is the one KDE's task bar keeps too. KDE's own task
    // bars are served by the launcher model ("Pin to Task Manager" among
    // the actions of an app).
    property var taskBars: {
        const c = Plasmoid.containment;
        const applets = c && c.applets ? Array.from(c.applets) : [];
        return applets.filter(a => a && a.pluginName === "org.kde.rebreeze.tasks" && a.configuration);
    }
    function taskBarEntry(bar, favoriteId) {
        const id = appId(favoriteId);
        return Array.from(bar.configuration.launchers || []).map(String).find(l => appId(l.split("?")[0]) === id);
    }
    function isOnTaskBar(favoriteId) {
        return taskBars.length > 0 && taskBars.every(bar => taskBarEntry(bar, favoriteId) !== undefined);
    }
    function pinToTaskBar(favoriteId) {
        if (!canPin(favoriteId))
            return;
        taskBars.forEach(bar => {
            if (taskBarEntry(bar, favoriteId) === undefined)
                bar.configuration.launchers = Array.from(bar.configuration.launchers || []).map(String).concat(["applications:" + appId(favoriteId)]);
        });
        taskBarsChanged();
    }
    function unpinFromTaskBar(favoriteId) {
        taskBars.forEach(bar => {
            const entry = taskBarEntry(bar, favoriteId);
            if (entry !== undefined)
                bar.configuration.launchers = Array.from(bar.configuration.launchers || []).map(String).filter(l => l !== entry);
        });
        taskBarsChanged();
    }

    // ── colours ────────────────────────────────────────────────────────────
    // Accent: the selection colour of the colour scheme; a muted one (other
    // colour schemes) gets full saturation, as in the quick settings.
    readonly property bool vividSelection: {
        const s = Kirigami.Theme.highlightColor.hslSaturation;
        return s > 0.5 || s < 0.08;
    }
    readonly property color accent: {
        const c = Kirigami.Theme.highlightColor;
        return vividSelection ? c : Qt.hsla(c.hslHue, 0.9, Math.min(Math.max(c.hslLightness, 0.48), 0.56), 1);
    }
    readonly property color onAccent: vividSelection
        ? Kirigami.Theme.highlightedTextColor
        : (0.2126 * accent.r + 0.7152 * accent.g + 0.0722 * accent.b > 0.62 ? "#1b1b1d" : "white")
    readonly property bool darkTheme: Kirigami.Theme.textColor.hslLightness > 0.5
    // soft fills over the acrylic surface
    readonly property color hoverFill: Qt.alpha(Kirigami.Theme.textColor, 0.06)
    readonly property color pressFill: Qt.alpha(Kirigami.Theme.textColor, 0.10)
    readonly property color currentFill: Qt.alpha(Kirigami.Theme.textColor, 0.08)
    readonly property color hairline: Qt.alpha(Kirigami.Theme.textColor, 0.10)

    // ── applet ─────────────────────────────────────────────────────────────
    preferredRepresentation: compactRepresentation
    Plasmoid.icon: Plasmoid.configuration.icon || "start-here-kde-symbolic"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18n("Start")
    toolTipSubText: ""
    hideOnWindowDeactivate: true

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Edit Applications…")
            icon.name: "kmenuedit"
            onTriggered: root.editApplications()
        }
    ]

    compactRepresentation: StartButton {}
    fullRepresentation: StartMenu {}
}
