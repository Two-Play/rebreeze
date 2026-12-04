/*
    Media control (MPRIS) for the tooltip: finds the player of an app.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.private.mpris as Mpris

Item {
    Mpris.Mpris2Model { id: mpris }

    // keys: identifiers of the app (lowercase, see Task.appKeys())
    function playerFor(launcherUrl, pid, keys) {
        if (!launcherUrl || launcherUrl.toString() === "") return null;
        const direct = mpris.playerForLauncherUrl(launcherUrl, pid || 0);
        if (direct) return direct;
        // Flatpaks & Co. often register under a different name (com.spotify.Client
        // vs. "spotify"): then match via desktop entry or name
        if (!keys || keys.length === 0) return null;
        const matches = v => {
            v = String(v || "").toLowerCase();
            return v !== "" && keys.some(k => k === v || k.endsWith("." + v) || k.split(".").indexOf(v) !== -1);
        };
        const saved = mpris.currentIndex;
        let found = null;
        for (let i = 0; i < mpris.rowCount() && !found; ++i) {
            mpris.currentIndex = i;
            const c = mpris.currentPlayer;
            if (c && (matches(c.desktopEntry) || matches(c.identity))) found = c;
        }
        mpris.currentIndex = saved;
        return found;
    }
}
