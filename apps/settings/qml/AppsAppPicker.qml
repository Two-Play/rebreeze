/*
    Dialog to pick any installed app (the "Other app…" choice of the
    default apps and the "Add app" of file types and autostart): a search
    field over all apps with a window. picked(id) with the desktop file
    id; pickedPath(path) with the full desktop file path.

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
    signal picked(string id)
    property string chosen: ""
    // apps to leave out (already in a list)
    property var exclude: []
    property var apps: []

    title: i18n("Choose an app")
    acceptText: i18n("Choose")
    acceptEnabled: chosen !== ""
    contentWidth: Kirigami.Units.gridUnit * 24
    onAboutToShow: {
        apps = AppsMime.allApps();
        chosen = "";
        search.text = "";
        search.forceActiveFocus();
    }
    onAccepted: if (chosen !== "") picked(chosen)

    QQC2.TextField {
        id: search
        Layout.fillWidth: true
        placeholderText: i18n("Search for an app")
        Accessible.name: placeholderText
    }
    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 18
        ListView {
            id: list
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
                highlighted: dialog.chosen === modelData.id
                onClicked: dialog.chosen = modelData.id
                onDoubleClicked: { dialog.chosen = modelData.id; dialog.accept(); }
            }
        }
    }
}
