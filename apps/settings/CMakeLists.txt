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
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n KCMUtils)

qt_add_executable(rebreeze-settings
    src/main.cpp
    src/catalog.cpp src/catalog.h
    src/modulehost.cpp src/modulehost.h
    src/desktop.cpp src/desktop.h
    src/pointer.cpp src/pointer.h
    src/gamepads.cpp src/gamepads.h
)

qt_add_resources(rebreeze-settings "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Sidebar.qml
        qml/CategoryPage.qml
        qml/ControllerPage.qml
        qml/DeviceTile.qml
        qml/ModulePage.qml
        qml/MousePage.qml
        qml/PageHeader.qml
        qml/PersonalizationPage.qml
        qml/SearchPage.qml
        qml/SettingCard.qml
        qml/SoundPage.qml
        qml/Style.qml
)

target_link_libraries(rebreeze-settings PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
    KF6::KCMUtilsCore KF6::KCMUtilsQuick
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
