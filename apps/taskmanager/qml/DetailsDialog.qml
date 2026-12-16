/*
    The details of a process, all from /proc: who started it and how, its
    state and priority, what it uses, where it belongs. A group shows a
    choice of its processes at the top. Fields that may not be read
    (another user's process) say "Not available". The values refresh while
    the dialog is open.

        details.show(key, name)   a group ("app:…") or one process ("pid:…")
        details.showPid(pid)      one process (the parent link)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

FormDialog {
    id: dialog
    objectName: "detailsDialog"

    property var model: System.processes
    // the processes to choose from (a group), [{ pid, name }]
    property var processes: []
    property int pid: 0
    property var info: ({})
    property bool showEnvironment: false
    property string environmentText: ""
    readonly property string na: i18n("Not available")

    function show(key, name) {
        processes = model.processesOf(key);
        pid = processes.length > 0 ? processes[0].pid : 0;
        title = i18n("Details of “%1”", name);
        reload();
        open();
    }
    function showPid(p) {
        processes = [];
        pid = p;
        reload();
        title = i18n("Details of “%1”", info.name || String(p));
        if (!opened) open();
    }
    function reload() {
        info = pid > 0 ? model.details(pid) : ({ gone: true });
        if (showEnvironment) environmentText = model.environment(pid);
    }
    // the value of a field by id ("" when not available)
    function value(id) {
        for (const s of (info.sections || []))
            for (const r of s.rows)
                if (r.id === id) return r.available ? r.value : "";
        return "";
    }
    // everything as text, for the clipboard
    function detailsText() {
        let out = [i18nc("process name and id", "%1 (PID %2)", info.name || "", pid)];
        for (const s of (info.sections || [])) {
            out.push("", s.title);
            for (const r of s.rows) out.push(i18nc("label: value", "%1: %2", r.label, r.available ? r.value : na));
        }
        return out.join("\n");
    }

    contentWidth: Kirigami.Units.gridUnit * 30
    acceptText: i18n("Close")
    acceptIcon: "dialog-close"
    cancelVisible: false
    onClosed: {
        showEnvironment = false;
        environmentText = "";
    }

    Timer {
        interval: 2000
        repeat: true
        running: dialog.opened
        onTriggered: dialog.reload()
    }

    // a group: which of its processes
    RowLayout {
        visible: dialog.processes.length > 1
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        QQC2.Label {
            text: i18np("%1 process:", "%1 processes:", dialog.processes.length)
            color: Style.subText
        }
        QQC2.ComboBox {
            id: chooser
            objectName: "processChooser"
            Layout.fillWidth: true
            model: dialog.processes.map(p => i18nc("process name and id", "%1 (PID %2)", p.name, p.pid))
            currentIndex: Math.max(0, dialog.processes.findIndex(p => p.pid === dialog.pid))
            onActivated: index => {
                dialog.pid = dialog.processes[index].pid;
                dialog.reload();
            }
        }
    }

    QQC2.Label {
        visible: dialog.info.gone === true
        text: i18n("The process has already ended.")
        color: Style.subText
    }

    QQC2.ScrollView {
        id: scroll
        objectName: "detailsScroll"
        visible: dialog.info.gone !== true
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(content.implicitHeight, Kirigami.Units.gridUnit * 24)
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
            id: content
            width: scroll.availableWidth
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: dialog.info.sections || []
                delegate: ColumnLayout {
                    id: section
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0
                    SectionLabel {
                        text: section.modelData.title
                        Layout.topMargin: Kirigami.Units.smallSpacing
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: rows.implicitHeight + Kirigami.Units.smallSpacing * 2
                        radius: Style.radius
                        color: Style.card
                        border.color: Style.cardBorder
                        GridLayout {
                            id: rows
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing
                            anchors.leftMargin: Kirigami.Units.largeSpacing
                            anchors.rightMargin: Kirigami.Units.largeSpacing
                            columns: 2
                            columnSpacing: Kirigami.Units.largeSpacing * 2
                            rowSpacing: Kirigami.Units.smallSpacing
                            Repeater {
                                model: section.modelData.rows
                                delegate: QQC2.Label {
                                    required property var modelData
                                    text: modelData.label
                                    color: Style.subText
                                    // the same width in every section, so the values line up
                                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                                    Layout.maximumWidth: Kirigami.Units.gridUnit * 10
                                    wrapMode: Text.WordWrap
                                    Layout.row: index
                                    Layout.column: 0
                                    Layout.alignment: Qt.AlignTop
                                    required property int index
                                }
                            }
                            Repeater {
                                model: section.modelData.rows
                                delegate: Item {
                                    id: cell
                                    required property var modelData
                                    required property int index
                                    readonly property bool link: modelData.id === "ppid" && dialog.info.ppid > 0
                                    objectName: "detail-" + modelData.id
                                    // what the tests read
                                    readonly property string shownText: modelData.available ? modelData.value : dialog.na
                                    Layout.row: index
                                    Layout.column: 1
                                    Layout.fillWidth: true
                                    implicitHeight: valueText.implicitHeight
                                    // selectable and copyable (the command line in full)
                                    TextEdit {
                                        id: valueText
                                        width: parent.width
                                        text: cell.shownText
                                        readOnly: true
                                        selectByMouse: true
                                        wrapMode: TextEdit.WrapAnywhere
                                        color: !cell.modelData.available ? Style.subText : cell.link ? Style.accent : Style.text
                                        selectionColor: Style.accent
                                        selectedTextColor: Style.accentText
                                        font.underline: cell.link && linkArea.containsMouse
                                    }
                                    MouseArea {
                                        id: linkArea
                                        anchors.fill: valueText
                                        visible: cell.link
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: dialog.showPid(dialog.info.ppid)
                                        QQC2.ToolTip.text: i18n("Show the details of the parent process")
                                        QQC2.ToolTip.visible: containsMouse
                                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // the environment: only on request (it may hold secrets)
            SectionLabel {
                text: i18n("Environment")
                Layout.topMargin: Kirigami.Units.smallSpacing
            }
            QQC2.Button {
                objectName: "showEnvironment"
                visible: !dialog.showEnvironment
                text: i18n("Show environment variables")
                icon.name: "view-visible"
                onClicked: {
                    dialog.showEnvironment = true;
                    dialog.environmentText = dialog.model.environment(dialog.pid);
                }
            }
            Rectangle {
                visible: dialog.showEnvironment
                Layout.fillWidth: true
                implicitHeight: envText.implicitHeight + Kirigami.Units.largeSpacing * 2
                radius: Style.radius
                color: Style.card
                border.color: Style.cardBorder
                TextEdit {
                    id: envText
                    objectName: "environmentText"
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    text: dialog.environmentText !== "" ? dialog.environmentText : dialog.na
                    color: dialog.environmentText !== "" ? Style.text : Style.subText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    selectionColor: Style.accent
                    selectedTextColor: Style.accentText
                    font.family: "monospace"
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
            }
        }
    }

    RowLayout {
        visible: dialog.info.gone !== true
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        QQC2.Button {
            objectName: "openLocation"
            text: i18n("Open file location")
            icon.name: "folder-open"
            enabled: (dialog.info.exe || "") !== ""
            onClicked: System.showInFolder(dialog.info.exe)
            QQC2.ToolTip.text: enabled ? dialog.info.exe : i18n("The program file of another user's process cannot be read")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        QQC2.Button {
            objectName: "copyDetails"
            text: i18n("Copy details")
            icon.name: "edit-copy"
            onClicked: System.copyText(dialog.detailsText())
        }
        Item { Layout.fillWidth: true }
    }
}
