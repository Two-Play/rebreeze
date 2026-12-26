/*
    The emoji picker: a search field (names and keywords, German and
    English), the skin tone, tabs for recently used, the emoji categories,
    symbols and kaomoji, and the grid.

    Keys, with the search field keeping the focus so that typing searches:
    the arrow keys move in the grid, Enter chooses, Page Up/Down go to the
    neighbouring tab, Escape clears the search, then closes.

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

    readonly property var emoji: Popup.emoji
    readonly property alias grid: grid
    readonly property alias field: field
    readonly property alias tabs: tabs
    property bool tonesOpen: false
    readonly property bool searching: field.text.trim() !== ""
    readonly property bool wide: !searching && emoji.category === Emoji.Kaomoji

    function reset() {
        field.text = "";
        tonesOpen = false;
        const c = emoji.categories;
        emoji.category = c.length ? c[0] : Emoji.Symbols;
        grid.currentIndex = 0;
        field.forceActiveFocus();
    }
    function categoryName(c) {
        switch (c) {
        case Emoji.Recent: return i18n("Recently used");
        case Emoji.Smileys: return i18n("Smileys and emotions");
        case Emoji.People: return i18n("People and body");
        case Emoji.Animals: return i18n("Animals and nature");
        case Emoji.Food: return i18n("Food and drink");
        case Emoji.Travel: return i18n("Travel and places");
        case Emoji.Activities: return i18n("Activities");
        case Emoji.Objects: return i18n("Objects");
        case Emoji.EmojiSymbols: return i18n("Signs");
        case Emoji.Flags: return i18n("Flags");
        case Emoji.Symbols: return i18n("Symbols");
        case Emoji.Kaomoji: return i18n("Kaomoji");
        }
        return "";
    }
    function categoryGlyph(c) {
        switch (c) {
        case Emoji.Recent: return "🕒";
        case Emoji.Smileys: return "😀";
        case Emoji.People: return "👋";
        case Emoji.Animals: return "🐻";
        case Emoji.Food: return "🍔";
        case Emoji.Travel: return "🚗";
        case Emoji.Activities: return "⚽";
        case Emoji.Objects: return "💡";
        case Emoji.EmojiSymbols: return "🔣";
        case Emoji.Flags: return "🏁";
        case Emoji.Symbols: return "Ω";
        case Emoji.Kaomoji: return ":)";
        }
        return "";
    }
    function toneName(t) {
        return [i18n("No skin tone"), i18n("Light skin tone"), i18n("Medium-light skin tone"), i18n("Medium skin tone"),
                i18n("Medium-dark skin tone"), i18n("Dark skin tone")][t];
    }
    function step(by) {
        const c = emoji.categories;
        const i = c.indexOf(emoji.category);
        field.text = "";
        emoji.category = c[Math.max(0, Math.min(c.length - 1, (i < 0 ? 0 : i) + by))];
        grid.currentIndex = 0;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing * 2

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            SearchField {
                id: field
                objectName: "emojiSearch"
                Layout.fillWidth: true
                focus: true
                placeholderText: i18n("Search emoji")
                onTextChanged: { page.emoji.filter = text.trim(); grid.currentIndex = 0; }
                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down: grid.moveCurrentIndexDown(); break;
                    case Qt.Key_Up: grid.moveCurrentIndexUp(); break;
                    case Qt.Key_Left: grid.moveCurrentIndexLeft(); break;
                    case Qt.Key_Right: grid.moveCurrentIndexRight(); break;
                    case Qt.Key_PageDown: page.step(1); break;
                    case Qt.Key_PageUp: page.step(-1); break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter: if (grid.currentIndex >= 0) Popup.pickEmoji(grid.currentIndex); break;
                    case Qt.Key_Escape:
                        if (page.tonesOpen) page.tonesOpen = false;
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
                id: toneButton
                objectName: "toneButton"
                visible: page.emoji.available
                glyph: page.emoji.toned("✋", page.emoji.tone)
                chosen: page.tonesOpen
                text: i18n("Skin tone: %1", page.toneName(page.emoji.tone))
                onClicked: page.tonesOpen = !page.tonesOpen
            }
        }

        // ---- skin tone ----
        RowLayout {
            objectName: "tones"
            Layout.fillWidth: true
            visible: page.tonesOpen
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                Layout.fillWidth: true
                text: i18n("Skin tone")
                color: Style.subText
                elide: Text.ElideRight
            }
            Repeater {
                model: 6
                IconButton {
                    required property int index
                    objectName: "tone-" + index
                    glyph: page.emoji.toned("✋", index)
                    chosen: page.emoji.tone === index
                    text: page.toneName(index)
                    onClicked: { page.emoji.tone = index; page.tonesOpen = false; field.forceActiveFocus(); }
                }
            }
        }

        // ---- tabs ----
        Flow {
            id: tabs
            objectName: "emojiTabs"
            Layout.fillWidth: true
            spacing: 0
            Accessible.role: Accessible.PageTabList
            Accessible.name: i18n("Categories")
            Repeater {
                model: page.emoji.categories
                IconButton {
                    required property int modelData
                    objectName: "tab-" + modelData
                    implicitWidth: Math.floor(tabs.width / 12)
                    glyph: page.categoryGlyph(modelData)
                    chosen: !page.searching && page.emoji.category === modelData
                    text: page.categoryName(modelData)
                    Accessible.role: Accessible.PageTab
                    onClicked: { field.text = ""; page.emoji.category = modelData; grid.currentIndex = 0; field.forceActiveFocus(); }
                }
            }
        }

        QQC2.Label {
            objectName: "emojiTitle"
            Layout.fillWidth: true
            text: page.searching ? i18n("Search results") : page.categoryName(page.emoji.category)
            color: Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
        }

        GridView {
            id: grid
            objectName: "emojiGrid"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.emoji
            readonly property int columns: page.wide ? 2 : 8
            cellWidth: Math.floor((width - bar.width) / columns)
            cellHeight: page.wide ? Kirigami.Units.gridUnit * 2 : cellWidth
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0
            keyNavigationWraps: false
            Accessible.role: Accessible.List
            Accessible.name: page.searching ? i18n("Search results") : page.categoryName(page.emoji.category)
            QQC2.ScrollBar.vertical: QQC2.ScrollBar { id: bar }

            delegate: Item {
                id: cell
                required property int index
                required property string emoji
                required property string name
                readonly property bool current: GridView.isCurrentItem
                objectName: "emoji-" + index
                width: grid.cellWidth
                height: grid.cellHeight
                Accessible.role: Accessible.Button
                Accessible.name: name
                Accessible.onPressAction: Popup.pickEmoji(index)
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: Style.radius
                    color: cell.current ? Style.selected : cellArea.containsMouse ? Style.chipHover : "transparent"
                    border.width: cell.current ? 2 : 0
                    border.color: Style.accent
                }
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 4
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.emoji
                    textFormat: Text.PlainText
                    color: Style.text
                    elide: Text.ElideRight
                    font.pixelSize: page.wide ? Math.round(Kirigami.Units.gridUnit * 0.75) : Math.round(grid.cellWidth * 0.56)
                }
                MouseArea {
                    id: cellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: Popup.pickEmoji(cell.index)
                }
            }

            QQC2.Label {
                objectName: "emojiEmpty"
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: grid.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Style.subText
                text: !page.emoji.available ? i18n("The emoji list of Plasma (plasma-desktop) was not found.")
                    : i18n("No emoji found")
            }
        }

        QQC2.Label {
            objectName: "emojiName"
            Layout.fillWidth: true
            text: grid.currentItem ? grid.currentItem.name : " "
            color: Style.text
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }
}
