/*
    The agenda: the coming events as a list, day by day, from the chosen
    day on. It is also where a search shows what it found (then over the
    last year and the next two).

    Up and Down go through the events, Enter edits, Space shows the
    details, Delete removes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

FocusScope {
    id: view
    objectName: "agendaView"

    required property var host
    readonly property bool searching: host.search !== ""
    readonly property string from: searching ? Dates.addDays(Dates.today, -365) : host.day
    readonly property int span: searching ? 365 * 3 : 90
    readonly property var groups: (Store.revision, Store.agenda(from, span, host.search))
    // days and events in one list: {header: day} or {occ: …}
    readonly property var rows: {
        const out = [];
        for (const g of groups) {
            out.push({ header: g.day });
            for (const e of g.events) out.push({ occ: e, day: g.day });
        }
        return out;
    }
    readonly property int eventCount: rows.filter(r => r.occ !== undefined).length
    readonly property alias list: list

    activeFocusOnTab: true

    QQC2.Label {
        objectName: "empty"
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 4
        visible: view.rows.length === 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: Style.subText
        text: view.searching ? i18n("Nothing found for “%1”.", view.host.search)
                             : i18n("No events in the three months from %1 on.", Dates.longDate(view.from))
    }

    ListView {
        id: list
        objectName: "agendaList"
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.rightMargin: Kirigami.Units.largeSpacing
        clip: true
        focus: true
        model: view.rows
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        currentIndex: -1
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        Accessible.role: Accessible.List
        Accessible.name: view.searching ? i18n("Search results") : i18n("Agenda")

        function step(by) {
            let i = currentIndex;
            for (;;) {
                i += by;
                if (i < 0 || i >= count) return;
                if (view.rows[i].occ !== undefined) break;
            }
            currentIndex = i;
            positionViewAtIndex(i, ListView.Contain);
        }
        Keys.onPressed: event => {
            const row = currentIndex >= 0 && currentIndex < count ? view.rows[currentIndex] : null;
            if (event.key === Qt.Key_Down) step(1);
            else if (event.key === Qt.Key_Up) step(-1);
            else if (!row || row.occ === undefined) return;
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) view.host.editEvent(row.occ);
            else if (event.key === Qt.Key_Space) view.host.showDetails(row.occ, list.currentItem);
            else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) view.host.deleteEvent(row.occ);
            else return;
            event.accepted = true;
        }
        onActiveFocusChanged: if (activeFocus && currentIndex < 0) step(1)

        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool isHeader: modelData.header !== undefined
            readonly property var occ: modelData.occ
            readonly property bool current: ListView.isCurrentItem && list.activeFocus
            objectName: isHeader ? "agendaDay-" + modelData.header : "agendaEvent-" + occ.uid
            width: list.width - Kirigami.Units.largeSpacing
            height: isHeader ? Kirigami.Units.gridUnit * 2.4 : Kirigami.Units.gridUnit * 2.7

            Accessible.role: isHeader ? Accessible.Heading : Accessible.ListItem
            Accessible.name: isHeader ? Dates.longDate(modelData.header)
                                      : i18nc("%1: title of an event, %2: its time", "%1, %2", occ.title, occ.timeText)

            // a day
            RowLayout {
                visible: row.isHeader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Kirigami.Units.smallSpacing
                anchors.leftMargin: Kirigami.Units.smallSpacing
                QQC2.Label {
                    text: row.isHeader ? Dates.longDate(row.modelData.header) : ""
                    font.weight: Font.DemiBold
                    color: row.isHeader && row.modelData.header === Dates.today ? Style.accent : Style.text
                    elide: Text.ElideRight
                }
                QQC2.Label {
                    visible: row.isHeader && row.modelData.header === Dates.today
                    text: i18n("Today")
                    color: Style.accent
                    font: Kirigami.Theme.smallFont
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Style.separator
                }
            }

            // an event
            Rectangle {
                visible: !row.isHeader
                anchors.fill: parent
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                radius: Style.radius
                color: !row.isHeader && view.host.selectedKey === row.occ.key ? Style.selected
                     : rowArea.containsMouse ? Style.cardHover : Style.card
                border.width: row.current ? 2 : 1
                border.color: row.current ? Style.accent : Style.cardBorder
                Rectangle {
                    x: Kirigami.Units.smallSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: parent.height - Kirigami.Units.smallSpacing * 2
                    radius: 2
                    color: row.isHeader ? "transparent" : row.occ.color
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing
                    QQC2.Label {
                        objectName: "when"
                        text: row.isHeader ? "" : row.occ.timeText
                        color: Style.subText
                        font.features: { "tnum": 1 }
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                        elide: Text.ElideRight
                    }
                    QQC2.Label {
                        objectName: "title"
                        textFormat: Text.PlainText
                        text: row.isHeader ? "" : row.occ.title
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Kirigami.Icon {
                        visible: !row.isHeader && row.occ.repeating
                        source: "media-playlist-repeat"
                        isMask: true
                        color: Style.subText
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: Kirigami.Units.iconSizes.small
                    }
                    QQC2.Label {
                        visible: text !== "" && row.width > Kirigami.Units.gridUnit * 30
                        textFormat: Text.PlainText
                        text: row.isHeader ? "" : row.occ.location
                        color: Style.subText
                        elide: Text.ElideRight
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 12
                    }
                }
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: e => {
                        list.forceActiveFocus();
                        list.currentIndex = row.index;
                        if (e.button === Qt.RightButton) view.host.eventMenu(row.occ, row, e.x, e.y);
                        else view.host.showDetails(row.occ, row);
                    }
                    onDoubleClicked: view.host.editEvent(row.occ)
                }
            }
        }
    }
}
