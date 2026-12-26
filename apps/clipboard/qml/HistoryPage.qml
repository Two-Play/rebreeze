/*
    The clipboard history: a search field, the entries (pinned ones first,
    then the newest), and per entry pin, paste as plain text and delete.

    Keys, with the search field keeping the focus so that typing searches:
    Up/Down choose, Enter pastes, Shift+Enter pastes as plain text, Ctrl+P
    pins, Delete removes (while the field is empty; Shift+Delete always),
    Escape clears the search, then closes. Tab reaches the buttons.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clipboard
import ReBreeze.Ui

FocusScope {
    id: page

    readonly property var history: Popup.history
    readonly property alias list: list
    readonly property alias field: field
    // "clear all" asks first
    property bool confirming: false

    function reset() {
        field.text = "";
        confirming = false;
        list.currentIndex = 0;
        field.forceActiveFocus();
    }
    function shortened(text) {
        const t = text.replace(/^\s+/, "");
        return t.length > 400 ? t.slice(0, 400) + "…" : t;
    }
    function baseName(path) {
        const parts = path.replace(/\/+$/, "").split("/");
        return parts[parts.length - 1] || path;
    }
    function label(kind, text, files) {
        if (kind === History.Image) return i18n("Picture");
        if (kind === History.Files) return i18np("File: %2", "%1 files: %2", files.length, files.map(page.baseName).join(", "));
        return shortened(text).slice(0, 120);
    }
    function currentUuid() { return list.currentIndex >= 0 ? history.uuidAt(list.currentIndex) : ""; }

    Connections {
        target: page.history
        // the list was read again: keep a valid choice
        function onChanged() {
            if (list.currentIndex >= list.count) list.currentIndex = list.count - 1;
            if (list.currentIndex < 0 && list.count > 0) list.currentIndex = 0;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing * 2

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            SearchField {
                id: field
                objectName: "historySearch"
                Layout.fillWidth: true
                focus: true
                placeholderText: i18n("Search the clipboard")
                onTextChanged: { page.history.filter = text; list.currentIndex = 0; }
                Keys.onPressed: event => {
                    const shift = event.modifiers & Qt.ShiftModifier;
                    switch (event.key) {
                    case Qt.Key_Down: list.incrementCurrentIndex(); break;
                    case Qt.Key_Up: list.decrementCurrentIndex(); break;
                    case Qt.Key_PageDown: list.currentIndex = Math.min(list.count - 1, list.currentIndex + 4); break;
                    case Qt.Key_PageUp: list.currentIndex = Math.max(0, list.currentIndex - 4); break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        if (page.confirming) { page.confirming = false; Popup.clearAll(); }
                        else Popup.choose(page.currentUuid(), shift);
                        break;
                    case Qt.Key_Delete:
                        if (text !== "" && !shift) { event.accepted = false; return; }
                        if (!page.history.limited) Popup.remove(page.currentUuid());
                        break;
                    case Qt.Key_P:
                        if (!(event.modifiers & Qt.ControlModifier)) { event.accepted = false; return; }
                        if (!page.history.limited && list.currentItem) Popup.star(page.currentUuid(), !list.currentItem.starred);
                        break;
                    case Qt.Key_Escape:
                        if (page.confirming) page.confirming = false;
                        else if (text !== "") text = "";
                        else Popup.close();
                        break;
                    default:
                        event.accepted = false;
                        return;
                    }
                    event.accepted = true;
                }
            }
            IconButton {
                id: clearButton
                objectName: "clearAll"
                visible: page.history.total > page.history.pinned || (page.history.limited && page.history.total > 0)
                icon.name: "edit-clear-history"
                text: i18n("Clear all")
                onClicked: page.confirming = true
            }
        }

        // ---- clear all? ----
        Rectangle {
            objectName: "confirmBar"
            Layout.fillWidth: true
            visible: page.confirming
            implicitHeight: confirmColumn.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Style.radius
            color: Style.card
            border.color: Style.cardBorder
            ColumnLayout {
                id: confirmColumn
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing * 2
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Style.text
                    text: page.history.pinned > 0 ? i18n("Clear the clipboard history? Pinned entries stay.")
                                                  : i18n("Clear the whole clipboard history?")
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: Kirigami.Units.smallSpacing * 2
                    QQC2.Button {
                        objectName: "confirmCancel"
                        text: i18n("Cancel")
                        onClicked: { page.confirming = false; field.forceActiveFocus(); }
                    }
                    AccentButton {
                        objectName: "confirmClear"
                        text: i18n("Clear")
                        icon.name: "edit-clear-history"
                        onClicked: { page.confirming = false; Popup.clearAll(); field.forceActiveFocus(); }
                    }
                }
            }
        }

        ListView {
            id: list
            objectName: "historyList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Kirigami.Units.smallSpacing
            model: page.history
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0
            Accessible.role: Accessible.List
            Accessible.name: i18n("Clipboard history")
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

            delegate: Item {
                id: entry
                required property int index
                required property string uuid
                required property int kind
                required property string text
                required property bool starred
                required property url image
                required property var files
                readonly property bool current: ListView.isCurrentItem
                readonly property alias pinButton: pinButton
                readonly property alias plainButton: plainButton
                readonly property alias deleteButton: deleteButton
                readonly property alias picture: picture

                objectName: "entry-" + index
                width: list.width - (list.QQC2.ScrollBar.vertical.visible ? list.QQC2.ScrollBar.vertical.width : 0)
                height: Math.max(body.implicitHeight, buttons.implicitHeight) + Kirigami.Units.largeSpacing * 2
                Accessible.role: Accessible.ListItem
                Accessible.name: (starred ? i18n("Pinned: %1", page.label(kind, text, files)) : page.label(kind, text, files))
                Accessible.onPressAction: Popup.choose(uuid)

                Rectangle {
                    anchors.fill: parent
                    radius: Style.radius
                    color: entry.current ? Style.selected : area.containsMouse ? Style.cardHover : Style.card
                    border.width: entry.current ? 2 : 1
                    border.color: entry.current ? Style.accent : Style.cardBorder
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: { list.currentIndex = entry.index; Popup.choose(entry.uuid); }
                }
                ColumnLayout {
                    id: body
                    anchors.left: parent.left
                    anchors.right: buttons.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Kirigami.Units.largeSpacing
                    anchors.rightMargin: Kirigami.Units.smallSpacing
                    spacing: Kirigami.Units.smallSpacing

                    QQC2.Label {
                        objectName: "entryText"
                        Layout.fillWidth: true
                        visible: entry.kind === History.Text
                        text: page.shortened(entry.text)
                        // whatever was copied is shown as it is, never as markup
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        color: Style.text
                    }
                    Image {
                        id: picture
                        visible: entry.kind === History.Image && status === Image.Ready
                        source: entry.kind === History.Image ? entry.image : ""
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        horizontalAlignment: Image.AlignLeft
                        sourceSize.height: Kirigami.Units.gridUnit * 10
                        Layout.maximumWidth: body.width
                        Layout.preferredHeight: Math.min(Kirigami.Units.gridUnit * 5, implicitHeight)
                        Layout.preferredWidth: implicitHeight > 0 ? Layout.preferredHeight * implicitWidth / implicitHeight : 0
                    }
                    QQC2.Label {
                        visible: entry.kind === History.Image && picture.status !== Image.Ready
                        text: i18n("Picture")
                        color: Style.subText
                    }
                    Repeater {
                        model: entry.kind === History.Files ? entry.files.slice(0, 3) : []
                        RowLayout {
                            id: fileRow
                            required property string modelData
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing * 2
                            Kirigami.Icon {
                                source: "document-multiple"
                                isMask: true
                                color: Style.subText
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: implicitWidth
                            }
                            QQC2.Label {
                                Layout.fillWidth: true
                                text: page.baseName(fileRow.modelData)
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                color: Style.text
                            }
                        }
                    }
                    QQC2.Label {
                        visible: entry.kind === History.Files && entry.files.length > 3
                        text: i18np("and %1 more", "and %1 more", entry.files.length - 3)
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                    }
                }
                RowLayout {
                    id: buttons
                    anchors.right: parent.right
                    anchors.rightMargin: Kirigami.Units.smallSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0
                    readonly property bool shown: entry.current || area.containsMouse || pinButton.hovered || plainButton.hovered || deleteButton.hovered
                                                  || pinButton.activeFocus || plainButton.activeFocus || deleteButton.activeFocus
                    IconButton {
                        id: plainButton
                        objectName: "plain"
                        visible: entry.kind !== History.Image
                        opacity: buttons.shown ? 1 : 0
                        icon.name: "edit-paste"
                        text: Popup.pastes ? i18n("Paste as plain text") : i18n("Copy as plain text")
                        onClicked: Popup.choose(entry.uuid, true)
                    }
                    IconButton {
                        id: deleteButton
                        objectName: "delete"
                        visible: !page.history.limited
                        opacity: buttons.shown ? 1 : 0
                        icon.name: "edit-delete"
                        text: i18n("Delete")
                        onClicked: Popup.remove(entry.uuid)
                    }
                    IconButton {
                        id: pinButton
                        objectName: "pin"
                        visible: !page.history.limited
                        // a pinned entry keeps its pin in view
                        opacity: buttons.shown || entry.starred ? 1 : 0
                        chosen: entry.starred
                        icon.name: entry.starred ? "window-unpin" : "window-pin"
                        text: entry.starred ? i18n("Unpin") : i18n("Pin")
                        onClicked: Popup.star(entry.uuid, !entry.starred)
                    }
                }
            }

            QQC2.Label {
                objectName: "historyEmpty"
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: page.history.loaded && list.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Style.subText
                text: page.history.source === "" ? i18n("The clipboard history is not available: Klipper does not answer.")
                    : page.history.total === 0 ? i18n("Nothing copied yet")
                    : i18n("No matches")
            }
        }

        QQC2.Label {
            objectName: "limitedNote"
            Layout.fillWidth: true
            visible: page.history.source === "klipper"
            wrapMode: Text.Wrap
            color: Style.subText
            font: Kirigami.Theme.smallFont
            text: i18n("Text only. Pictures, pinning and deleting single entries need the ReBreeze clipboard widget in Plasma (./clipboard.sh enable).")
        }
    }
}
