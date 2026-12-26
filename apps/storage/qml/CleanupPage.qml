/*
    The clean-up: every category with its size, an explanation and a safe
    choice. Nothing is removed before the person confirmed in a dialog
    that says what goes, how much, and whether it can be restored.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "cleanupPage"
    signal openPage(string name)
    readonly property alias confirm: confirm

    readonly property var cats: Storage.categories
    // what is chosen in all categories together (snapshots have their page)
    readonly property real chosen: cats.reduce((s, c) => s + (c.id === "snapshots" ? 0 : c.selectedSize), 0)

    function cardOf(id) {
        for (let i = 0; i < cards.count; ++i)
            if (cards.itemAt(i).category.id === id) return cards.itemAt(i);
        return null;
    }

    PageTitle {
        title: i18n("Clean up")
        subtitle: i18n("Choose what goes; you are asked before anything is removed")
        QQC2.Button {
            objectName: "rescanButton"
            text: i18n("Look again")
            icon.name: "view-refresh"
            onClicked: Storage.scanAll()
        }
    }

    Card {
        objectName: "summary"
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Kirigami.Icon {
                source: "edit-clear-all"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                QQC2.Label {
                    objectName: "chosenTotal"
                    text: i18n("%1 chosen", Storage.formatSize(page.chosen))
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    text: i18n("Clean each category with its button. What goes to the Trash can be restored from there.")
                    color: Style.subText
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }

    SectionLabel { text: i18n("Categories") }
    Repeater {
        id: cards
        model: page.cats
        delegate: CategoryCard {
            required property var modelData
            category: modelData
            onCleanRequested: c => confirm.ask(c)
            onOpenPage: p => page.openPage(p)
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    CleanConfirm { id: confirm; objectName: "confirm" }
}
