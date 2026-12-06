/*
    Dialog to pick an installed app (pages "Keyboard shortcuts" and
    "Activities"): a search field over all apps. picked(app) with
    {id: "org.kde.dolphin.desktop", name, icon}.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

FormDialog {
    id: dialog
    signal picked(var app)
    property var chosen: null
    // desktop file ids to leave out (already in a list)
    property var exclude: []
    property var apps: []

    title: i18n("Choose an app")
    acceptText: i18n("Choose")
    acceptEnabled: chosen !== null
    contentWidth: Kirigami.Units.gridUnit * 24
    onAboutToShow: {
        if (apps.length === 0) apps = DeskShortcuts.apps();
        chosen = null;
        search.text = "";
        search.forceActiveFocus();
    }
    onAccepted: if (chosen) picked(chosen)

    SearchField {
        id: search
        Layout.fillWidth: true
        placeholderText: i18n("Search for an app")
    }
    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 18
        ListView {
            clip: true
            model: {
                const q = search.text.trim().toLowerCase();
                return dialog.apps.filter(a => dialog.exclude.indexOf(a.id) < 0
                    && (q === "" || a.name.toLowerCase().indexOf(q) >= 0 || a.id.toLowerCase().indexOf(q) >= 0));
            }
            delegate: QQC2.ItemDelegate {
                required property var modelData
                width: ListView.view.width
                text: modelData.name
                icon.name: modelData.icon || "application-x-executable"
                highlighted: dialog.chosen !== null && dialog.chosen.id === modelData.id
                onClicked: dialog.chosen = modelData
                onDoubleClicked: { dialog.chosen = modelData; dialog.accept(); }
            }
        }
    }
}
