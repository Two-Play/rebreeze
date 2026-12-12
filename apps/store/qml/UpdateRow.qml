/*
    One update in the list: icon, name, the versions and its own Update
    button; a click opens what the source tells about it (release notes,
    advisory, sizes, where it comes from). Shows how far it is: waiting,
    the progress while it runs, done, waiting for the restart or failed
    with why.

    Inside an ExpanderCard (nested) it draws flat and indented like the
    other rows there.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

Rectangle {
    id: row

    // an entry of Store.updates
    required property var entry
    property bool nested: false
    property bool expanded: false
    signal openApp(string id)

    readonly property string key: entry.key
    readonly property bool isPackage: entry.kind === "package"
    // the job that brings it up to date (its own or "Update all")
    readonly property var job: {
        for (const j of Store.jobs) if ((j.keys || []).indexOf(row.key) >= 0) return j;
        return null;
    }
    readonly property var result: Store.updateResults[row.key] || null
    // "idle", "queued", "running", "done", "restart" or "failed"
    readonly property string phase: job ? (job.running ? "running" : "queued")
        : result ? (result.ok ? (result.atRestart ? "restart" : "done") : "failed") : "idle"

    // what is asked from the source once it is opened
    property var details: ({})
    property bool detailsAsked: false
    property bool detailsLoaded: false
    onExpandedChanged: if (expanded && !detailsAsked) { detailsAsked = true; Store.requestUpdateDetails(key); }
    Connections {
        target: Store
        function onUpdateDetailsReady(key, details) {
            if (key !== row.key) return;
            row.details = details;
            row.detailsLoaded = true;
        }
    }
    readonly property var releases: entry.releases || []
    readonly property string versionText: (entry.installedVersion || "") !== ""
        ? i18nc("installed version → new version", "%1 → %2", entry.installedVersion, entry.version)
        : entry.version || ""
    function dateText(d) { return d ? Qt.formatDate(d, Qt.locale().dateFormat(Locale.LongFormat)) : ""; }
    // what it needs once installed: "none", "app", "session" or "system"
    readonly property string restart: entry.restart || "none"
    readonly property string restartText: restart === "system" ? i18n("Restart required")
        : restart === "session" ? i18n("Log out required")
        : restart === "app" ? i18n("Restart app %1", entry.name)
        : i18n("No restart needed")

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    radius: nested ? 0 : Style.radius
    color: nested ? "transparent" : Style.card
    border.width: nested ? 0 : 1
    border.color: Style.cardBorder

    // a line on top inside an ExpanderCard
    Rectangle {
        visible: row.nested
        width: parent.width
        height: 1
        color: Style.cardBorder
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 0

        QQC2.AbstractButton {
            id: head
            objectName: "updateHead"
            Layout.fillWidth: true
            implicitHeight: Math.max(Kirigami.Units.gridUnit * 3.4, headRow.implicitHeight + topPadding + bottomPadding)
            leftPadding: row.nested ? Kirigami.Units.gridUnit + Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.gridUnit * 0.8 : Kirigami.Units.largeSpacing * 2
            rightPadding: Kirigami.Units.largeSpacing * 2
            topPadding: Kirigami.Units.smallSpacing * 2
            bottomPadding: Kirigami.Units.smallSpacing * 2
            hoverEnabled: true
            activeFocusOnTab: true
            Accessible.role: Accessible.ButtonDropDown
            Accessible.name: row.entry.name
            Accessible.description: row.versionText
            onClicked: row.expanded = !row.expanded

            background: Rectangle {
                radius: row.nested ? 0 : Style.radius
                color: head.down ? Style.cardPressed : head.hovered ? Style.cardHover : "transparent"
                border.width: head.visualFocus ? 2 : 0
                border.color: Style.accent
                Behavior on color { ColorAnimation { duration: Style.fast } }
            }
            contentItem: RowLayout {
                id: headRow
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    visible: !row.nested
                    source: row.entry.icon || "application-x-executable"
                    fallback: "application-x-executable"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }
                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true
                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing * 2
                        Layout.fillWidth: true
                        QQC2.Label {
                            text: row.isPackage && row.nested ? row.entry.id : row.entry.name
                            elide: Text.ElideRight
                            Layout.fillWidth: implicitWidth > width
                            Layout.maximumWidth: implicitWidth
                        }
                        // a small tag for security fixes
                        Rectangle {
                            objectName: "securityTag"
                            visible: row.entry.security === true
                            implicitWidth: tag.implicitWidth + Kirigami.Units.smallSpacing * 3
                            implicitHeight: tag.implicitHeight + 2
                            radius: height / 2
                            color: Style.alpha(Style.negative, Style.dark ? 0.2 : 0.12)
                            border.color: Style.alpha(Style.negative, 0.35)
                            QQC2.Label {
                                id: tag
                                anchors.centerIn: parent
                                text: i18n("Security")
                                color: Style.negative
                                font: Kirigami.Theme.smallFont
                            }
                        }
                        // what it needs afterwards (nothing: no tag)
                        Rectangle {
                            objectName: "restartTag"
                            visible: row.restart !== "none"
                            implicitWidth: restartTagText.implicitWidth + Kirigami.Units.smallSpacing * 3
                            implicitHeight: restartTagText.implicitHeight + 2
                            radius: height / 2
                            color: Style.alpha(row.restart === "system" ? Style.neutral : Style.accent, Style.dark ? 0.2 : 0.12)
                            border.color: Style.alpha(row.restart === "system" ? Style.neutral : Style.accent, 0.35)
                            QQC2.Label {
                                id: restartTagText
                                anchors.centerIn: parent
                                text: row.restart === "system" ? i18nc("tag: the update needs a restart", "Restart")
                                    : row.restart === "session" ? i18nc("tag: the update needs logging out", "Log out")
                                    : i18nc("tag: the open app needs a restart", "Restart app")
                                color: Style.text
                                font: Kirigami.Theme.smallFont
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                    QQC2.Label {
                        objectName: "updateVersions"
                        text: row.versionText + (row.entry.detail ? "  ·  " + row.entry.detail : "")
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // ---- how far it is --------------------------------------
                QQC2.Label {
                    visible: row.phase === "queued"
                    text: i18n("Waiting…")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
                ColumnLayout {
                    visible: row.phase === "running"
                    spacing: 3
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    QQC2.Label {
                        text: row.job ? row.job.status + (row.job.progress >= 0 ? "  " + i18nc("percent", "%1 %", row.job.progress) : "") : ""
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    UsageBar {
                        value: row.job && row.job.progress >= 0 ? row.job.progress / 100 : 0
                        indeterminate: !row.job || row.job.progress < 0
                        warnAt: 2
                        duration: Style.animDuration * 2
                    }
                }
                RowLayout {
                    objectName: "updateOutcome"
                    visible: row.phase === "done" || row.phase === "restart" || row.phase === "failed"
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: row.phase === "failed" ? "dialog-error" : row.phase === "restart" ? "system-reboot-symbolic" : "checkmark"
                        isMask: row.phase !== "failed"
                        color: row.phase === "failed" ? Style.negative : row.phase === "done" ? Style.positive : Style.subText
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    QQC2.Label {
                        text: row.phase === "failed" ? i18n("Failed") : row.phase === "restart" ? i18n("At the next restart") : i18n("Updated")
                        color: row.phase === "failed" ? Style.negative : Style.subText
                        font: Kirigami.Theme.smallFont
                    }
                }
                QQC2.Button {
                    objectName: "updateOne"
                    visible: row.phase === "idle" || row.phase === "failed"
                    text: row.phase === "failed" ? i18n("Try again") : i18n("Update")
                    icon.name: row.phase === "failed" ? "view-refresh" : "update-none"
                    enabled: !Store.checkingUpdates
                    Accessible.name: i18n("Update %1", row.entry.name)
                    onClicked: row.isPackage && Store.applyMode === "ask" ? whenMenu.popup(this, 0, height) : Store.update(row.key)
                    WhenMenu {
                        id: whenMenu
                        objectName: "rowWhen"
                        onChosen: mode => Store.update(row.key, mode)
                    }
                }
                Chevron {
                    open: row.expanded
                }
            }
        }

        // ---- the details ---------------------------------------------------
        Item {
            Layout.fillWidth: true
            implicitHeight: row.expanded ? body.implicitHeight : 0
            visible: implicitHeight > 0
            clip: true
            Behavior on implicitHeight { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: body
                objectName: "updateDetails"
                x: head.leftPadding
                width: parent.width - head.leftPadding - head.rightPadding
                spacing: Kirigami.Units.largeSpacing
                opacity: row.expanded ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Style.animDuration } }

                Item { implicitHeight: 1 }

                Notice {
                    visible: row.phase === "failed"
                    type: "error"
                    title: i18n("The update did not work")
                    text: row.result && row.result.error ? row.result.error : ""
                }

                // ---- what is new: the app's release notes (AppStream) or
                // the package's advisory and change log (PackageKit)
                QQC2.Label {
                    visible: row.releases.length > 0 || hasNotes
                    readonly property bool hasNotes: (row.details.updateText || "") !== "" || (row.details.changelog || "") !== ""
                    text: i18n("What's new")
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: row.releases
                    delegate: ColumnLayout {
                        required property var modelData
                        spacing: Kirigami.Units.smallSpacing
                        Layout.fillWidth: true
                        RowLayout {
                            spacing: Kirigami.Units.largeSpacing
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: i18n("Version %1", modelData.version)
                                font.weight: Font.DemiBold
                            }
                            QQC2.Label {
                                visible: !!modelData.date
                                text: row.dateText(modelData.date)
                                color: Style.subText
                            }
                            Item { Layout.fillWidth: true }
                            QQC2.ToolButton {
                                visible: (modelData.url || "") !== ""
                                text: i18n("Release notes")
                                icon.name: "internet-services"
                                display: QQC2.AbstractButton.TextBesideIcon
                                onClicked: Qt.openUrlExternally(modelData.url)
                            }
                        }
                        QQC2.Label {
                            text: modelData.description || i18n("No details for this version.")
                            color: modelData.description ? Style.text : Style.subText
                            textFormat: Text.RichText
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }
                    }
                }
                QQC2.Label {
                    objectName: "updateText"
                    visible: text !== ""
                    text: row.details.updateText || ""
                    textFormat: Text.MarkdownText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    onLinkActivated: link => Qt.openUrlExternally(link)
                }
                ColumnLayout {
                    visible: (row.details.changelog || "") !== ""
                    spacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: i18n("Change log")
                        color: Style.subText
                    }
                    QQC2.Label {
                        text: row.details.changelog || ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.family: "monospace"
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        Layout.fillWidth: true
                    }
                }
                QQC2.Label {
                    visible: row.detailsLoaded && row.releases.length === 0
                             && (row.details.updateText || "") === "" && (row.details.changelog || "") === ""
                    text: i18n("The source gives no release notes for this update.")
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                QQC2.BusyIndicator {
                    visible: row.detailsAsked && !row.detailsLoaded
                    running: visible
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }

                Rectangle {
                    color: Style.separator
                    implicitHeight: 1
                    Layout.fillWidth: true
                }

                // ---- facts: only what the source gives -------------------
                ColumnLayout {
                    objectName: "updateFacts"
                    spacing: Kirigami.Units.smallSpacing * 2
                    Layout.fillWidth: true
                    InfoRow {
                        objectName: "installedVersion"
                        visible: value !== ""
                        label: i18n("Installed version")
                        value: row.entry.installedVersion || ""
                    }
                    InfoRow {
                        objectName: "newVersion"
                        visible: value !== ""
                        label: i18n("New version")
                        value: row.entry.version || ""
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Type")
                        value: row.entry.type || ""
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Download")
                        value: row.entry.downloadSize || row.details.downloadSize || ""
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Installed size")
                        value: row.entry.installedSize || row.details.installedSize || ""
                    }
                    InfoRow {
                        label: i18n("Source")
                        value: row.isPackage
                            ? i18nc("source · repository", "%1 · %2", row.entry.source || "", row.entry.repo || "")
                            : i18nc("source (remote)", "%1 (Flatpak, remote %2)", row.entry.source || "", row.entry.origin || "")
                    }
                    InfoRow {
                        label: i18n("Installation")
                        value: row.isPackage ? i18n("System package")
                             : row.entry.installation === "--user" ? i18n("Just for you (user)") : i18n("For all users (system)")
                    }
                    InfoRow {
                        visible: !row.isPackage && value !== ""
                        label: i18n("Branch")
                        value: (row.entry.branch || "") + ((row.entry.arch || "") !== "" ? " · " + row.entry.arch : "")
                    }
                    InfoRow {
                        visible: !row.isPackage && value !== ""
                        label: i18n("Runtime")
                        value: row.entry.runtime || ""
                    }
                    InfoRow {
                        visible: row.isPackage
                        label: i18n("Package")
                        value: (row.entry.id || "") + ((row.entry.arch || "") !== "" ? "." + row.entry.arch : "")
                    }
                    InfoRow {
                        label: i18n("When")
                        value: !row.isPackage ? i18n("Right away; an open app uses it after its next start")
                             : Store.applyMode === "now" ? i18n("Installed right away")
                             : Store.applyMode === "ask" ? i18n("You choose: right away or while the computer restarts")
                             : i18n("Downloaded now, installed while the computer restarts")
                    }
                    InfoRow {
                        objectName: "restartInfo"
                        label: i18n("Afterwards")
                        value: row.restartText + ((row.entry.restartReason || "") !== "" && row.restart !== "none" ? " – " + row.entry.restartReason : "")
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Status")
                        value: row.details.state || ""
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Published")
                        value: row.dateText(row.details.issued)
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Built")
                        value: row.dateText(row.details.built)
                    }
                    InfoRow {
                        visible: value !== ""
                        label: i18n("Build note")
                        value: row.details.subject || ""
                    }
                    Repeater {
                        model: [
                            { label: i18n("Advisory"), links: row.details.advisories || [] },
                            { label: i18n("Security issues"), links: row.details.cves || [] },
                            { label: i18n("Bug reports"), links: row.details.bugs || [] }
                        ]
                        delegate: InfoRow {
                            required property var modelData
                            visible: modelData.links.length > 0
                            label: modelData.label
                            Flow {
                                spacing: Kirigami.Units.smallSpacing
                                Layout.fillWidth: true
                                Repeater {
                                    model: modelData.links
                                    delegate: QQC2.Button {
                                        required property var modelData
                                        text: modelData.name
                                        icon.name: "internet-services"
                                        flat: true
                                        QQC2.ToolTip.visible: hovered
                                        QQC2.ToolTip.text: modelData.url
                                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                                        onClicked: Qt.openUrlExternally(modelData.url)
                                    }
                                }
                            }
                        }
                    }
                }

                QQC2.Button {
                    visible: (row.entry.appId || "") !== ""
                    text: i18n("Show the app")
                    icon.name: "go-next"
                    onClicked: row.openApp(row.entry.appId)
                }
                Item { implicitHeight: Kirigami.Units.smallSpacing }
            }
        }
    }
}
