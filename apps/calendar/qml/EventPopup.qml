/*
    The details of one event, beside it: title, when, how it repeats,
    where, which calendar, the notes. Edit and Delete for events that can
    be changed.

    Everything here comes from files and other programs: titles and
    places are plain text; in the notes only addresses that start with
    http, https or mailto become links.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

QQC2.Popup {
    id: popup
    objectName: "eventPopup"

    property var occ: null
    // the event's full data (Store.event), for the repetition
    property var details: ({})
    signal edit(var occ)
    signal remove(var occ)

    readonly property string calendarName: {
        if (!occ) return "";
        for (const c of Store.calendars) if (c.id === occ.calendarId) return c.name;
        return "";
    }
    readonly property bool changeable: occ && !occ.readOnly && !occ.holiday

    function show(o, item) {
        occ = o;
        details = o.holiday ? ({}) : Store.event(o.calendarId, o.uid, o.recurrenceId);
        // beside the event, inside the window
        const overlay = QQC2.Overlay.overlay;
        const p = item.mapToItem(overlay, 0, 0);
        let px = p.x + item.width + Kirigami.Units.smallSpacing;
        if (px + width > overlay.width - Kirigami.Units.largeSpacing) px = p.x - width - Kirigami.Units.smallSpacing;
        if (px < Kirigami.Units.largeSpacing) px = Math.max(Kirigami.Units.largeSpacing, (overlay.width - width) / 2);
        x = px;
        y = Math.max(Kirigami.Units.largeSpacing, Math.min(overlay.height - implicitHeight - Kirigami.Units.largeSpacing, p.y));
        open();
    }

    parent: QQC2.Overlay.overlay
    width: Math.min(Kirigami.Units.gridUnit * 20, parent ? parent.width - Kirigami.Units.gridUnit * 2 : Kirigami.Units.gridUnit * 20)
    padding: Kirigami.Units.largeSpacing * 1.5
    focus: true
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside
    background: Rectangle {
        radius: Style.radiusLarge
        color: Style.raisedSolid
        border.color: Style.cardBorder
    }
    onOpened: (changeable ? editButton : closeButton).forceActiveFocus()

    component Line: RowLayout {
        property string icon
        property alias text: lineText.text
        property alias label: lineText
        visible: text !== ""
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Kirigami.Icon {
            source: parent.icon
            isMask: true
            color: Style.subText
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: Kirigami.Units.iconSizes.small
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 2
        }
        QQC2.Label {
            id: lineText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Rectangle {
                width: Kirigami.Units.gridUnit * 0.7
                height: width
                radius: width / 2
                color: popup.occ ? popup.occ.color : "transparent"
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: Kirigami.Units.smallSpacing
            }
            QQC2.Label {
                objectName: "popupTitle"
                textFormat: Text.PlainText
                text: popup.occ ? popup.occ.title : ""
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        Line {
            objectName: "popupWhen"
            icon: "clock-symbolic"
            text: !popup.occ ? "" : popup.occ.allDay
                  ? (popup.occ.startDay === popup.occ.endDay ? Dates.longDate(popup.occ.startDay)
                                                           : i18nc("from day – to day", "%1 – %2", Dates.longDate(popup.occ.startDay), Dates.longDate(popup.occ.endDay)))
                  : popup.occ.startDay === popup.occ.endDay || popup.occ.endMinute === 0
                    ? i18nc("%1: a date, %2: from – to", "%1, %2", Dates.longDate(popup.occ.startDay), popup.occ.timeText)
                    : i18nc("date and time – date and time", "%1, %2 – %3, %4", Dates.mediumDate(popup.occ.startDay), Dates.timeText(popup.occ.startMinute),
                            Dates.mediumDate(popup.occ.endDay), Dates.timeText(popup.occ.endMinute))
        }
        Line {
            objectName: "popupRepeat"
            icon: "media-playlist-repeat"
            text: popup.occ && popup.occ.repeating && popup.details.repeat ? Store.repeatText(popup.details.repeat) : ""
        }
        Line {
            objectName: "popupZone"
            icon: "globe"
            text: popup.details.zone ? i18nc("%1: a time zone such as America/New_York", "Planned in the time zone %1", popup.details.zone) : ""
        }
        Line {
            objectName: "popupPlace"
            icon: "mark-location"
            text: popup.occ ? popup.occ.location : ""
        }
        Line {
            icon: "appointment-reminder"
            text: !popup.occ || popup.occ.reminder < 0 ? ""
                  : popup.occ.reminder === 0 ? i18n("Reminder at the start")
                  : popup.occ.reminder % 1440 === 0 ? i18np("Reminder 1 day before", "Reminder %1 days before", popup.occ.reminder / 1440)
                  : popup.occ.reminder % 60 === 0 ? i18np("Reminder 1 hour before", "Reminder %1 hours before", popup.occ.reminder / 60)
                  : i18np("Reminder 1 minute before", "Reminder %1 minutes before", popup.occ.reminder)
        }
        Line {
            icon: "view-calendar"
            text: popup.calendarName
        }
        // the notes: escaped by Store.linkify, with links for http, https and mailto
        QQC2.ScrollView {
            visible: popup.occ && popup.occ.notes !== ""
            Layout.fillWidth: true
            Layout.maximumHeight: Kirigami.Units.gridUnit * 9
            QQC2.Label {
                objectName: "popupNotes"
                width: popup.availableWidth
                textFormat: Text.StyledText
                text: popup.occ ? Store.linkify(popup.occ.notes) : ""
                wrapMode: Text.Wrap
                linkColor: Style.accent
                onLinkActivated: link => System.openLink(link)
                HoverHandler { cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                id: editButton
                objectName: "popupEdit"
                visible: popup.changeable
                text: i18n("Edit")
                icon.name: "document-edit"
                onClicked: {
                    popup.close();
                    popup.edit(popup.occ);
                }
            }
            QQC2.Button {
                objectName: "popupDelete"
                visible: popup.changeable
                text: i18n("Delete")
                icon.name: "edit-delete"
                onClicked: {
                    popup.close();
                    popup.remove(popup.occ);
                }
            }
            QQC2.Label {
                visible: popup.occ && !popup.changeable
                text: popup.occ && popup.occ.holiday ? i18n("A holiday") : i18n("This calendar cannot be changed here.")
                color: Style.subText
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            Item { Layout.fillWidth: true }
            QQC2.Button {
                id: closeButton
                text: i18n("Close")
                onClicked: popup.close()
            }
        }
    }
}
