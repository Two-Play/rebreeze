/*
    Something with that name is at the original place now: keep both (the
    restored copy gets a new name with the backup's date) or replace it
    (what is there goes to the trash, so nothing is lost).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

FormDialog {
    id: dialog

    property var entry: null
    property string snapshot: ""
    property string mode: "keep"

    function ask(e, snap) {
        entry = e;
        snapshot = snap;
        mode = "keep";
        open();
    }

    title: entry ? i18n("Restore “%1”?", entry.name) : ""
    acceptText: i18n("Restore")
    acceptIcon: "document-revert"
    onAccepted: Timeline.restore(snapshot, entry.path, "", mode)

    QQC2.Label {
        text: entry && entry.dir ? i18n("A folder with this name is in %1 now.", Format.pretty(entry.path.substring(0, entry.path.lastIndexOf("/"))))
                                 : entry ? i18n("A file with this name is in %1 now.", Format.pretty(entry.path.substring(0, entry.path.lastIndexOf("/")))) : ""
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    QQC2.RadioButton {
        objectName: "keepBoth"
        text: i18n("Keep both: the restored copy gets the date in its name")
        checked: dialog.mode === "keep"
        onToggled: dialog.mode = "keep"
        Layout.fillWidth: true
    }
    QQC2.RadioButton {
        objectName: "replace"
        text: i18n("Replace: what is there now goes to the trash")
        checked: dialog.mode === "replace"
        onToggled: dialog.mode = "replace"
        Layout.fillWidth: true
    }
}
