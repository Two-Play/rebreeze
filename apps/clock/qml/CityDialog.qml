/*
    Adding a place to the world clock: a search over the time zones (city,
    country or zone name) with the difference to the local time beside
    each result. Enter adds the first one.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "cityDialog"

    readonly property alias field: field
    readonly property alias results: results
    property var found: []

    title: i18n("Add city")
    acceptText: i18n("Add")
    acceptIcon: "list-add"
    acceptEnabled: results.currentIndex >= 0 && found.length > 0 && !found[results.currentIndex].added
    contentWidth: Kirigami.Units.gridUnit * 24

    function openSearch() {
        field.text = "";
        search();
        open();
        field.forceActiveFocus();
    }
    function search() {
        found = World.search(field.text, 60);
        results.currentIndex = found.length > 0 ? 0 : -1;
    }
    function addCurrent() {
        if (results.currentIndex < 0 || results.currentIndex >= found.length) return false;
        return World.add(found[results.currentIndex].zoneId);
    }
    onAccepted: addCurrent()

    SearchField {
        id: field
        objectName: "citySearch"
        placeholderText: i18n("City, country or time zone")
        Layout.fillWidth: true
        onTextChanged: dialog.search()
        Keys.onDownPressed: results.incrementCurrentIndex()
        Keys.onUpPressed: results.decrementCurrentIndex()
        onAccepted: if (dialog.acceptEnabled) dialog.accept()
    }

    ListView {
        id: results
        objectName: "cityResults"
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 14
        clip: true
        model: dialog.found
        highlightMoveDuration: 0
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        delegate: QQC2.ItemDelegate {
            id: row
            required property var modelData
            required property int index
            width: ListView.view.width
            highlighted: ListView.isCurrentItem
            enabled: !modelData.added
            onClicked: results.currentIndex = index
            onDoubleClicked: if (dialog.acceptEnabled) dialog.accept()
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: row.modelData.city
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: row.modelData.country !== "" ? row.modelData.country + " · " + row.modelData.zoneId : row.modelData.zoneId
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                QQC2.Label {
                    text: row.modelData.added ? i18nc("a city already in the world clock", "Added") : row.modelData.offsetText
                    color: Style.subText
                }
            }
        }
        QQC2.Label {
            anchors.centerIn: parent
            visible: dialog.found.length === 0
            text: i18n("No place found")
            color: Style.subText
        }
    }
}
