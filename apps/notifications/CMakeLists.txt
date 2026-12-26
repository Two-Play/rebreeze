# ReBreeze Notifications: the notification popups of the desktop in the
# ReBreeze look, in place of Plasma's (org.freedesktop.Notifications).
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./notifications.sh run | install | uninstall | test
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-notifications VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n Service WindowSystem StatusNotifierItem)

qt_add_executable(rebreeze-notifications
    src/main.cpp
    src/server.cpp src/server.h
    src/tools.cpp src/tools.h
    src/tray.cpp src/tray.h
)

qt_add_resources(rebreeze-notifications "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Toast.qml
        qml/Centre.qml
        qml/HistoryItem.qml
)

include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-notifications)

target_link_libraries(rebreeze-notifications PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::Service KF6::WindowSystem KF6::StatusNotifierItem
)

install(TARGETS rebreeze-notifications ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})

# German translation
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-notifications.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-notifications.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
