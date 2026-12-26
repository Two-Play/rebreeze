/*
    Configuration pages of the plasmoid: one page "General".
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("General")
        icon: "preferences-desktop-plasma"
        source: "ConfigGeneral.qml"
    }
}
