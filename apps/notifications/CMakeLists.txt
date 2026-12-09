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
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n Service WindowSystem)

qt_add_executable(rebreeze-notifications
    src/main.cpp
    src/server.cpp src/server.h
    src/tools.cpp src/tools.h
)

qt_add_resources(rebreeze-notifications "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Toast.qml
)

include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-notifications)

target_link_libraries(rebreeze-notifications PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::Service KF6::WindowSystem
)

install(TARGETS rebreeze-notifications ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
