# ReBreeze Settings: own settings app in the ReBreeze look.
# Own pages for frequent settings; every other KDE settings module (KCM)
# is embedded in the same frame.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-settings VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n KCMUtils Service)

qt_add_executable(rebreeze-settings
    src/main.cpp
    src/catalog.cpp src/catalog.h
    src/modulehost.cpp src/modulehost.h
    src/desktop.cpp src/desktop.h
    src/pointer.cpp src/pointer.h
    src/gamepads.cpp src/gamepads.h
    src/sys.cpp src/sys.h
)

qt_add_resources(rebreeze-settings "qml"
    PREFIX "/"
    FILES
        qml/AboutPage.qml
        qml/SoundThemePage.qml
        qml/HistoryPage.qml
        qml/UpdatesPage.qml
        qml/SessionPage.qml
        qml/SearchSettingsPage.qml
        qml/ScreenEdgesPage.qml
        qml/WindowsPage.qml
        qml/ExpanderCard.qml
        qml/ProxyPage.qml
        qml/MediaPage.qml
        qml/FoldersPage.qml
        qml/WebShortcutsPage.qml
        qml/VirtualKeyboardPage.qml
        qml/RemoteDesktopPage.qml
        qml/FeedbackPage.qml
        qml/EffectsPage.qml
        qml/DayNightPage.qml
        qml/SplashPage.qml
        qml/ServicesPage.qml
        qml/WalletPage.qml
        qml/ActivitiesPage.qml
        qml/BehaviorPage.qml
        qml/AccessibilityPage.qml
        qml/AccountPage.qml
        qml/BluetoothPage.qml
        qml/CategoryPage.qml
        qml/ComboCard.qml
        qml/ControllerPage.qml
        qml/DefaultAppsPage.qml
        qml/AutostartPage.qml
        qml/FileSearchPage.qml
        qml/FileTypesPage.qml
        qml/DateTimePage.qml
        qml/DeviceTile.qml
        qml/DisplayPage.qml
        qml/FontsPage.qml
        qml/KeyboardPage.qml
        qml/KWinScriptsPage.qml
        qml/LockScreenPage.qml
        qml/Main.qml
        qml/ModulePage.qml
        qml/MousePage.qml
        qml/MultitaskingPage.qml
        qml/Nav.qml
        qml/NetworkPage.qml
        qml/NightLightPage.qml
        qml/NotificationsPage.qml
        qml/OwnPage.qml
        qml/PageHeader.qml
        qml/PersonalizationPage.qml
        qml/PowerPage.qml
        qml/PrintersPage.qml
        qml/RegionPage.qml
        qml/SearchPage.qml
        qml/SectionLabel.qml
        qml/SettingCard.qml
        qml/ShortcutsPage.qml
        qml/Sidebar.qml
        qml/SoundPage.qml
        qml/Style.qml
        qml/SwitchCard.qml
        qml/SystemPage.qml
        qml/ThemesPage.qml
        qml/WallpaperPage.qml
        qml/WheelGuard.qml
        qml/WindowRulesPage.qml
)

target_link_libraries(rebreeze-settings PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
    KF6::KCMUtilsCore KF6::KCMUtilsQuick KF6::Service
)

install(TARGETS rebreeze-settings ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES org.kde.rebreeze.settings.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-settings.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-settings.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
