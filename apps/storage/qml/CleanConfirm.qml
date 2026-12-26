/*
    Asks before a category is cleaned: how many items and how much, the
    first few by name, and what happens to them (gone for good, to the
    Trash, or with the administrator password).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ConfirmDialog {
    id: dialog
    property var category: null
    property var items: []

    function ask(c) {
        category = c;
        items = c.selectedItems();
        open();
    }

    readonly property string action: category ? category.action : ""
    readonly property real size: items.reduce((s, i) => s + Math.max(0, i.size), 0)
    readonly property int manual: items.filter(i => i.manual === true).length

    title: !category ? "" : action === "trash" ? i18np("Move %1 item to the Trash?", "Move %1 items to the Trash?", items.length)
                                               : i18np("Delete %1 item?", "Delete %1 items?", items.length)
    text: {
        if (!category) return "";
        const amount = Storage.formatSize(size);
        let t;
        if (action === "trash") t = i18n("%1 from “%2” go to the Trash. You can restore them from there.", amount, category.title);
        else if (action === "admin") t = i18n("%1 from “%2” are removed for good. The system asks for the administrator password.", amount, category.title);
        else t = i18n("%1 from “%2” are removed for good. This cannot be undone.", amount, category.title);
        if (manual > 0) t += " " + i18np("This includes %1 snapshot made by hand.", "This includes %1 snapshots made by hand.", manual);
        return t;
    }
    acceptText: category ? category.actionText : ""
    acceptIcon: action === "trash" ? "user-trash" : "edit-delete"
    destructive: action !== "trash"

    QQC2.Label {
        objectName: "names"
        text: dialog.items.slice(0, 5).map(i => "• " + i.name).join("\n") + (dialog.items.length > 5 ? "\n" + i18n("… and %1 more", dialog.items.length - 5) : "")
        color: Style.subText
        elide: Text.ElideRight
        Layout.fillWidth: true
    }

    onAccepted: Storage.clean(category.id)
}
