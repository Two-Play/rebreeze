/*
    Footer, a darker strip as in Windows 11: the user (avatar and name; click
    for account settings, lock, switch user, log out) on the left and the
    power button (sleep, hibernate, restart, shut down) on the right.
    The session actions come from Plasma's SystemModel, so only what the
    system allows is offered, and Plasma's own confirmation settings apply.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.coreaddons as KCoreAddons

Rectangle {
    id: footer

    implicitHeight: Kirigami.Units.gridUnit * 3.4
    color: root.darkTheme ? Qt.alpha("black", 0.22) : Qt.alpha(Kirigami.Theme.textColor, 0.04)

    function focusFirst() { userButton.forceActiveFocus(); }
    function focusLast() { powerButton.forceActiveFocus(); }

    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
    }

    KCoreAddons.KUser {
        id: kuser
    }

    // session actions by id: lock-screen, logout, save-session, switch-user,
    // suspend, hibernate, reboot, shutdown
    Instantiator {
        id: systemEntries
        model: root.systemModel
        delegate: QtObject {
            required property int index
            required property var model
            readonly property string entryId: model.favoriteId || ""
            readonly property string text: model.display || ""
            readonly property var icon: model.decoration
            readonly property bool disabled: model.disabled === true
        }
    }
    function sessionEntries(ids) {
        const out = [];
        ids.forEach(id => {
            for (let i = 0; i < systemEntries.count; ++i) {
                const e = systemEntries.objectAt(i);
                if (e && e.entryId === id && !e.disabled) {
                    const row = e.index;
                    out.push({ text: e.text, icon: e.icon, run: () => {
                        root.expanded = false;
                        root.systemModel.trigger(row, "", null);
                    } });
                }
            }
        });
        return out;
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }
    function openAccountSettings() {
        // the apps are in ~/.local/bin, often not in the PATH of Plasma
        executable.connectSource("PATH=\"$HOME/.local/bin:$PATH\"; rebreeze-settings kcm_users || systemsettings kcm_users");
        root.expanded = false;
    }

    function showUserMenu() {
        const entries = [{ text: i18n("Change account settings"), icon: "system-users-symbolic", run: () => footer.openAccountSettings() }]
            .concat(sessionEntries(["lock-screen", "switch-user", "logout"]));
        actionMenu.show(userButton, 0, -Kirigami.Units.smallSpacing, entries, [], null);
    }
    function showPowerMenu() {
        const entries = sessionEntries(["suspend", "hibernate", "reboot", "shutdown"]);
        actionMenu.show(powerButton, 0, -Kirigami.Units.smallSpacing, entries, [], null);
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: menu.pad + Kirigami.Units.largeSpacing * 2
        anchors.rightMargin: menu.pad + Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.largeSpacing

        // ── user ─────────────────────────────────────────────────────────
        Rectangle {
            id: userButton
            Layout.preferredHeight: Kirigami.Units.gridUnit * 2.4
            Layout.preferredWidth: Math.min(userRow.implicitWidth + Kirigami.Units.largeSpacing * 2,
                                            footer.width * 0.6)
            radius: Kirigami.Units.cornerRadius + 2
            color: userArea.pressed ? root.pressFill : userArea.containsMouse ? root.hoverFill : "transparent"
            border.width: activeFocus ? 2 : 0
            border.color: root.accent
            activeFocusOnTab: true
            Accessible.role: Accessible.ButtonMenu
            Accessible.name: kuser.fullName || kuser.loginName

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Space: case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Menu:
                    footer.showUserMenu();
                    event.accepted = true;
                    return;
                case Qt.Key_Right: case Qt.Key_Tab:
                    powerButton.forceActiveFocus();
                    event.accepted = true;
                    return;
                case Qt.Key_Up: case Qt.Key_Backtab: case Qt.Key_Escape:
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (menu.typeToSearch(event))
                    event.accepted = true;
            }

            RowLayout {
                id: userRow
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.largeSpacing
                anchors.rightMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Avatar {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    source: kuser.faceIconUrl
                    name: kuser.fullName || kuser.loginName
                    cache: false
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: kuser.fullName || kuser.loginName
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
            MouseArea {
                id: userArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: footer.showUserMenu()
            }
        }

        Item { Layout.fillWidth: true }

        // ── power ────────────────────────────────────────────────────────
        Rectangle {
            id: powerButton
            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.4
            Layout.preferredHeight: Layout.preferredWidth
            radius: Kirigami.Units.cornerRadius + 2
            color: powerArea.pressed ? root.pressFill : powerArea.containsMouse ? root.hoverFill : "transparent"
            border.width: activeFocus ? 2 : 0
            border.color: root.accent
            activeFocusOnTab: true
            Accessible.role: Accessible.ButtonMenu
            Accessible.name: i18n("Power")

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Space: case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Menu:
                    footer.showPowerMenu();
                    event.accepted = true;
                    return;
                case Qt.Key_Left: case Qt.Key_Backtab:
                    userButton.forceActiveFocus();
                    event.accepted = true;
                    return;
                case Qt.Key_Up: case Qt.Key_Tab: case Qt.Key_Escape:
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (menu.typeToSearch(event))
                    event.accepted = true;
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.smallMedium
                height: width
                source: "system-shutdown-symbolic"
                isMask: true
                color: Kirigami.Theme.textColor
            }
            MouseArea {
                id: powerArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: footer.showPowerMenu()
            }
            PlasmaComponents3.ToolTip.text: i18n("Power")
            PlasmaComponents3.ToolTip.visible: powerArea.containsMouse
            PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }
}
