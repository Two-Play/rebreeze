/*
    One clean-up category: its size and what is chosen in the header with
    the button that cleans (after asking), and opened: what it is, its
    options, and every item with a check box. Items that must stay are
    greyed with the reason.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ExpanderCard {
    id: card
    required property var category
    signal cleanRequested(var category)
    signal openPage(string name)

    property bool showAll: false
    readonly property int shownLimit: 40
    readonly property string st: category.state

    objectName: "category-" + category.id
    iconName: category.icon
    title: category.title
    subtitle: {
        switch (st) {
        case "scanning": return i18n("Measuring…");
        case "cleaning": return i18n("Cleaning up…");
        case "unavailable": return i18n("Nothing of this kind on this computer");
        case "needsAuth": return i18n("Can only be read with administrator rights");
        case "notScanned": return i18n("Not looked for yet");
        case "idle": return "";
        }
        if (category.action === "info") return category.items.length > 0 ? i18n("%1 on the disk", Storage.formatSize(category.size)) : "";
        if (category.items.length === 0) return i18n("Nothing to clean up");
        const total = category.sizeKnown ? Storage.formatSize(category.size) : i18n("size not known");
        return category.selectedCount > 0 ? i18n("%1 · %2 chosen", total, Storage.formatSize(category.selectedSize)) : i18n("%1 · nothing chosen", total);
    }

    control: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.BusyIndicator {
            visible: card.st === "scanning" || card.st === "cleaning"
            running: visible
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        }
        QQC2.Button {
            objectName: "openSnapshots"
            visible: card.category.id === "snapshots"
            text: i18n("Open")
            onClicked: card.openPage("snapshots")
        }
        QQC2.Button {
            objectName: "findButton"
            visible: card.category.id === "duplicates" && (card.st === "notScanned" || card.st === "ready")
            text: card.st === "notScanned" ? i18n("Find duplicates") : i18n("Look again")
            onClicked: Storage.findDuplicates()
        }
        QQC2.Button {
            objectName: "cleanButton"
            visible: card.category.action !== "info" && card.category.id !== "snapshots" && card.st !== "unavailable" && card.st !== "notScanned"
            enabled: card.st === "ready" && card.category.selectedCount > 0 && Storage.cleaning === ""
            text: card.category.actionText
            icon.name: card.category.action === "trash" ? "user-trash" : card.category.admin ? "security-high" : "edit-delete"
            onClicked: card.cleanRequested(card.category)
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.gridUnit
        Layout.rightMargin: Kirigami.Units.gridUnit
        Layout.topMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        QQC2.Label {
            text: card.category.explanation
            color: Style.subText
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        QQC2.Label {
            visible: card.category.admin
            text: i18n("Needs administrator rights: the system asks for the password.")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        QQC2.Label {
            visible: card.category.message !== ""
            text: card.category.message
            color: Style.negative
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        // the last clean-up's result
        QQC2.Label {
            objectName: "result"
            readonly property var r: card.category.lastResult
            visible: r.ok !== undefined
            text: r.ok === undefined ? "" : r.ok ? i18np("Done: %2 freed (%1 item)", "Done: %2 freed (%1 items)", r.count, Storage.formatSize(r.freed))
                                                 : (r.message !== "" ? r.message : i18n("Not everything could be removed."))
            color: r.ok ? Style.positive : Style.negative
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        // options (older than … days, keep …)
        Repeater {
            model: card.category.optionList
            delegate: RowLayout {
                required property var modelData
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                QQC2.Label {
                    text: modelData.label
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                QQC2.SpinBox {
                    objectName: "option-" + modelData.key
                    from: modelData.from
                    to: modelData.to
                    editable: true
                    value: Config.revision, Config.options(card.category.id)[modelData.key]
                    textFromValue: (v, locale) => Number(v).toLocaleString(locale, "f", 0) + modelData.suffix
                    valueFromText: (t, locale) => parseInt(t.replace(/[^0-9]/g, "")) || 0
                    onValueModified: {
                        Config.setOption(card.category.id, modelData.key, value);
                        rescan.restart();
                    }
                }
            }
        }
        Timer { id: rescan; interval: 700; onTriggered: Storage.scanCategory(card.category.id) }

        // duplicates: where to look
        DuplicateFolders {
            visible: card.category.id === "duplicates"
            Layout.fillWidth: true
        }

        RowLayout {
            visible: card.category.items.some(i => !i.kept)
            Layout.fillWidth: true
            QQC2.Label {
                text: i18np("%1 item", "%1 items", card.category.items.length)
                color: Style.subText
                Layout.fillWidth: true
            }
            QQC2.Button {
                objectName: "chooseAll"
                text: i18n("Choose all")
                flat: true
                onClicked: card.category.setAllChecked(true)
            }
            QQC2.Button {
                objectName: "chooseNone"
                text: i18n("Choose none")
                flat: true
                onClicked: card.category.setAllChecked(false)
            }
        }

        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            Repeater {
                model: card.showAll ? card.category.items : card.category.items.slice(0, card.shownLimit)
                delegate: ItemRow {
                    showPath: card.category.action === "trash" || card.category.id === "trash"
                    onToggled: on => card.category.setChecked(modelData.key, on)
                }
            }
        }
        QQC2.Button {
            visible: !card.showAll && card.category.items.length > card.shownLimit
            text: i18n("Show all %1", card.category.items.length)
            flat: true
            onClicked: card.showAll = true
        }
    }
}
