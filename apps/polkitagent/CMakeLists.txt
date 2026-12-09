# ReBreeze polkit agent: the "administrator password" prompt of the
# session in the ReBreeze look, instead of KDE's
# polkit-kde-authentication-agent-1. Talks to polkitd with QtDBus and to
# polkit's helper directly (no polkit-qt needed).
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-polkit-agent VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Network Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons I18n GuiAddons)

qt_add_executable(rebreeze-polkit-agent
    src/main.cpp
    src/agent.cpp src/agent.h
    src/request.cpp src/request.h
    src/session.cpp src/session.h
    src/capslock.h
)

qt_add_resources(rebreeze-polkit-agent "qml"
    PREFIX "/"
    FILES
        qml/AuthDialog.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-polkit-agent)

target_link_libraries(rebreeze-polkit-agent PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::I18n KF6::I18nQml KF6::GuiAddons
)

install(TARGETS rebreeze-polkit-agent ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the icon and name of the dialog window (Wayland finds them by app id)
install(FILES org.kde.rebreeze.polkitagent.desktop DESTINATION ${KDE_INSTALL_APPDIR})
# replacing KDE's agent in the session is done by polkitagent.sh

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-polkit-agent.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-polkit-agent.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
