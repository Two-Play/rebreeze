/*
    What only the file manager needs on top of the shared Style: the height
    of the raised band, shown names, previews and the menu helpers.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QtObject {
    // colours, sizes and glass come from the shared Style (ReBreeze.Ui);
    // only what is the file manager's own lives here
    // the height of the bars in the raised band (tabs, address, commands)
    readonly property int barHeight: Math.round(Kirigami.Units.gridUnit * 1.9)

    // the shown name, without extension when those are switched off
    function displayName(name, isDir) {
        if (Files.showExtensions || isDir) return name;
        const n = Files.baseNameLength(name, false);
        return n > 0 ? name.substring(0, n) : name;
    }
    // image://thumb/… for a file that has a preview
    function thumb(url, modified) {
        const t = modified && modified.getTime ? modified.getTime() : 0;
        return "image://thumb/" + encodeURIComponent(url.toString()) + "@" + t;
    }
}
