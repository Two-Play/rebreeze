/*
    Above the views: show or hide the sidebar, Today, back and forward,
    what is shown (the month, the week, the day), the search, and the
    choice of view. In a narrow window the title and the search share
    less room and the views become a drop-down list.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

RowLayout {
    id: bar

    required property var host
    readonly property alias searchField: searchField
    // the tabs need their room: without it the views are a list to choose from
    readonly property bool compact: width < viewTabs.implicitWidth + Kirigami.Units.gridUnit * 26
    spacing: Kirigami.Units.smallSpacing

    readonly property var views: [{ value: "month", text: i18n("Month") }, { value: "week", text: i18n("Week") },
                                  { value: "day", text: i18n("Day") }, { value: "agenda", text: i18n("Agenda") }]

    BarButton {
        objectName: "toggleSidebar"
        icon.name: "sidebar-expand-left"
        text: bar.host.sidebarShown ? i18n("Hide the sidebar") : i18n("Show the sidebar")
        shortcut: "F9"
        checked: bar.host.sidebarShown
        onClicked: bar.host.toggleSidebar()
    }
    QQC2.Button {
        objectName: "today"
        text: i18n("Today")
        icon.name: "view-calendar-day"
        display: bar.width < Kirigami.Units.gridUnit * 30 ? QQC2.AbstractButton.IconOnly : QQC2.AbstractButton.TextOnly
        Accessible.name: text
        onClicked: bar.host.goToday()
        QQC2.ToolTip.text: i18nc("%1: a date, %2: a key", "%1 (%2)", Dates.longDate(Dates.today), "T")
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
    BarButton {
        objectName: "previous"
        icon.name: "go-previous"
        text: bar.host.view === "month" ? i18n("Previous month") : bar.host.view === "week" ? i18n("Previous week")
            : bar.host.view === "day" ? i18n("Previous day") : i18n("Earlier")
        shortcut: "PgUp"
        onClicked: bar.host.go(-1)
    }
    BarButton {
        objectName: "next"
        icon.name: "go-next"
        text: bar.host.view === "month" ? i18n("Next month") : bar.host.view === "week" ? i18n("Next week")
            : bar.host.view === "day" ? i18n("Next day") : i18n("Later")
        shortcut: "PgDown"
        onClicked: bar.host.go(1)
    }
    QQC2.Label {
        objectName: "title"
        text: bar.host.heading
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        // a long title gets smaller before it is cut off
        fontSizeMode: Text.HorizontalFit
        minimumPointSize: Kirigami.Theme.defaultFont.pointSize
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.minimumWidth: Kirigami.Units.gridUnit * 3
        Accessible.role: Accessible.Heading
    }
    SearchField {
        id: searchField
        objectName: "search"
        placeholderText: i18n("Search")
        Accessible.name: i18n("Search events")
        // more room while it is used
        Layout.preferredWidth: Kirigami.Units.gridUnit * (activeFocus || text !== "" ? 11 : 7)
        Layout.minimumWidth: Kirigami.Units.gridUnit * 4
        onTextChanged: bar.host.search = text.trim()
    }
    PillTabs {
        id: viewTabs
        objectName: "viewTabs"
        visible: !bar.compact
        model: bar.views
        value: bar.host.view
        onPicked: v => bar.host.setView(v)
    }
    QQC2.ComboBox {
        objectName: "viewBox"
        visible: bar.compact
        Accessible.name: i18n("View")
        model: bar.views
        textRole: "text"
        valueRole: "value"
        currentIndex: Math.max(0, bar.views.findIndex(v => v.value === bar.host.view))
        onActivated: bar.host.setView(currentValue)
        implicitWidth: Kirigami.Units.gridUnit * 6
    }
}
