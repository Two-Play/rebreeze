/*
    The top of the preview: the file's icon, name and facts (type, size,
    what the previewer found, "3 of 12"), the way to the next and previous
    file, "Open with <app>", copy, the file's folder, full screen and
    close. Dragging it moves the window, a double click makes it full
    screen.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.QuickLook
import ReBreeze.Ui

Item {
    id: bar

    required property var window
    property var info: ({})
    // from the previewer: "1920 × 1080", "12 pages", …
    property string detail
    readonly property alias openButton: openButton
    readonly property alias copied: copiedTimer.running
    readonly property string facts: {
        const parts = [];
        if (info.typeName) parts.push(info.typeName);
        if (info.sizeText) parts.push(info.sizeText);
        if (detail !== "") parts.push(detail);
        if (Preview.count > 1) parts.push(i18nc("file 3 of 12", "%1 of %2", Preview.index + 1, Preview.count));
        return parts.join(" · ");
    }

    function flashCopied() { copiedTimer.restart() }
    Timer { id: copiedTimer; interval: 1500 }

    implicitHeight: Math.round(Kirigami.Units.gridUnit * 2.9)

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: bar.window.toggleFullScreen()
    }
    DragHandler {
        target: null
        onActiveChanged: if (active && !bar.window.fullScreen) bar.window.startSystemMove()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.rightMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            source: bar.info.icon || "unknown"
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            Layout.rightMargin: Kirigami.Units.smallSpacing
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            QQC2.Label {
                objectName: "fileName"
                text: bar.info.name || ""
                textFormat: Text.PlainText
                font.weight: Font.DemiBold
                elide: Text.ElideMiddle
                color: Style.text
                Layout.fillWidth: true
            }
            QQC2.Label {
                objectName: "facts"
                text: bar.facts
                textFormat: Text.PlainText
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                color: Style.subText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        HeaderButton {
            objectName: "previousButton"
            visible: Preview.count > 1
            enabled: Preview.index > 0
            icon.name: "go-previous"
            text: i18n("Previous file")
            shortcut: "←"
            onClicked: Preview.previous()
        }
        HeaderButton {
            objectName: "nextButton"
            visible: Preview.count > 1
            enabled: Preview.index < Preview.count - 1
            icon.name: "go-next"
            text: i18n("Next file")
            shortcut: "→"
            onClicked: Preview.next()
        }
        Item { implicitWidth: Kirigami.Units.smallSpacing; visible: Preview.count > 1 }

        // the one that matters: the file in its app
        QQC2.Button {
            id: openButton
            objectName: "openButton"
            focusPolicy: Qt.NoFocus
            visible: bar.info.exists !== false
            // a narrow window keeps the room for the name: the app's icon only
            display: bar.width < Kirigami.Units.gridUnit * 40 ? QQC2.AbstractButton.IconOnly : QQC2.AbstractButton.TextBesideIcon
            icon.name: bar.info.appIcon || "document-open"
            text: bar.info.appName ? i18nc("@action:button", "Open with %1", bar.info.appName) : i18nc("@action:button", "Open with…")
            Layout.maximumWidth: Kirigami.Units.gridUnit * 14
            Accessible.name: text
            QQC2.ToolTip.text: i18nc("tool tip: action (key)", "%1 (%2)", text, i18nc("the key", "Enter"))
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            onClicked: Preview.openDefault()
        }
        HeaderButton {
            objectName: "copyButton"
            icon.name: bar.copied ? "checkmark" : "edit-copy"
            text: bar.copied ? i18n("Copied") : i18n("Copy the file")
            shortcut: "Ctrl+C"
            visible: bar.info.exists !== false
            onClicked: {
                Preview.copy();
                bar.flashCopied();
            }
        }
        HeaderButton {
            objectName: "locationButton"
            icon.name: "folder-open"
            text: i18n("Show in its folder")
            visible: bar.info.exists !== false
            onClicked: Preview.showLocation()
        }
        HeaderButton {
            objectName: "fullScreenButton"
            icon.name: bar.window.fullScreen ? "view-restore" : "view-fullscreen"
            text: bar.window.fullScreen ? i18n("Leave full screen") : i18n("Full screen")
            shortcut: "F"
            onClicked: bar.window.toggleFullScreen()
        }
        HeaderButton {
            objectName: "closeButton"
            icon.name: "window-close-symbolic"
            text: i18n("Close")
            shortcut: i18nc("the key", "Space")
            onClicked: Preview.hide()
        }
    }
}
