# ReBreeze Task Manager: running apps, processor, memory, drives, network,
# graphics cards, NPUs, battery, temperatures and fans in the look of the
# ReBreeze settings app; warns when the memory is almost full.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-taskmanager VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Network Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n Service)

qt_add_executable(rebreeze-taskmanager
    src/main.cpp
    src/procscan.cpp src/procscan.h
    src/appinfo.cpp src/appinfo.h
    src/processmodel.cpp src/processmodel.h
    src/procdetails.cpp src/procdetails.h
    src/system.cpp src/system.h
    src/watcher.cpp src/watcher.h
    src/launchfailure.cpp src/launchfailure.h
    src/launchwatcher.cpp src/launchwatcher.h
    src/hardware.cpp src/hardware.h
    src/gpuprocs.cpp src/gpuprocs.h
    src/sensors.cpp src/sensors.h src/sysfs.h
)

qt_add_resources(rebreeze-taskmanager "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Sidebar.qml
        qml/ProcessesPage.qml
        qml/ProcessRow.qml
        qml/DetailsDialog.qml
        qml/PerformancePage.qml
        qml/SettingsPage.qml
        qml/Graph.qml
        qml/DeviceTab.qml
        qml/Fact.qml
        qml/MemoryBanner.qml
        qml/GraphColors.qml
        qml/BigValue.qml
        qml/DetailHead.qml
        qml/Caption.qml
        qml/Facts.qml
        qml/DetailList.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
find_package(ReBreezeUi 1.0 REQUIRED)
rebreeze_ui_app(rebreeze-taskmanager)

target_link_libraries(rebreeze-taskmanager PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::Service
)

install(TARGETS rebreeze-taskmanager ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.taskmanager.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.taskmanager.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.taskmanager.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.taskmanager.desktop DESTINATION ${KDE_INSTALL_APPDIR})
# Ctrl+Shift+Esc as the default shortcut (kglobalaccel reads this folder)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.taskmanager.desktop DESTINATION ${KDE_INSTALL_DATADIR}/kglobalaccel)
# the RAM watcher's autostart entry goes to ~/.config/autostart (taskmanager.sh)

# tests: ctest --test-dir <build folder>
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        # Async comes from the shared library
        add_executable(launchfailuretest tests/launchfailuretest.cpp src/launchfailure.cpp)
        target_include_directories(launchfailuretest PRIVATE src)
        target_link_libraries(launchfailuretest PRIVATE ReBreeze::Ui Qt6::Core Qt6::DBus Qt6::Concurrent Qt6::Test KF6::I18n)
        add_test(NAME launchfailure COMMAND launchfailuretest)
        add_executable(gpuprocstest tests/gpuprocstest.cpp src/gpuprocs.cpp src/gpuprocs.h)
        target_include_directories(gpuprocstest PRIVATE src)
        target_link_libraries(gpuprocstest PRIVATE Qt6::Core Qt6::Test)
        add_test(NAME gpuprocs COMMAND gpuprocstest)
        add_executable(sensorstest tests/sensorstest.cpp src/sensors.cpp src/sensors.h src/sysfs.h)
        target_include_directories(sensorstest PRIVATE src)
        target_link_libraries(sensorstest PRIVATE Qt6::Core Qt6::Test KF6::I18n)
        add_test(NAME sensors COMMAND sensorstest)
        target_compile_definitions(sensorstest PRIVATE FAKEROOT_SCRIPT="${CMAKE_CURRENT_SOURCE_DIR}/tests/fakeroot.sh")
        foreach(t signals priority)
            add_executable(${t}test tests/${t}test.cpp src/processmodel.cpp src/processmodel.h
                                    src/procdetails.cpp src/procdetails.h
                                    src/appinfo.cpp src/appinfo.h src/procscan.cpp src/procscan.h)
            # ReBreeze::TestHooks: testhooks.h (the elevation helper of the tests)
            target_include_directories(${t}test PRIVATE src)
            target_link_libraries(${t}test PRIVATE ReBreeze::TestHooks Qt6::Core Qt6::Gui Qt6::Test KF6::I18n KF6::Service KF6::CoreAddons)
            add_test(NAME ${t} COMMAND ${t}test)
            set_tests_properties(${t} PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
        endforeach()
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-taskmanager.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-taskmanager.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
