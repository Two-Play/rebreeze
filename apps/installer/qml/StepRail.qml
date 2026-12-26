/*
    The steps of the assistant on the left: the app badge, then one entry
    per page with its number, a tick once it is behind. Pages up to the
    furthest one reached can be opened again; while installing none.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

ColumnLayout {
    id: rail

    property var pages: []
    property int current: 0
    property int reached: 0
    property bool locked: false
    signal pageClicked(int index)

    spacing: 2

    SidebarHeader {
        title: i18n("ReBreeze Setup")
        subtitle: Installer.system.plasma ? i18n("Plasma %1", Installer.system.plasma) : i18n("KDE Plasma")
        iconName: "system-software-install"
    }

    Repeater {
        model: rail.pages
        delegate: NavItem {
            id: entry
            required property var modelData
            required property int index
            readonly property bool behind: index < rail.current || (rail.locked && Installer.finished && index === rail.current)
            objectName: "step-" + modelData.id
            text: modelData.name
            iconName: behind ? "checkmark" : modelData.icon
            selected: index === rail.current
            enabled: !rail.locked && index <= rail.reached
            opacity: enabled || selected ? 1 : 0.55
            onClicked: rail.pageClicked(index)
            Accessible.name: text
            Accessible.description: i18n("Step %1 of %2", index + 1, rail.pages.length) + (behind ? ", " + i18n("done") : "")
            QQC2.Label {
                text: entry.index + 1
                color: Style.subText
                font: Kirigami.Theme.smallFont
            }
        }
    }

    Item { Layout.fillHeight: true }

    QQC2.Label {
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.largeSpacing
        wrapMode: Text.Wrap
        color: Style.subText
        font: Kirigami.Theme.smallFont
        text: i18n("Everything goes to your home folder; no administrator password is needed. Remove it again at any time with this assistant.")
    }
}
