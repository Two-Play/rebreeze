# ReBreeze Glass: a KWin effect plugin (see docs/glass-effect.md).
#
# KWin's effect interface is not stable: the plugin is built against the
# development files of one KWin version and only loaded by that version.
# The version is written next to the plugin (kwin-version) and glass.sh
# refuses to install the plugin for another one.
cmake_minimum_required(VERSION 3.20)
project(rebreeze-glass VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

# not an error, so that a machine without them says so plainly
find_package(KWin QUIET)
if(NOT KWin_FOUND)
    message(FATAL_ERROR "The KWin development files were not found (Fedora: kwin-devel, also libepoxy-devel, libdrm-devel, kdecoration-devel). ReBreeze Glass cannot be built without them.")
endif()
# Widgets: KWin::kwin names Qt6::Widgets in its link interface, but KWin's
# own package file does not look for it (KWin 6.8.4); without it the
# configuration ends with "target was not found"
find_package(Qt6 REQUIRED COMPONENTS Core Gui DBus Widgets)
find_package(KF6 REQUIRED COMPONENTS Config CoreAddons WindowSystem)
find_package(KDecoration3 REQUIRED)

add_library(rebreezeglass MODULE
    glass.cpp
    glass.h
    glasscolor.h
    glass.qrc
    main.cpp
)
target_link_libraries(rebreezeglass PRIVATE
    KWin::kwin
    Qt6::Core
    Qt6::Gui
    Qt6::DBus
    KF6::ConfigCore
    KF6::ConfigGui
    KF6::CoreAddons
    KDecoration3::KDecoration
)
# KWin looks for effects in <plugin path>/kwin/effects/plugins; the build
# folder has the same layout, so the tests load the plugin from it
set_target_properties(rebreezeglass PROPERTIES
    PREFIX ""
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/plugins/kwin/effects/plugins"
)
install(TARGETS rebreezeglass DESTINATION ${KDE_INSTALL_PLUGINDIR}/kwin/effects/plugins)

# the KWin version this plugin is for
file(WRITE "${CMAKE_BINARY_DIR}/kwin-version" "${KWin_VERSION}\n")
install(FILES "${CMAKE_BINARY_DIR}/kwin-version" DESTINATION ${KDE_INSTALL_DATADIR}/rebreeze-glass)
# at sign-in: falls back to KWin's blur when KWin no longer loads the plugin
install(PROGRAMS rebreeze-glass-check DESTINATION ${KDE_INSTALL_BINDIR})
message(STATUS "ReBreeze Glass for KWin ${KWin_VERSION}")

# the test programs (tests/run.sh), with the repository's switch for test
# builds; never installed (tools/build.sh refuses a test build)
option(REBREEZE_TEST_HOOKS "Build the test programs of ReBreeze Glass" OFF)
if(REBREEZE_TEST_HOOKS)
    find_package(Qt6 REQUIRED COMPONENTS Widgets)
    add_executable(glass-test-client tests/client.cpp)
    target_link_libraries(glass-test-client PRIVATE Qt6::Widgets Qt6::DBus KF6::WindowSystem)
    target_include_directories(glass-test-client PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
    add_executable(glass-colortest tests/colortest.cpp)
    target_include_directories(glass-colortest PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
    target_link_libraries(glass-colortest PRIVATE Qt6::Gui)
endif()
