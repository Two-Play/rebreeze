/*
    The calendar window: the sidebar on the left (new event, a small
    month, the calendars, settings), beside it the tool bar and the view
    (month, week, day or agenda) on the rounded surface. See-through with
    Mica when the shared setting is on (WindowGlass); its own title bar
    when chosen. In a narrow window the sidebar lies over the view and
    the week shows three days.

    Everything the views do to events goes through here (newEvent,
    editEvent, deleteEvent, moveEvent): repeating events ask which part
    is meant, and every change can be undone from the bar at the bottom.

    The same process shows the reminders: the window may be closed, the
    background part (--background) keeps running. Without it, closing
    the window quits the calendar.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 68
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 24
    // the background part starts without a window
    visible: !System.startsHidden
    title: i18n("Calendar")

    // ---- frame ------------------------------------------------------------------------
    // with the own title bar the app draws the frame (client side), as in
    // the Files app; set once at the start, then only by the switch
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    Connections {
        target: Config
        function onChanged() {
            if (Config.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            const wasVisible = win.visible;
            win.visible = false;
            Qt.callLater(() => {
                Config.releaseWindow(win);
                win.ownFrame = Config.ownTitleBar;
                win.reframed++;
                if (!wasVisible) return;
                if (wasMaximized) win.showMaximized();
                else win.showNormal();
                win.requestActivate();
            });
        }
    }
    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    function toggleMaximized() {
        if (maximized) showNormal();
        else showMaximized();
    }
    readonly property int corners: ownFrame && !maximized ? Style.windowRadius : 0
    color: corners > 0 ? "transparent" : Style.windowBackground

    WindowGlass { id: glass; window: win; radius: win.corners }
    readonly property alias windowGlass: glass

    // closing: the background part stays, a plain window quits
    onClosing: close => {
        if (System.background) {
            close.accepted = false;
            win.hide();
        } else {
            Qt.quit();
        }
    }

    // ---- what is shown ----------------------------------------------------------------
    // the chosen day ("yyyy-MM-dd"); the views show the month, week or day around it
    property string day: Dates.today
    // month, week, day or agenda
    property string view: "month"
    // calendar or settings
    property string page: "calendar"
    property string search: ""
    // the event the mouse or keyboard is on (Store's key)
    property string selectedKey: ""
    readonly property bool narrow: width < Kirigami.Units.gridUnit * 46
    // in a narrow window the sidebar is opened on request and lies over the view
    property bool narrowSidebar: false
    readonly property bool sidebarShown: narrow ? narrowSidebar : Config.sidebar
    readonly property real sidebarWidth: Kirigami.Units.gridUnit * 16
    readonly property bool modalOpen: eventDialog.visible || scopeDialog.visible || calendarDialog.visible || messageDialog.visible
                                      || removeCalendarAsk.visible || importAsk.visible
    readonly property bool keysForViews: page === "calendar" && !modalOpen

    readonly property alias viewLoader: viewLoader
    readonly property alias sidebar: sidebar
    readonly property alias toolBar: toolBar
    readonly property alias eventDialog: eventDialog
    readonly property alias scopeDialog: scopeDialog
    readonly property alias calendarDialog: calendarDialog
    readonly property alias eventPopup: eventPopup
    readonly property alias undoBar: undoBar
    readonly property alias messageDialog: messageDialog
    readonly property alias importAsk: importAsk
    readonly property alias removeCalendarAsk: removeCalendarAsk
    readonly property alias eventMenuItem: eventMenuItem

    readonly property string heading: {
        if (search !== "") return i18n("Search results");
        if (view === "month") return Dates.monthTitle(day);
        if (view === "day") return Dates.longDate(day);
        if (view === "agenda") return i18nc("%1: a date", "From %1", Dates.mediumDate(day));
        const first = weekDays === 7 ? Dates.weekStart(day) : day;
        const range = Dates.weekTitle(first, Dates.addDays(first, weekDays - 1));
        return Config.weekNumbers && weekDays === 7 ? i18nc("%1: days of a week, %2: its number", "%1 · week %2", range, Dates.weekNumber(first)) : range;
    }
    // (ApplicationWindow has a title of its own: the views' is heading)
    readonly property int weekDays: viewLoader.width < Kirigami.Units.gridUnit * 30 ? 3 : 7

    function select(d) {
        if (Dates.valid(d)) day = d;
    }
    function goToday() { day = Dates.today; }
    // back or forward by what the view shows
    function go(by) {
        if (view === "month") day = Dates.addMonths(day, by);
        else if (view === "week") day = Dates.addDays(day, by * weekDays);
        else if (view === "day") day = Dates.addDays(day, by);
        else day = Dates.addMonths(day, by);
    }
    function setView(v) {
        if (["month", "week", "day", "agenda"].indexOf(v) < 0) return;
        view = v;
        Config.view = v;
        page = "calendar";
    }
    function openDay(d) {
        select(d);
        setView("day");
    }
    function openAgenda(d) {
        select(d);
        setView("agenda");
    }
    function openPage(p) {
        page = p === "settings" ? "settings" : "calendar";
        if (narrow) narrowSidebar = false;
    }
    function toggleSidebar() {
        if (narrow) narrowSidebar = !narrowSidebar;
        else Config.sidebar = !Config.sidebar;
    }
    function bringUp(d) {
        if (d) {
            select(d);
            page = "calendar";
        }
        System.activate(win);
    }
    function isoTime(dayIso, minute) {
        if (minute >= 24 * 60) return Dates.addDays(dayIso, 1) + "T00:00";
        const p = n => (n < 10 ? "0" : "") + n;
        return dayIso + "T" + p(Math.floor(minute / 60)) + ":" + p(minute % 60);
    }

    // ---- events -----------------------------------------------------------------------
    // startMinute: -1 all day, -2 a sensible time (the next full hour today,
    // else two hours into the day); endMinute < 0: the usual length
    function newEvent(d, startMinute, endMinute) {
        if (Store.writableCalendar() === "") {
            say(i18n("No calendar to write to"), i18n("Add a calendar first: the + beside “Calendars”."));
            return;
        }
        if (startMinute === -2)
            startMinute = d === Dates.today ? Math.min(23 * 60, (Math.floor(Dates.nowMinute / 60) + 1) * 60) : Math.min(22, Config.dayStartsAt + 2) * 60;
        eventPopup.close();
        eventDialog.openWith(Store.blank(d, startMinute, endMinute));
    }
    function showDetails(occ, item) {
        selectedKey = occ.key;
        eventPopup.show(occ, item);
    }
    function editEvent(occ) {
        selectedKey = occ.key;
        if (occ.readOnly || occ.holiday) return;
        eventPopup.close();
        const data = Store.event(occ.calendarId, occ.uid, occ.recurrenceId);
        if (data.uid === undefined) return;
        eventDialog.openWith(data);
    }
    function changed(result) {
        if (result === "" || result === false) say(i18n("That did not work"), Store.lastError());
        else undoBar.show();
    }
    function saveEvent(data) {
        if (!data.isNew && data.repeating && data.recurrenceId !== "")
            scopeDialog.ask("change", scope => changed(Store.save(data, scope)));
        else
            changed(Store.save(data, "all"));
    }
    function deleteEvent(occ) {
        if (occ.readOnly || occ.holiday) return;
        eventPopup.close();
        if (occ.repeating && occ.recurrenceId !== "")
            scopeDialog.ask("delete", scope => changed(Store.remove(occ.calendarId, occ.uid, occ.recurrenceId, scope)));
        else
            changed(Store.remove(occ.calendarId, occ.uid, occ.recurrenceId, "all"));
    }
    // new start and end as "yyyy-MM-ddTHH:mm"
    function moveEvent(occ, start, end) {
        if (occ.readOnly || occ.holiday) return;
        eventPopup.close();
        if (occ.repeating && occ.recurrenceId !== "")
            scopeDialog.ask("change", scope => changed(Store.move(occ.calendarId, occ.uid, occ.recurrenceId, start, end, scope)));
        else
            changed(Store.move(occ.calendarId, occ.uid, occ.recurrenceId, start, end, "all"));
    }
    function moveDays(occ, days) {
        if (days === 0) return;
        moveEvent(occ, isoTime(Dates.addDays(occ.startDay, days), occ.allDay ? 0 : occ.startMinute),
                  isoTime(Dates.addDays(occ.endDay, days), occ.allDay ? 0 : occ.endMinute));
    }
    function eventMenu(occ, item, x, y) {
        selectedKey = occ.key;
        eventMenuItem.occ = occ;
        eventMenuItem.anchor = item;
        const e = [{ id: "details", text: i18n("Details"), icon: "documentinfo" }];
        if (!occ.readOnly && !occ.holiday) {
            e.push({ id: "edit", text: i18n("Edit…"), icon: "document-edit" });
            e.push({ separator: true });
            e.push({ id: "delete", text: i18n("Delete"), icon: "edit-delete" });
        }
        eventMenuItem.popup(item, x, y, e);
    }
    Native.NativeMenu {
        id: eventMenuItem
        property var occ: null
        property Item anchor: null
        onTriggered: key => {
            if (!occ) return;
            if (key === "details" && anchor) win.showDetails(occ, anchor);
            else if (key === "edit") win.editEvent(occ);
            else if (key === "delete") win.deleteEvent(occ);
        }
    }

    function say(titleText, text) {
        messageDialog.title = titleText;
        messageDialog.text = text;
        messageDialog.open();
    }

    // ---- calendars: import, export, remove ----------------------------------------------
    function askImport(calendarId) {
        importFile.target = calendarId;
        importFile.open();
    }
    function importPath(path, calendarId) {
        if (calendarId !== "") Store.importFile(path, calendarId);
        else importAsk.openFor(path);
    }
    function askExport(cal) {
        exportFile.calendarId = cal.id;
        exportFile.currentFile = "file:///" + encodeURIComponent(cal.name) + ".ics";
        exportFile.open();
    }
    function askRemoveCalendar(cal) {
        removeCalendarAsk.cal = cal;
        removeCalendarAsk.open();
    }
    Connections {
        target: Store
        function onImported(calendarId, count, error) {
            if (error !== "") win.say(i18n("The calendar could not be read"), error);
            else undoBar.say(i18np("1 event read.", "%1 events read.", count));
        }
    }

    // a second start of the calendar: this window, on that day, with those files
    Connections {
        target: Instance
        function onActivateRequested(d, files) {
            win.bringUp(d);
            for (const f of files) win.importPath(f, "");
        }
    }
    // "Open" on a reminder
    Connections {
        target: System
        function onOpenRequested(d) {
            win.bringUp(d);
            win.setView("day");
        }
    }

    // ---- keys -------------------------------------------------------------------------
    Shortcut { sequence: "T"; enabled: win.keysForViews; onActivated: win.goToday() }
    Shortcut { sequence: "1"; enabled: win.keysForViews; onActivated: win.setView("month") }
    Shortcut { sequence: "2"; enabled: win.keysForViews; onActivated: win.setView("week") }
    Shortcut { sequence: "3"; enabled: win.keysForViews; onActivated: win.setView("day") }
    Shortcut { sequence: "4"; enabled: win.keysForViews; onActivated: win.setView("agenda") }
    Shortcut { sequence: "PgUp"; enabled: win.keysForViews; onActivated: win.go(-1) }
    Shortcut { sequence: "PgDown"; enabled: win.keysForViews; onActivated: win.go(1) }
    Shortcut { sequences: [StandardKey.New]; enabled: !win.modalOpen; onActivated: { win.page = "calendar"; win.newEvent(win.day, -2, -1); } }
    Shortcut { sequences: [StandardKey.Find]; enabled: !win.modalOpen; onActivated: { win.page = "calendar"; toolBar.searchField.forceActiveFocus(); toolBar.searchField.selectAll(); } }
    Shortcut { sequences: [StandardKey.Undo]; enabled: !win.modalOpen && Store.canUndo; onActivated: { Store.undo(); undoBar.say(i18n("Undone.")); } }
    Shortcut { sequence: "F9"; enabled: !win.modalOpen; onActivated: win.toggleSidebar() }
    Shortcut { sequence: "F5"; enabled: !win.modalOpen; onActivated: Store.reload() }
    Shortcut { sequences: [StandardKey.Preferences]; enabled: !win.modalOpen; onActivated: win.openPage("settings") }
    Shortcut { sequences: [StandardKey.Close]; onActivated: win.close() }
    // the background part keeps showing reminders: it only closes the window
    Shortcut { sequences: [StandardKey.Quit]; onActivated: System.background ? win.close() : Qt.quit() }

    // ---- layout -----------------------------------------------------------------------
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: win.corners
        visible: false
        layer.enabled: win.corners > 0
    }
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: win.corners > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            TitleBar {
                objectName: "titleBar"
                visible: win.ownFrame
                window: win
                iconSource: "view-calendar"
                Layout.fillWidth: true
            }
            Item { implicitHeight: Kirigami.Units.smallSpacing; visible: !win.ownFrame }

            Item {
                id: area
                Layout.fillWidth: true
                Layout.fillHeight: true

                // the views, rounded towards the window
                ContentSurface {
                    id: surface
                    anchors.fill: parent
                    anchors.leftMargin: win.narrow || !win.sidebarShown ? 0 : win.sidebarWidth
                    // only the corner towards the sidebar shows rounded
                    anchors.rightMargin: -radius
                    anchors.bottomMargin: -radius
                    Behavior on anchors.leftMargin { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0
                        visible: win.page === "calendar"

                        ToolBar {
                            id: toolBar
                            objectName: "toolBar"
                            host: win
                            Layout.fillWidth: true
                            Layout.margins: Kirigami.Units.largeSpacing
                            Layout.bottomMargin: Kirigami.Units.smallSpacing
                        }
                        // a calendar that could not be read: said here, not only in the sidebar
                        Repeater {
                            model: Store.calendars.filter(c => c.error !== "")
                            Notice {
                                required property var modelData
                                objectName: "calendarProblem"
                                Layout.fillWidth: true
                                Layout.leftMargin: Kirigami.Units.largeSpacing
                                Layout.rightMargin: Kirigami.Units.largeSpacing
                                Layout.bottomMargin: Kirigami.Units.smallSpacing
                                type: "warning"
                                title: i18nc("%1: name of a calendar", "“%1” could not be read", modelData.name)
                                text: i18nc("%1: what is wrong", "%1 The file is left as it is.", modelData.error)
                            }
                        }
                        Loader {
                            id: viewLoader
                            objectName: "viewLoader"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: Kirigami.Units.smallSpacing
                            Layout.rightMargin: Kirigami.Units.smallSpacing
                            Layout.bottomMargin: Kirigami.Units.smallSpacing
                            clip: true
                            // a search shows what it found as a list, whatever the view
                            readonly property string shown: win.search !== "" ? "agenda" : win.view
                            sourceComponent: shown === "week" ? weekView : shown === "day" ? dayView : shown === "agenda" ? agendaView : monthView
                            onLoaded: if (win.page === "calendar" && !win.modalOpen && !toolBar.searchField.activeFocus) item.forceActiveFocus()
                        }
                    }
                    Loader {
                        id: settingsLoader
                        objectName: "settingsLoader"
                        anchors.fill: parent
                        active: win.page === "settings"
                        visible: active
                        sourceComponent: SettingsPage { host: win }
                    }
                }

                // a narrow window: the sidebar lies over the view; a click beside it closes it
                MouseArea {
                    anchors.fill: parent
                    visible: win.narrow && win.narrowSidebar
                    onClicked: win.narrowSidebar = false
                    Rectangle { anchors.fill: parent; color: Style.alpha("black", 0.3) }
                }
                Rectangle {
                    visible: win.narrow && win.sidebarShown
                    width: win.sidebarWidth
                    height: parent.height
                    color: Style.window
                    border.color: Style.cardBorder
                }
                Sidebar {
                    id: sidebar
                    objectName: "sidebar"
                    host: win
                    visible: win.sidebarShown
                    width: win.sidebarWidth
                    height: parent.height
                }
            }
        }

        // ---- "Event deleted · Undo" -----------------------------------------------------
        Rectangle {
            id: undoBar
            objectName: "undoBar"
            property string message: ""
            property bool offerUndo: true
            function show() {
                message = Store.undoText;
                offerUndo = true;
                hide.restart();
                visible = Store.canUndo;
            }
            function say(text) {
                message = text;
                offerUndo = false;
                hide.restart();
                visible = true;
            }
            visible: false
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Kirigami.Units.gridUnit
            width: Math.min(row.implicitWidth + Kirigami.Units.largeSpacing * 4, parent.width - Kirigami.Units.gridUnit * 2)
            height: row.implicitHeight + Kirigami.Units.largeSpacing
            radius: Style.radiusLarge
            color: Style.raisedSolid
            border.color: Style.cardBorder
            z: 50
            Accessible.role: Accessible.AlertMessage
            Accessible.name: message
            Timer { id: hide; interval: 8000; onTriggered: undoBar.visible = false }
            RowLayout {
                id: row
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.largeSpacing * 3
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    objectName: "undoText"
                    text: undoBar.message
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Button {
                    objectName: "undoButton"
                    visible: undoBar.offerUndo
                    text: i18n("Undo")
                    icon.name: "edit-undo"
                    onClicked: {
                        Store.undo();
                        undoBar.say(i18n("Undone."));
                    }
                }
            }
        }
    }

    Component { id: monthView; MonthView { host: win } }
    Component { id: weekView; WeekView { host: win; count: win.weekDays } }
    Component { id: dayView; WeekView { host: win; count: 1; objectName: "dayView" } }
    Component { id: agendaView; AgendaView { host: win } }

    // ---- dialogs ----------------------------------------------------------------------
    EventPopup {
        id: eventPopup
        onEdit: occ => win.editEvent(occ)
        onRemove: occ => win.deleteEvent(occ)
        onClosed: if (viewLoader.item && !win.modalOpen) viewLoader.item.forceActiveFocus()
    }
    EventDialog {
        id: eventDialog
        room: win.width
        onSaveRequested: data => win.saveEvent(data)
        onDeleteRequested: data => win.deleteEvent(data)
    }
    ScopeDialog { id: scopeDialog }
    CalendarDialog {
        id: calendarDialog
        onRemoveRequested: id => {
            for (const c of Store.calendars) if (c.id === id) win.askRemoveCalendar(c);
        }
    }
    ConfirmDialog {
        id: messageDialog
        objectName: "messageDialog"
        cancelVisible: false
    }
    ConfirmDialog {
        id: removeCalendarAsk
        objectName: "removeCalendarAsk"
        property var cal: ({ id: "", name: "", count: 0, subscription: false })
        title: cal.subscription ? i18nc("%1: name of a calendar", "Stop following “%1”?", cal.name) : i18nc("%1: name of a calendar", "Remove “%1”?", cal.name)
        text: cal.subscription ? i18n("Its events are no longer shown. The calendar at its address is not touched.")
                               : i18np("The calendar and its event are deleted from this computer.", "The calendar and its %1 events are deleted from this computer.", cal.count)
        acceptText: cal.subscription ? i18n("Stop following") : i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (Store.removeCalendar(cal.id)) undoBar.show()
    }
    // where a file's events go
    FormDialog {
        id: importAsk
        objectName: "importAsk"
        property string path: ""
        property var queue: []
        property string target: ""
        readonly property var choices: [{ id: "", name: i18n("A new calendar") }].concat(Store.calendars.filter(c => !c.readOnly))
        function openFor(p) {
            if (visible) { queue.push(p); return; }
            path = p;
            target = "";
            open();
        }
        title: i18n("Import events")
        acceptText: i18n("Import")
        acceptIcon: "document-import"
        onAccepted: Store.importFile(path, target)
        onClosed: if (queue.length > 0) Qt.callLater(() => openFor(queue.shift()))
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: i18nc("%1: a file", "The events of “%1” go into:", importAsk.path.split("/").pop())
        }
        QQC2.ComboBox {
            objectName: "importTarget"
            Layout.fillWidth: true
            Accessible.name: i18n("Calendar to import into")
            model: importAsk.choices
            textRole: "name"
            valueRole: "id"
            currentIndex: Math.max(0, importAsk.choices.findIndex(c => c.id === importAsk.target))
            onActivated: importAsk.target = currentValue
        }
    }
    Dialogs.FileDialog {
        id: importFile
        property string target: ""
        title: i18n("Import a calendar file")
        nameFilters: [i18n("Calendar files (*.ics *.ical *.ifb *.vcs)"), i18n("All files (*)")]
        onAccepted: win.importPath(Store.localPath(selectedFile), target)
    }
    Dialogs.FileDialog {
        id: exportFile
        property string calendarId: ""
        title: i18n("Export the calendar")
        fileMode: Dialogs.FileDialog.SaveFile
        defaultSuffix: "ics"
        nameFilters: [i18n("Calendar files (*.ics)")]
        onAccepted: {
            if (Store.exportCalendar(calendarId, Store.localPath(selectedFile))) undoBar.say(i18n("Calendar exported."));
            else win.say(i18n("That did not work"), i18n("The file could not be written."));
        }
    }

    // ---- own frame: resizing at the edges and a thin outline ----------------------------
    Repeater {
        model: win.ownFrame && !win.maximized ? [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.TopEdge | Qt.LeftEdge, c: Qt.SizeFDiagCursor }, { e: Qt.BottomEdge | Qt.RightEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.TopEdge | Qt.RightEdge, c: Qt.SizeBDiagCursor }, { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }] : []
        delegate: MouseArea {
            required property var modelData
            readonly property int edge: modelData.e
            readonly property int grip: 5
            readonly property int corner: 14
            z: 100
            x: (edge & Qt.RightEdge) ? win.width - (edge & (Qt.TopEdge | Qt.BottomEdge) ? corner : grip) : 0
            y: (edge & Qt.BottomEdge) ? win.height - (edge & (Qt.LeftEdge | Qt.RightEdge) ? corner : grip) : 0
            width: (edge & (Qt.LeftEdge | Qt.RightEdge)) ? ((edge & (Qt.TopEdge | Qt.BottomEdge)) ? corner : grip) : win.width
            height: (edge & (Qt.TopEdge | Qt.BottomEdge)) ? ((edge & (Qt.LeftEdge | Qt.RightEdge)) ? corner : grip) : win.height
            parent: win.contentItem
            cursorShape: modelData.c
            hoverEnabled: true
            onPressed: win.startSystemResize(edge)
        }
    }
    Rectangle {
        parent: win.contentItem
        anchors.fill: parent
        z: 99
        visible: win.ownFrame && !win.maximized
        color: "transparent"
        border.color: Style.separator
        radius: win.corners
    }

    Component.onCompleted: {
        ownFrame = Config.ownTitleBar;
        view = Config.view;
        if (startDay !== "") select(startDay);
        for (const f of startFiles) importPath(f, "");
    }
}
