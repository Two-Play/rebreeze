/*
    Properties in the ReBreeze look instead of KDE's dialog: a large
    picture with the name (renamed right here), then "General" (type, the
    app that opens it, where it is, how big – folders counted live – the
    drive, dates) and "Permissions" (three simple levels for owner, group
    and everyone else, "run as a program"). OK, Cancel, Apply like any
    dialog. For one file also "Details" (technical facts and what the file
    says about itself) and "Checksum" (computed on request, a pasted one is
    compared). "More…" opens KDE's dialog for the rest (sharing).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: dlg

    property alias urls: props.urls
    property string page: "general"
    // for the tests
    readonly property alias fileDetails: details
    property alias verifyText: verify.text

    width: Kirigami.Units.gridUnit * 27
    height: Kirigami.Units.gridUnit * 34
    minimumWidth: Kirigami.Units.gridUnit * 22
    minimumHeight: Kirigami.Units.gridUnit * 24
    flags: Qt.Dialog
    // a dialog: solid, no blur
    color: Style.window
    title: props.ready ? i18n("Properties of %1", props.name) : i18n("Properties")

    onClosing: destroy()

    FileProperties {
        id: props
        onChanged: dlg.reset()
    }
    // read only once one of its pages is opened
    property bool detailsWanted: false
    onPageChanged: if (page === "details" || page === "checksum") detailsWanted = true
    FileDetails {
        id: details
        url: dlg.detailsWanted && props.count === 1 ? props.url : ""
    }
    // the details in cards: [{name, rows: [{label, value}]}]
    readonly property var detailGroups: {
        const out = [];
        for (const e of details.entries) {
            if (!out.length || out[out.length - 1].name !== e.group) out.push({ name: e.group, rows: [] });
            out[out.length - 1].rows.push(e);
        }
        return out;
    }
    readonly property var algorithms: [
        { id: "md5", name: "MD5" }, { id: "sha1", name: "SHA-1" },
        { id: "sha256", name: "SHA-256" }, { id: "sha512", name: "SHA-512" }]
    function algorithmName(id) {
        for (const a of algorithms) if (a.id === id) return a.name;
        return "";
    }

    // what the user chose; -1 / "" = unchanged
    property int ownerLevel: -1
    property int groupLevel: -1
    property int othersLevel: -1
    property bool exec: false
    property string app: ""
    function reset() {
        nameField.text = props.name;
        ownerLevel = -1;
        groupLevel = -1;
        othersLevel = -1;
        exec = props.executable;
        app = "";
    }
    readonly property bool dirty: (props.count === 1 && nameField.text !== props.name) || ownerLevel >= 0 || groupLevel >= 0 || othersLevel >= 0
        || exec !== props.executable || (app !== "" && app !== props.defaultApp)

    function apply() {
        const error = props.apply(props.count === 1 ? nameField.text : "", ownerLevel, groupLevel, othersLevel, exec, false, app);
        message.text = error;
        message.visible = error !== "";
        return error === "";
    }

    Shortcut {
        sequence: "Escape"
        onActivated: dlg.close()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- picture and name ---------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.gridUnit

            Rectangle {
                implicitWidth: Kirigami.Units.gridUnit * 4.5
                implicitHeight: implicitWidth
                radius: Style.radius * 2
                color: Style.card
                border.color: Style.cardBorder
                FileIcon {
                    anchors.centerIn: parent
                    size: Kirigami.Units.iconSizes.huge
                    iconName: props.iconName
                    url: props.url
                    modified: props.modifiedTime
                    canPreview: props.canPreview
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    id: nameField
                    Layout.fillWidth: true
                    readOnly: !props.canRename
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                    Accessible.name: i18n("Name")
                    onAccepted: if (dlg.apply()) dlg.close()
                    background: Rectangle {
                        radius: Style.radius
                        color: nameField.readOnly ? "transparent" : Style.field
                        border.color: nameField.activeFocus ? Style.accent : nameField.readOnly ? "transparent" : Style.fieldBorder
                        Behavior on border.color { ColorAnimation { duration: Style.fast } }
                    }
                }
                QQC2.Label {
                    text: props.typeText
                    color: Style.subText
                    elide: Text.ElideRight
                    leftPadding: nameField.leftPadding
                    Layout.fillWidth: true
                }
            }
        }

        Kirigami.InlineMessage {
            id: message
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            type: Kirigami.MessageType.Error
            visible: false
        }

        // ---- pages (segmented, the pill slides along) -----------------------------
        Rectangle {
            id: segments
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            implicitWidth: segRow.implicitWidth + 6
            implicitHeight: segRow.implicitHeight + 6
            radius: Style.radius + 1
            color: Style.track
            Rectangle {
                id: pill
                readonly property Item target: dlg.page === "permissions" ? permButton
                    : dlg.page === "details" ? detailsButton
                    : dlg.page === "checksum" ? checksumButton : generalButton
                x: target.x + 3
                y: 3
                width: target.width
                height: target.height
                radius: Style.radius
                color: Style.card
                border.color: Style.cardBorder
                Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
            }
            Row {
                id: segRow
                x: 3
                y: 3
                Segment { id: generalButton; text: i18n("General"); key: "general" }
                Segment { id: permButton; text: i18n("Permissions"); key: "permissions" }
                Segment { id: detailsButton; text: i18n("Details"); key: "details"; visible: props.count === 1 }
                Segment { id: checksumButton; text: i18n("Checksum"); key: "checksum"; visible: props.count === 1 && !props.isDir }
            }
        }

        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            ColumnLayout {
                width: parent.width
                spacing: Kirigami.Units.largeSpacing

                // ---- general ------------------------------------------------------
                PaneCard {
                    visible: dlg.page === "general" && (props.count === 1 && !props.allDirs || props.location !== "" || props.linkTarget !== "")
                    PaneRow {
                        visible: props.apps.length > 0 && props.count === 1
                        label: i18n("Opens with")
                        QQC2.ComboBox {
                            id: appBox
                            Layout.fillWidth: true
                            model: props.apps
                            textRole: "name"
                            valueRole: "id"
                            currentIndex: {
                                const id = dlg.app !== "" ? dlg.app : props.defaultApp;
                                for (let i = 0; i < props.apps.length; ++i) if (props.apps[i].id === id) return i;
                                return -1;
                            }
                            displayText: currentIndex >= 0 ? currentText : i18n("No app chosen")
                            onActivated: i => dlg.app = props.apps[i].id
                            delegate: QQC2.ItemDelegate {
                                required property var modelData
                                required property int index
                                width: ListView.view ? ListView.view.width : implicitWidth
                                text: modelData.name
                                icon.name: modelData.iconName
                                highlighted: appBox.highlightedIndex === index
                            }
                        }
                    }
                    PaneRow {
                        visible: props.location !== ""
                        label: i18n("Location")
                        LinkValue {
                            text: props.location
                            onClicked: if (props.locationUrl.toString() !== "") Files.newWindow(props.locationUrl)
                        }
                    }
                    PaneRow {
                        visible: props.linkTarget !== ""
                        label: i18n("Points to")
                        Value { text: props.linkTarget }
                    }
                }

                PaneCard {
                    visible: dlg.page === "general"
                    PaneRow {
                        label: i18n("Size")
                        Value { text: props.sizeText }
                        QQC2.BusyIndicator {
                            visible: props.counting
                            running: visible
                            padding: 0
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: implicitWidth
                        }
                    }
                    PaneRow {
                        visible: props.onDiskText !== ""
                        label: i18n("On disk")
                        Value { text: props.onDiskText }
                    }
                    PaneRow {
                        visible: props.containsText !== ""
                        label: i18n("Contains")
                        Value { text: props.containsText }
                    }
                    // the drive, with how full it is
                    PaneRow {
                        visible: props.driveText !== ""
                        label: i18n("Drive")
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Value { text: props.driveText }
                            UsageBar { value: props.ready ? props.driveUsed : 0 }
                        }
                    }
                }

                PaneCard {
                    visible: dlg.page === "general" && props.count === 1
                    PaneRow {
                        visible: props.created !== ""
                        label: i18n("Created")
                        Value { text: props.created }
                    }
                    PaneRow {
                        label: i18n("Modified")
                        Value { text: props.modified }
                    }
                    PaneRow {
                        visible: props.accessed !== ""
                        label: i18n("Opened")
                        Value { text: props.accessed }
                    }
                }

                // ---- permissions --------------------------------------------------
                Kirigami.InlineMessage {
                    visible: dlg.page === "permissions" && props.ready && !props.canChmod
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.gridUnit
                    Layout.rightMargin: Kirigami.Units.gridUnit
                    type: Kirigami.MessageType.Information
                    text: i18n("Only the owner can change the permissions here.")
                }
                PaneCard {
                    visible: dlg.page === "permissions"
                    AccessRow {
                        label: i18n("Owner")
                        who: props.owner
                        level: dlg.ownerLevel >= 0 ? dlg.ownerLevel : props.ownerAccess
                        onChosen: l => dlg.ownerLevel = l
                    }
                    AccessRow {
                        label: i18n("Group")
                        who: props.group
                        level: dlg.groupLevel >= 0 ? dlg.groupLevel : props.groupAccess
                        onChosen: l => dlg.groupLevel = l
                    }
                    AccessRow {
                        label: i18n("Everyone else")
                        who: ""
                        level: dlg.othersLevel >= 0 ? dlg.othersLevel : props.othersAccess
                        onChosen: l => dlg.othersLevel = l
                    }
                }
                PaneCard {
                    visible: dlg.page === "permissions" && !props.allDirs
                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            QQC2.Label { text: i18n("Allow running as a program") }
                            QQC2.Label {
                                text: i18n("For scripts and programs; documents do not need this.")
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                        }
                        QQC2.Switch {
                            enabled: props.canChmod
                            checked: dlg.exec
                            onToggled: dlg.exec = checked
                            Accessible.name: i18n("Allow running as a program")
                        }
                    }
                }
                PaneCard {
                    visible: dlg.page === "permissions" && props.permissionsText !== ""
                    PaneRow {
                        label: i18n("In detail")
                        Value {
                            text: props.permissionsText
                            font.family: "monospace"
                        }
                    }
                }

                // ---- details ------------------------------------------------------
                QQC2.BusyIndicator {
                    visible: dlg.page === "details" && details.loading
                    running: visible
                    Layout.alignment: Qt.AlignHCenter
                }
                Repeater {
                    model: dlg.page === "details" ? dlg.detailGroups : []
                    delegate: PaneCard {
                        id: group
                        required property var modelData
                        QQC2.Label {
                            text: group.modelData.name
                            font.bold: true
                        }
                        Repeater {
                            model: group.modelData.rows
                            delegate: PaneRow {
                                required property var modelData
                                label: modelData.label
                                SelectableValue { text: parent.modelData.value }
                            }
                        }
                    }
                }

                // ---- checksum -----------------------------------------------------
                PaneCard {
                    visible: dlg.page === "checksum"
                    QQC2.Label {
                        text: i18n("Compare")
                        font.bold: true
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        color: Style.subText
                        text: i18n("Paste the checksum given by the download page. The matching method is recognized and computed.")
                    }
                    QQC2.TextField {
                        id: verify
                        readonly property string algo: details.algorithmFor(text)
                        readonly property string expected: details.normalized(text)
                        readonly property string actual: details.checksums[algo] || ""
                        Layout.fillWidth: true
                        font.family: "monospace"
                        placeholderText: i18n("Paste a checksum")
                        onAlgoChanged: if (algo !== "") details.compute(algo)
                    }
                    RowLayout {
                        visible: verify.text.trim() !== ""
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing * 2
                        Kirigami.Icon {
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            visible: verify.actual !== "" || verify.algo === ""
                            source: verify.algo === "" ? "dialog-warning"
                                : verify.actual === verify.expected ? "dialog-ok-apply" : "dialog-error"
                            color: verify.algo === "" ? Style.neutral
                                : verify.actual === verify.expected ? Style.positive : Style.negative
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: verify.algo === "" ? i18n("Not a known checksum (MD5, SHA-1, SHA-256 or SHA-512).")
                                : verify.actual === "" ? i18n("Computing %1…", dlg.algorithmName(verify.algo))
                                : verify.actual === verify.expected ? i18n("The checksums match (%1). The file is intact.", dlg.algorithmName(verify.algo))
                                : i18n("The checksums do not match (%1). The file differs or is damaged.", dlg.algorithmName(verify.algo))
                            color: verify.algo === "" || verify.actual === "" ? Style.text
                                : verify.actual === verify.expected ? Style.positive : Style.negative
                        }
                    }
                }
                PaneCard {
                    visible: dlg.page === "checksum"
                    QQC2.Label {
                        text: i18n("Checksums")
                        font.bold: true
                    }
                    Repeater {
                        model: dlg.algorithms
                        delegate: PaneRow {
                            id: sumRow
                            required property var modelData
                            readonly property string digest: details.checksums[modelData.id] || ""
                            readonly property bool busy: details.hashing === modelData.id
                            label: modelData.name
                            SelectableValue {
                                visible: sumRow.digest !== ""
                                text: sumRow.digest
                                font.family: "monospace"
                            }
                            QQC2.ProgressBar {
                                visible: sumRow.busy
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                value: details.progress
                            }
                            Item {
                                visible: sumRow.digest === "" && !sumRow.busy
                                Layout.fillWidth: true
                            }
                            QQC2.Button {
                                visible: sumRow.digest === "" && !sumRow.busy
                                text: i18n("Compute")
                                enabled: details.hashing === "" && details.canHash
                                onClicked: details.compute(sumRow.modelData.id)
                            }
                            QQC2.ToolButton {
                                visible: sumRow.busy
                                icon.name: "dialog-cancel"
                                onClicked: details.cancel()
                                Accessible.name: i18n("Stop")
                                QQC2.ToolTip.text: i18n("Stop")
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            QQC2.ToolButton {
                                visible: sumRow.digest !== ""
                                icon.name: "edit-copy"
                                Layout.alignment: Qt.AlignTop
                                onClicked: details.copy(sumRow.digest)
                                Accessible.name: i18n("Copy")
                                QQC2.ToolTip.text: i18n("Copy")
                                QQC2.ToolTip.visible: hovered
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // ---- buttons ----------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: buttons.implicitHeight + Kirigami.Units.gridUnit * 1.2
            color: Style.raisedSolid
            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: Style.separator
            }
            RowLayout {
                id: buttons
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.gridUnit
                anchors.rightMargin: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.smallSpacing * 2
                QQC2.Button {
                    text: i18n("More…")
                    flat: true
                    onClicked: Files.classicProperties(props.urls)
                    QQC2.ToolTip.text: i18n("KDE's properties dialog: sharing and more")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    text: i18n("OK")
                    highlighted: true
                    onClicked: if (dlg.apply()) dlg.close()
                }
                QQC2.Button {
                    text: i18n("Cancel")
                    onClicked: dlg.close()
                }
                QQC2.Button {
                    text: i18n("Apply")
                    enabled: dlg.dirty
                    onClicked: dlg.apply()
                }
            }
        }
    }

    // ---- small pieces -------------------------------------------------------------------

    component Segment: QQC2.AbstractButton {
        id: seg
        property string key
        readonly property bool on: dlg.page === key
        implicitWidth: segLabel.implicitWidth + Kirigami.Units.gridUnit * 1.6
        implicitHeight: segLabel.implicitHeight + Kirigami.Units.smallSpacing * 3
        hoverEnabled: true
        onClicked: dlg.page = key
        Accessible.role: Accessible.PageTab
        contentItem: QQC2.Label {
            id: segLabel
            text: seg.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: seg.on || seg.hovered ? Style.text : Style.subText
        }
        background: null
    }

    // the cards and fact rows of this window: the shared ones, sized for
    // the narrow window
    component PaneCard: Card {
        Layout.leftMargin: Kirigami.Units.gridUnit
        Layout.rightMargin: Kirigami.Units.gridUnit
    }

    component PaneRow: InfoRow {
        labelWidth: Kirigami.Units.gridUnit * 6.5
    }

    component Value: QQC2.Label {
        Layout.fillWidth: true
        wrapMode: Text.WrapAnywhere
    }

    // can be selected and copied
    component SelectableValue: TextEdit {
        Layout.fillWidth: true
        readOnly: true
        selectByMouse: true
        wrapMode: Text.WrapAnywhere
        color: Style.text
        selectionColor: Style.accent
        selectedTextColor: Style.onAccent
    }

    component LinkValue: QQC2.Label {
        id: link
        signal clicked()
        Layout.fillWidth: true
        wrapMode: Text.WrapAnywhere
        color: area.containsMouse ? Style.accent : Style.text
        font.underline: area.containsMouse
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.clicked()
        }
    }

    // who, and how much they may do
    component AccessRow: RowLayout {
        id: ar
        property string label
        property string who
        property int level: 0
        signal chosen(int level)
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        ColumnLayout {
            spacing: 0
            Layout.preferredWidth: Kirigami.Units.gridUnit * 7
            QQC2.Label { text: ar.label }
            QQC2.Label {
                visible: ar.who !== ""
                text: ar.who
                color: Style.subText
                font: Kirigami.Theme.smallFont
            }
        }
        // a fixed model: changing it (files ↔ folders) would reset the choice
        QQC2.ComboBox {
            id: levelBox
            readonly property var labels: props.allDirs
                ? [i18n("No access"), i18n("Can view content"), i18n("Can view and change content")]
                : [i18n("No access"), i18n("Read only"), i18n("Read and write")]
            Layout.fillWidth: true
            enabled: props.canChmod
            model: 3
            currentIndex: ar.level
            displayText: ar.level < 0 ? i18n("Varies") : labels[ar.level]
            onActivated: i => ar.chosen(i)
            delegate: QQC2.ItemDelegate {
                required property int index
                width: ListView.view ? ListView.view.width : implicitWidth
                text: levelBox.labels[index]
                highlighted: levelBox.highlightedIndex === index
            }
        }
    }
}
