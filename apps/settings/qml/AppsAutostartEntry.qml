/*
    One autostart entry on the "Autostart" page: switch, its properties
    (name, command, …), whether a script can run, and for entries started
    by systemd the state of the unit with start/stop and its log.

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
    property var entry: null
    property string kindText
    signal removed()
    spacing: 4
    Layout.fillWidth: true

    readonly property bool desktop: !!entry && (entry.kind === "app" || entry.kind === "login")
    readonly property string unitName: visible && desktop ? AppsAutostart.unitName(entry.file) : ""
    property int tick: 0
    readonly property var unit: { tick; AppsAutostart.revision; return unitName !== "" ? AppsAutostart.unit(unitName) : ({ exists: false }); }
    // the journal is read when the page opens and when the state changes,
    // not at every tick of the timer below (journalctl is a program call)
    property int logTick: 0
    readonly property string activeState: unit.activeState || ""
    onActiveStateChanged: logTick++
    onVisibleChanged: if (visible) logTick++
    readonly property string log: { logTick; unitName; return unitName !== "" && unit.exists ? AppsAutostart.logs(unitName, 60) : ""; }
    // the state changes by itself after start or stop
    Timer { interval: 2000; running: root.visible && root.unit.exists; repeat: true; onTriggered: root.tick++ }

    function stateText() {
        if (!unit.exists) return i18n("Not started yet: details follow after the next login");
        if (unit.activeState === "active") return unit.subState === "running" ? i18n("Running") : i18n("Done");
        if (unit.activeState === "failed") return i18n("Failed (%1)", unit.result);
        if (unit.activeState === "activating") return i18n("Starting");
        return i18n("Not running");
    }

    Card {
        RowLayout {
            spacing: Kirigami.Units.gridUnit
            Layout.fillWidth: true
            Kirigami.Icon {
                source: root.entry ? (root.entry.icon || "application-x-executable") : ""
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Kirigami.Heading {
                    text: root.entry ? root.entry.name : ""
                    level: 3
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: root.kindText + (root.entry && root.entry.comment ? "  ·  " + root.entry.comment : "")
                    color: Style.subText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }

    Notice {
        visible: !!root.entry && !root.entry.executable
        type: "warning"
        text: i18n("The file %1 must be executable to run.", root.entry ? root.entry.target : "")
        actionText: i18n("Make executable")
        onAction: AppsAutostart.makeExecutable(root.entry.target)
    }

    SwitchCard {
        visible: root.desktop
        iconName: "system-run"
        title: i18n("Start at login")
        isOn: !!root.entry && root.entry.enabled
        onSwitched: on => { if (root.entry) AppsAutostart.setEnabled(root.entry.path, on); }
    }
    SettingCard {
        visible: root.desktop
        iconName: "document-properties"
        title: i18n("Properties")
        subtitle: root.entry ? root.entry.exec : ""
        onClicked: props.open()
    }
    SettingCard {
        visible: !root.desktop
        iconName: "dialog-scripts"
        title: i18n("Script")
        subtitle: root.entry ? root.entry.target : ""
        chevron: false
    }

    // ---- systemd ---------------------------------------------------------
    SectionLabel { visible: root.desktop; text: i18n("Status") }
    SettingCard {
        visible: root.desktop
        iconName: root.unit.activeState === "failed" ? "dialog-error-symbolic" : "system-run"
        title: root.stateText()
        subtitle: root.unit.exists ? root.unitName + (root.unit.pid > 0 ? "  ·  " + i18n("Process %1", root.unit.pid) : "") : ""
        chevron: false
        QQC2.Button {
            visible: root.unit.exists
            text: root.unit.activeState === "active" ? i18n("Stop") : i18n("Start")
            icon.name: root.unit.activeState === "active" ? "media-playback-stop" : "media-playback-start"
            onClicked: AppsAutostart.startUnit(root.unitName, root.unit.activeState !== "active")
        }
    }
    Card {
        visible: root.desktop && root.unit.exists
        spacing: Kirigami.Units.smallSpacing
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label { text: i18n("Log since the last start of the computer"); font.weight: Font.DemiBold; Layout.fillWidth: true }
            QQC2.ToolButton {
                icon.name: "view-refresh"
                onClicked: root.tick++
                QQC2.ToolTip.text: i18n("Reload")
                QQC2.ToolTip.visible: hovered
                Accessible.name: QQC2.ToolTip.text
            }
        }
        QQC2.Label {
            visible: root.log.trim() === "" || root.log.indexOf("-- No entries --") >= 0
            text: i18n("No messages.")
            color: Style.subText
        }
        QQC2.ScrollView {
            visible: root.log.trim() !== "" && root.log.indexOf("-- No entries --") < 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(logText.implicitHeight + Kirigami.Units.smallSpacing, Kirigami.Units.gridUnit * 16)
            QQC2.TextArea {
                id: logText
                readOnly: true
                text: root.log
                font.family: "monospace"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                wrapMode: TextEdit.Wrap
                background: null
            }
        }
    }

    SectionLabel { text: i18n("Remove") }
    SettingCard {
        iconName: "edit-delete"
        title: i18n("Remove from autostart")
        chevron: false
        subtitle: root.desktop ? i18n("The app itself stays installed") : i18n("The script itself is kept")
        onClicked: {
            if (!root.entry) return;
            const path = root.entry.path;
            root.ask(i18n("Remove from autostart?"), root.desktop ? i18n("The app itself stays installed.") : i18n("The script itself is kept."), () => { AppsAutostart.remove(path); root.removed(); });
        }
    }

    FormDialog {
        id: props
        title: i18n("Properties")
        acceptText: i18n("Save")
        property var values: ({})
        acceptEnabled: execField.text.trim() !== ""
        onAboutToShow: {
            values = root.entry ? AppsAutostart.properties(root.entry.path) : ({});
            nameField.text = values.name || "";
            commentField.text = values.comment || "";
            execField.text = values.exec || "";
            pathField.text = values.path || "";
            terminalBox.checked = !!values.terminal;
            plasmaBox.checked = !!values.onlyPlasma;
        }
        onAccepted: if (root.entry) AppsAutostart.setProperties(root.entry.path, {
            name: nameField.text.trim(), comment: commentField.text.trim(), exec: execField.text.trim(),
            path: pathField.text.trim(), terminal: terminalBox.checked, onlyPlasma: plasmaBox.checked
        })
        QQC2.Label { text: i18n("Name") }
        QQC2.TextField { id: nameField; Layout.fillWidth: true }
        QQC2.Label { text: i18n("Description") }
        QQC2.TextField { id: commentField; Layout.fillWidth: true }
        QQC2.Label { text: i18n("Command") }
        QQC2.TextField { id: execField; Layout.fillWidth: true; font.family: "monospace" }
        QQC2.Label { text: i18n("Working folder (optional)") }
        QQC2.TextField { id: pathField; Layout.fillWidth: true }
        QQC2.CheckBox { id: terminalBox; text: i18n("Run in a terminal") }
        QQC2.CheckBox { id: plasmaBox; text: i18n("Only in Plasma") }
    }

    // asks before something is removed
    function ask(title, text, action) {
        sure.title = title;
        sure.text = text;
        sure.action = action;
        sure.open();
    }
    ConfirmDialog {
        id: sure
        property var action: null
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (action) action()
    }
}
