/*
    One kind of default app (browser, picture viewer, …) on the "Default
    apps" page: a list of the apps that can do it plus "Other app…". The
    choice goes to every type of the kind the app opens, like in KDE's
    "Default Applications" module; when it does not say it opens all of
    them, a note offers to use it for all anyway.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    // kind: {title, icon, main: MIME type deciding the list, mimes: all
    // types of the kind, family: "image/" etc. (all types of that family
    // the app opens are included), terminal: true for the terminal}
    required property var kind
    property var picker: null
    spacing: 4
    Layout.fillWidth: true

    readonly property var apps: {
        AppsMime.revision;
        const list = AppsMime.appsSupporting(kind.main || "", !!kind.terminal);
        // an app chosen with "Other app…" stays in the list
        if (current !== "" && !list.some(a => a.id === current)) list.push(AppsMime.app(current));
        return list;
    }
    readonly property string current: {
        AppsMime.revision;
        return kind.terminal ? AppsMime.defaultTerminal() : AppsMime.defaultFor(kind.main);
    }
    // types of the kind that still open with another app
    readonly property var notUsed: {
        AppsMime.revision;
        if (kind.terminal || current === "") return [];
        return (kind.mimes || []).filter(m => AppsMime.defaultFor(m) !== current);
    }
    readonly property alias card: card

    function choose(id) {
        if (kind.terminal) {
            AppsMime.setDefaultTerminal(id);
            return;
        }
        // the types the app opens, and all of them for a kind that has
        // just one or two (mailto, geo)
        let mimes = (kind.mimes || []).filter(m => AppsMime.unsupported(id, [m]).length === 0);
        if (kind.family) mimes = mimes.concat(AppsMime.supportedOf(id, kind.family).filter(m => mimes.indexOf(m) < 0));
        if (mimes.indexOf(kind.main) < 0) mimes.unshift(kind.main);
        AppsMime.setDefault(mimes, id);
    }

    SettingCard {
        id: card
        iconName: root.kind.icon
        title: root.kind.title
        subtitle: root.apps.length === 0 ? i18n("No app installed") : ""
        chevron: false
        Layout.fillWidth: true
        QQC2.ComboBox {
            id: combo
            wheelEnabled: false
            width: Kirigami.Units.gridUnit * 14
            model: root.apps.concat([{ id: "", name: i18n("Other app…"), icon: "application-x-executable" }])
            textRole: "name"
            valueRole: "id"
            currentIndex: root.apps.findIndex(a => a.id === root.current)
            displayText: currentIndex >= 0 ? currentText : i18n("Choose an app")
            delegate: QQC2.ItemDelegate {
                required property var modelData
                required property int index
                width: ListView.view ? ListView.view.width : implicitWidth
                text: modelData.name
                icon.name: modelData.icon || "application-x-executable"
                highlighted: combo.highlightedIndex === index
            }
            onActivated: index => {
                const id = root.apps[index] ? root.apps[index].id : "";
                if (id === "") {
                    currentIndex = Qt.binding(() => root.apps.findIndex(a => a.id === root.current));
                    if (root.picker) {
                        root.picker.target = root;
                        root.picker.open();
                    }
                } else {
                    root.choose(id);
                }
            }
            Accessible.name: root.kind.title
        }
    }
    Notice {
        visible: root.notUsed.length > 0
        type: "warning"
        text: i18n("These types still open with another app: %1", root.notUsed.slice(0, 6).join(", ") + (root.notUsed.length > 6 ? " …" : ""))
        actionText: i18n("Use it for all")
        onAction: AppsMime.setDefault(root.kind.mimes, root.current)
    }
}
