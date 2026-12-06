/*
    A drop-down card bound to one text key of a KWin config file (kwinrc
    by default): shows the current value (KWin compares these names
    without case, so the card does too), writes the choice and lets KWin
    re-read its configuration.

    KwinChoiceCard { group: "MouseBindings"; key: "CommandAll1"; fallback: "Move"; model: [...] }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ComboCard {
    id: card
    property string file: "kwinrc"
    property string group
    property string key
    property string fallback
    // called after writing (default: KWin re-reads its configuration)
    property var afterWrite: function() {
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }

    readonly property string current: {
        Sys.revision;
        const v = String(Sys.read(file, group, key, fallback)).toLowerCase();
        const hit = model.find(m => String(m.value).toLowerCase() === v);
        return hit ? hit.value : fallback;
    }
    value: current
    comboWidth: Kirigami.Units.gridUnit * 15
    onActivated: v => {
        Sys.write(file, group, key, v);
        afterWrite();
    }
}
