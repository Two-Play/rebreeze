/*
    ReBreeze Start Menu

    A launcher like the Windows 11 start menu: search on top (apps, settings,
    files and more through KRunner), a grid of pinned apps, recently used files
    ("Recommended"), an alphabetical list of all apps, and a footer with the
    user and the power options.

    All data comes from Plasma's own launcher models (org.kde.plasma.private.kicker),
    the same ones Kickoff uses: no compiling, no extra services.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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

    // Search: KRunner plugins, merged into one list sorted by relevance
    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        runners: [
            "krunner_services", "krunner_systemsettings", "krunner_sessions",
            "krunner_powerdevil", "calculator", "unitconverter",
            "baloosearch", "krunner_recentdocuments", "locations",
            "krunner_placesrunner", "krunner_shell", "krunner_bookmarksrunner",
            "krunner_webshortcuts", "krunner_kwin"
        ]
    }
    readonly property alias runnerModel: runnerModel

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
