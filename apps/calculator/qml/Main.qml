/*
    The calculator window, laid out like the Windows 11 calculator: ☰ and
    the name of the mode on top, the page below (a calculator mode, the
    date calculation, a converter or the settings) and, in a wide window,
    history and memory beside it. The window is see-through with Mica
    when the shared setting is on (WindowGlass).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui
// as Native: its names must never hide the ones of ReBreeze.Ui
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 21
    height: Kirigami.Units.gridUnit * 32
    minimumWidth: Kirigami.Units.gridUnit * 15
    minimumHeight: Kirigami.Units.gridUnit * 24
    visible: true
    title: i18n("Calculator")

    // with the own title bar the app draws the frame (client side), as in
    // the Files app; set once at the start, then only by the switch below
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    Connections {
        target: Config
        function onChanged() {
            if (Config.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            win.visible = false;
            Qt.callLater(() => {
                Config.releaseWindow(win);
                win.ownFrame = Config.ownTitleBar;
                win.reframed++;
                if (wasMaximized) win.showMaximized();
                else win.showNormal();
                win.requestActivate();
                keyRoot.forceActiveFocus();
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

    // ---- pages --------------------------------------------------------------------
    // standard, scientific, programmer, date, settings or a converter
    property string page: "standard"
    readonly property bool calculatorPage: page === "standard" || page === "scientific" || page === "programmer"
    readonly property var category: Units.categories.find(c => c.id === page)
    readonly property bool converterPage: category !== undefined
    // history and memory beside the calculator, or over it on demand
    readonly property bool wide: width >= Kirigami.Units.gridUnit * 34
    property bool panelOpen: false
    readonly property alias nav: nav
    readonly property alias pageLoader: pageLoader
    readonly property alias dockedPanel: dockedPanel
    readonly property alias overlayPanel: overlayPanel
    readonly property alias keyRoot: keyRoot

    function openPage(p) {
        nav.close();
        panelOpen = false;
        if (p === "standard") Calc.mode = 0;
        else if (p === "scientific") Calc.mode = 1;
        else if (p === "programmer") Calc.mode = 2;
        page = p;
        Config.page = p;
        keyRoot.forceActiveFocus();
    }
    function pageTitle() {
        switch (page) {
        case "standard": return i18n("Standard");
        case "scientific": return i18n("Scientific");
        case "programmer": return i18n("Programmer");
        case "date": return i18n("Date calculation");
        case "settings": return i18n("Settings");
        }
        return category ? category.name : "";
    }
    function showPanel(tab) {
        if (wide) {
            dockedPanel.tab = tab;
            return;
        }
        overlayPanel.tab = tab;
        panelOpen = true;
    }

    // ---- keys ---------------------------------------------------------------------
    Shortcut { sequence: "Alt+1"; onActivated: win.openPage("standard") }
    Shortcut { sequence: "Alt+2"; onActivated: win.openPage("scientific") }
    Shortcut { sequence: "Alt+3"; onActivated: win.openPage("programmer") }
    Shortcut { sequence: "Alt+4"; onActivated: win.openPage("date") }
    Shortcut {
        sequence: "Ctrl+H"
        enabled: win.calculatorPage
        onActivated: {
            if (win.panelOpen) win.panelOpen = false;
            else win.showPanel("history");
        }
    }
    Shortcut { sequence: "Ctrl+Shift+D"; enabled: win.calculatorPage; onActivated: Calc.clearHistory() }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: win.close() }

    // ---- layout -------------------------------------------------------------------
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

        // everything typed ends here unless a field takes it
        FocusScope {
            id: keyRoot
            objectName: "keyRoot"
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape && (nav.opened || win.panelOpen)) {
                    nav.close();
                    win.panelOpen = false;
                    event.accepted = true;
                    return;
                }
                if (win.calculatorPage) event.accepted = Calc.key(event.key, event.modifiers, event.text);
                else if (win.converterPage && pageLoader.item) event.accepted = pageLoader.item.key(event);
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                TitleBar {
                    objectName: "titleBar"
                    visible: win.ownFrame
                    window: win
                    Layout.fillWidth: true
                }

                // ☰, the name of the page, history
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: win.ownFrame ? 0 : Kirigami.Units.smallSpacing
                    Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                    Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.ToolButton {
                        objectName: "menuButton"
                        icon.name: "application-menu"
                        display: QQC2.AbstractButton.IconOnly
                        text: i18n("Open navigation")
                        focusPolicy: Qt.NoFocus
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.2
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                        onClicked: nav.open()
                    }
                    QQC2.Label {
                        objectName: "pageTitle"
                        text: win.pageTitle()
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.5
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.ToolButton {
                        objectName: "historyButton"
                        visible: win.calculatorPage && !win.wide
                        icon.name: "view-history"
                        display: QQC2.AbstractButton.IconOnly
                        text: i18n("History (Ctrl+H)")
                        focusPolicy: Qt.NoFocus
                        checkable: true
                        checked: win.panelOpen
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.2
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                        onClicked: {
                            if (win.panelOpen) win.panelOpen = false;
                            else win.showPanel("history");
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    Loader {
                        id: pageLoader
                        objectName: "pageLoader"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        sourceComponent: win.calculatorPage ? calculatorComponent
                                       : win.page === "date" ? dateComponent
                                       : win.page === "settings" ? settingsComponent
                                       : win.converterPage ? converterComponent : calculatorComponent
                    }
                    SidePanel {
                        id: dockedPanel
                        objectName: "dockedPanel"
                        visible: win.calculatorPage && win.wide
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                        Layout.fillHeight: true
                    }
                }
            }

            // narrow window: history and memory over the keypad
            Item {
                anchors.fill: parent
                visible: win.panelOpen && !win.wide && win.calculatorPage
                z: 40
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, Style.dark ? 0.3 : 0.12)
                    MouseArea {
                        anchors.fill: parent
                        onClicked: win.panelOpen = false
                    }
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height * 0.66
                    color: Style.raisedSolid
                    border.color: Style.cardBorder
                    topLeftRadius: Style.radiusLarge
                    topRightRadius: Style.radiusLarge
                    MouseArea { anchors.fill: parent }
                    SidePanel {
                        id: overlayPanel
                        objectName: "overlayPanel"
                        anchors.fill: parent
                        onUsed: win.panelOpen = false
                    }
                }
            }

            NavPane {
                id: nav
                anchors.fill: parent
                anchors.topMargin: win.ownFrame ? Kirigami.Units.gridUnit * 2 : 0
                current: win.page
                onPicked: p => win.openPage(p)
                onOpenedChanged: if (!opened) keyRoot.forceActiveFocus()
            }
        }
    }

    Component {
        id: calculatorComponent
        CalculatorPage {
            panelDocked: win.wide
            onMemoryListRequested: win.showPanel("memory")
        }
    }
    Component {
        id: dateComponent
        DatePage {}
    }
    Component {
        id: converterComponent
        ConverterPage {
            category: win.page
        }
    }
    Component {
        id: settingsComponent
        SettingsPage {}
    }

    // ---- own frame: resizing at the edges and a thin outline ------------------------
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
        const p = Config.page;
        page = p === "standard" || p === "scientific" || p === "programmer" || p === "date"
               || Units.categories.some(c => c.id === p) ? p : "standard";
        keyRoot.forceActiveFocus();
    }
}
