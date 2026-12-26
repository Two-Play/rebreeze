# ReBreeze.Ui: the building blocks all ReBreeze apps share (colours,
# cards, navigation, page titles), so they look like one family.
#
#   include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
#   rebreeze_add_ui(my-target)
#
# The files go into the app's resources under qrc:/qt/qml/ReBreeze/Ui,
# a folder the QML engine searches by default: "import ReBreeze.Ui" works
# without any registration in C++.
#
# A small C++ part comes along (ReBreeze.Ui.Native): Glass, the shared
# see-through/blur setting, and WindowGlass, which asks KWin to blur behind
# a window, Palette, the accent colour of the colour scheme, Icons, which tells single-colour icons from colourful ones, and
# NativeMenu, the context and drop-down menu of all apps (a real QMenu: the
# app needs a QApplication). For C++ only: Async (async.h), programs, D-Bus
# calls and worker functions whose result comes later to a callback.
#
# ReBreeze.Style is a Qt Quick Controls style on top of KDE's desktop style:
# buttons fill softly on hover instead of an outline, drop-down boxes open a
# NativeMenu. Apps select it with Glass::applyControlStyle(), which takes
# KDE's plain desktop style instead if the user chose that in the settings.
# It registers itself when the app starts.
#
# SPDX-License-Identifier: GPL-2.0-or-later

# Test switches (src/testhooks.h): only with -DREBREEZE_TEST_HOOKS=ON, the
# test build of tools/build.sh. A normal (installed) build ignores
# REBREEZE_<APP>_TEST and the like; their names are not even in the binary.
# For every target of the app's folder, also the unit tests.
option(REBREEZE_TEST_HOOKS "Test switches (REBREEZE_<APP>_TEST, …): only for the test build, never install it" OFF)
if(REBREEZE_TEST_HOOKS)
    add_compile_definitions(REBREEZE_TEST_HOOKS)
    message(STATUS "ReBreeze: test build (REBREEZE_TEST_HOOKS=ON) – not for installing")
endif()

set(REBREEZE_UI_DIR ${CMAKE_CURRENT_LIST_DIR}/ReBreeze/Ui)
set(REBREEZE_UI_SRC ${CMAKE_CURRENT_LIST_DIR}/src)
set(REBREEZE_STYLE_DIR ${CMAKE_CURRENT_LIST_DIR}/ReBreeze/Style)
find_package(Qt6 REQUIRED COMPONENTS Widgets DBus Concurrent QuickControls2)
find_package(KF6 REQUIRED COMPONENTS Config WindowSystem)

function(rebreeze_add_ui target)
    file(GLOB qml_files ${REBREEZE_UI_DIR}/*.qml)
    set(files ${REBREEZE_UI_DIR}/qmldir ${qml_files})
    foreach(f ${files})
        get_filename_component(name ${f} NAME)
        set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${name})
    endforeach()
    qt_add_resources(${target} "rebreeze_ui"
        PREFIX "/qt/qml/ReBreeze/Ui"
        FILES ${files}
    )
    file(GLOB style_files ${REBREEZE_STYLE_DIR}/*.qml)
    set(style_files ${REBREEZE_STYLE_DIR}/qmldir ${style_files})
    foreach(f ${style_files})
        get_filename_component(name ${f} NAME)
        set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${name})
    endforeach()
    qt_add_resources(${target} "rebreeze_style"
        PREFIX "/qt/qml/ReBreeze/Style"
        FILES ${style_files}
    )
    target_sources(${target} PRIVATE ${REBREEZE_UI_SRC}/glass.cpp ${REBREEZE_UI_SRC}/glass.h
                                     ${REBREEZE_UI_SRC}/icons.cpp ${REBREEZE_UI_SRC}/icons.h
                                     ${REBREEZE_UI_SRC}/palette.cpp ${REBREEZE_UI_SRC}/palette.h
                                     ${REBREEZE_UI_SRC}/nativemenu.cpp ${REBREEZE_UI_SRC}/nativemenu.h
                                     ${REBREEZE_UI_SRC}/async.cpp ${REBREEZE_UI_SRC}/async.h
                                     ${REBREEZE_UI_SRC}/testhooks.h)
    target_include_directories(${target} PRIVATE ${REBREEZE_UI_SRC})
    target_link_libraries(${target} PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Widgets Qt6::DBus Qt6::Concurrent KF6::ConfigCore KF6::WindowSystem)
    # re-run cmake when a file is added to the module
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${REBREEZE_UI_DIR} ${REBREEZE_STYLE_DIR})
endfunction()
