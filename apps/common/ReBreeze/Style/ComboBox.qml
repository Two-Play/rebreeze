/*
    SPDX-FileCopyrightText: 2017 Marco Martin <mart@kde.org>
    SPDX-FileCopyrightText: 2017 The Qt Company Ltd.

    SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-or-later

    ReBreeze.Style: KDE's desktop style file, changed only where marked
    "ReBreeze": hover fills softly (HoverFill) instead of an accent outline,
    the focus frame only shows for keyboard focus, and the list of a drop-down box is the shared NativeMenu.

    ReBreeze: iconRole names the role with an icon for each entry (a theme
    icon's name or a picture file); the list then shows the icons, and the
    box the icon of the chosen entry:

        ComboBox { model: apps; textRole: "name"; valueRole: "id"; iconRole: "icon" }
*/


import QtQuick
import QtQuick.Window
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.desktop.private as Private
import org.kde.qqc2desktopstyle.private as StylePrivate
import org.kde.desktop as Desktop
import ReBreeze.Ui.Native

T.ComboBox {
    id: controlRoot

    Kirigami.Theme.colorSet: editable ? Kirigami.Theme.View : Kirigami.Theme.Button
    Kirigami.Theme.inherit: false

    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset,
                            implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset,
                             implicitContentHeight + topPadding + bottomPadding,
                             implicitIndicatorHeight + topPadding + bottomPadding)

    baselineOffset: contentItem.y + contentItem.baselineOffset

    hoverEnabled: true
    // ReBreeze: scrolling a page must never change a setting
    wheelEnabled: false

    // ReBreeze: the role with each entry's icon ("" = no icons)
    property string iconRole: ""
    // the icon of entry i ("" when it has none)
    function iconAt(i) {
        if (iconRole === "" || i < 0 || i >= count) return "";
        // arrays, ListModels and item models alike
        const item = delegateModel ? delegateModel.items.get(i) : null;
        const data = item ? item.model : null;
        if (!data) return "";
        const v = data[iconRole] !== undefined ? data[iconRole]
                : data.modelData !== undefined && data.modelData !== null ? data.modelData[iconRole] : undefined;
        return v === undefined || v === null ? "" : String(v);
    }
    // re-read when the entries change
    readonly property string currentIcon: { count; model; return iconAt(currentIndex); }

    padding: 5
    leftPadding: editable && mirrored ? 24 : padding
    rightPadding: editable && !mirrored ? 24 : padding

    delegate: Desktop.MenuItem {
        required property var model
        required property int index
        text: model[controlRoot.textRole]
        highlighted: controlRoot.highlightedIndex === index
    }

    indicator: Item {}

    // Ensure that the combobox and its popup have enough width for all of its items
    onCountChanged: {
        let maxWidth = 75
        for (let i = 0; i < count; ++i) {
            maxWidth = Math.max(maxWidth, fontMetrics.boundingRect(controlRoot.textAt(i)).width)
        }
        // ReBreeze: room for the icon in front of the text
        styleitem.contentWidth = maxWidth + (iconRole !== "" ? Kirigami.Units.iconSizes.small + 4 : 0)
    }

    FontMetrics {
        id: fontMetrics
    }

    contentItem: T.TextField {
        padding: 0
        text: controlRoot.editable ? controlRoot.editText : controlRoot.displayText

        enabled: controlRoot.editable
        autoScroll: controlRoot.editable
        readOnly: controlRoot.down
        focus: true

        visible: controlRoot.editable
        inputMethodHints: controlRoot.inputMethodHints
        validator: controlRoot.validator

        // Work around Qt bug where NativeRendering breaks for non-integer scale factors
        // https://bugreports.qt.io/browse/QTBUG-67007
        renderType: Screen.devicePixelRatio % 1 !== 0 ? Text.QtRendering : Text.NativeRendering
        color: controlRoot.enabled ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
        selectionColor: Kirigami.Theme.highlightColor
        selectedTextColor: Kirigami.Theme.highlightedTextColor

        selectByMouse: !Kirigami.Settings.tabletMode
        cursorDelegate: Kirigami.Settings.tabletMode ? mobileCursor : null

        font: controlRoot.font
        horizontalAlignment: Text.AlignLeft
        verticalAlignment: Text.AlignVCenter
        opacity: controlRoot.enabled ? 1 : 0.3

        onFocusChanged: {
            if (focus) {
                Private.MobileTextActionsToolBar.controlRoot = this;
            }
        }

        onTextChanged: Private.MobileTextActionsToolBar.shouldBeVisible = false;
        onPressed: Private.MobileTextActionsToolBar.shouldBeVisible = true;

        onPressAndHold: {
            if (!Kirigami.Settings.tabletMode) {
                return;
            }
            forceActiveFocus();
            cursorPosition = positionAt(event.x, event.y);
            selectWord();
        }
    }

    Component {
        id: mobileCursor
        Private.MobileCursor {
            target: controlRoot.contentItem
        }
    }

    Private.MobileCursor {
        target: controlRoot.contentItem
        selectionStartHandle: true
        readonly property rect rect: target.positionToRectangle(target.selectionStart)
        x: rect.x + 5
        y: rect.y + 6
    }

    background: StylePrivate.StyleItem {
        id: styleitem
        control: controlRoot
        elementType: "combobox"
        flat: controlRoot.flat
        anchors.fill: parent
        hover: false   // ReBreeze: HoverFill below
        on: controlRoot.down
        hasFocus: controlRoot.visualFocus || (controlRoot.editable && controlRoot.activeFocus)   // ReBreeze
        enabled: controlRoot.enabled
        // contentHeight as in QComboBox magic numbers taken from QQC1 style
        contentHeight: Math.max(Math.ceil(textHeight("")), 14) + 2
        text: controlRoot.displayText
        properties: {
            "editable": controlRoot.editable,
            // ReBreeze: or the chosen entry's icon (iconRole)
            "currentIcon": controlRoot.currentIcon || controlRoot.Kirigami.StyleHints.iconName || controlRoot.Kirigami.StyleHints.iconSource,
            "iconColor": controlRoot.Kirigami.Theme.textColor
        }
        // ReBreeze
        HoverFill { control: controlRoot; visible: !controlRoot.editable }
    }

    // ReBreeze: the list is the shared NativeMenu (like every context menu);
    // editable boxes keep KDE's list under the text field
    popup: editable ? editList : nativeList

    property T.Popup editList: Desktop.Menu {
        y: controlRoot.height
        implicitWidth: {
            let max = 0;
            for (let i = 0; i < count; i++) {
                max = Math.max(max, itemAt(i).implicitWidth);
            }
            return max + leftPadding + rightPadding;
        }
        Repeater {
            id: repeater
            model: controlRoot.delegateModel
        }
    }

    // ReBreeze: passes the opening on to the NativeMenu and closes at once
    property T.Popup nativeList: T.Popup {
        width: 0
        height: 0
        padding: 0
        modal: false
        dim: false
        background: null
        enter: null
        exit: Transition {}
        onAboutToShow: Qt.callLater(() => {
            close();
            controlRoot.openNativeList();
        })
    }
    // the open list (tests)
    readonly property alias nativeMenu: listMenu
    NativeMenu {
        id: listMenu
        minimumWidth: controlRoot.width
        onTriggered: id => {
            const i = Number(id);
            if (i !== controlRoot.currentIndex) {
                controlRoot.currentIndex = i;
                controlRoot.activated(i);
            }
            controlRoot.forceActiveFocus();
        }
    }
    function openNativeList() {
        const entries = [];
        const icons = [];
        for (let i = 0; i < count; ++i) icons.push(iconAt(i));
        // with icons the icon takes the place of the round mark (a menu
        // shows one or the other); the chosen entry is bold instead
        const withIcons = icons.some(icon => icon !== "");
        for (let i = 0; i < count; ++i)
            entries.push(withIcons ? { id: String(i), text: textAt(i), icon: icons[i], bold: i === currentIndex }
                                   : { id: String(i), text: textAt(i), radio: "choice", checked: i === currentIndex });
        listMenu.currentId = String(currentIndex);
        // the chosen entry opens over the box (menu padding: 4 px)
        listMenu.popup(controlRoot, -4, -4, entries);
    }
}
