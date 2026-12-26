/*
    Configuration page "General". The cfg_ properties are bound to the keys of
    contents/config/main.xml by Plasma; "Apply" writes them back.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.iconthemes as KIconThemes

KCM.SimpleKCM {
    id: page

    property string cfg_icon
    property string cfg_iconDefault: "start-here-kde-symbolic"
    property alias cfg_allAppsByCategory: byCategory.checked
    property bool cfg_allAppsByCategoryDefault: false
    property alias cfg_showRecommended: showRecommended.checked
    property bool cfg_showRecommendedDefault: true
    // pinned apps are changed in the menu itself
    property var cfg_pinned
    property var cfg_pinnedDefault

    KIconThemes.IconDialog {
        id: iconDialog
        onIconNameChanged: iconName => { if (iconName) page.cfg_icon = iconName; }
    }

    Kirigami.FormLayout {
        QQC2.Button {
            id: iconButton
            Kirigami.FormData.label: i18n("Panel button:")
            implicitWidth: implicitHeight
            icon.name: page.cfg_icon || page.cfg_iconDefault
            icon.width: Kirigami.Units.iconSizes.medium
            icon.height: Kirigami.Units.iconSizes.medium
            Accessible.name: i18n("Choose icon")
            QQC2.ToolTip.text: i18n("Choose icon")
            QQC2.ToolTip.visible: hovered
            onClicked: iconDialog.open()
        }

        QQC2.CheckBox {
            id: byCategory
            Kirigami.FormData.label: i18n("All apps:")
            text: i18n("Group by category instead of A to Z")
        }

        QQC2.CheckBox {
            id: showRecommended
            Kirigami.FormData.label: i18n("Recommended:")
            text: i18n("Show recently used files")
        }
    }
}
