# ReBreeze widget style: Breeze for Qt widget apps, with dialogs in the
# Windows 11 look (button row in a footer band, accent-coloured main
# button). A QProxyStyle around Breeze (or the style named in kdeglobals
# [ReBreeze] BaseWidgetStyle), see docs/theme.md.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-widgetstyle VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets)
find_package(KF6 REQUIRED COMPONENTS Config)
# only for the test program (KPasswordDialog, KNewPasswordDialog)
find_package(KF6WidgetsAddons QUIET)

add_library(rebreeze-widgetstyle MODULE
    src/plugin.cpp
    src/rebreezestyle.cpp src/rebreezestyle.h
)
set_target_properties(rebreeze-widgetstyle PROPERTIES
    OUTPUT_NAME rebreeze6
    PREFIX ""
    # the tests find it with QT_PLUGIN_PATH=<build>/plugins
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/plugins/styles
)
target_link_libraries(rebreeze-widgetstyle PRIVATE Qt6::Widgets KF6::ConfigCore)
install(TARGETS rebreeze-widgetstyle DESTINATION ${KDE_INSTALL_QTPLUGINDIR}/styles)

# tests/run.sh: opens dialogs in light and dark and checks them
add_executable(rebreeze-widgetstyle-test tests/stylestest.cpp)
target_link_libraries(rebreeze-widgetstyle-test PRIVATE Qt6::Widgets KF6::ConfigCore)
if(KF6WidgetsAddons_FOUND)
    target_link_libraries(rebreeze-widgetstyle-test PRIVATE KF6::WidgetsAddons)
    target_compile_definitions(rebreeze-widgetstyle-test PRIVATE HAVE_KWIDGETSADDONS)
endif()
