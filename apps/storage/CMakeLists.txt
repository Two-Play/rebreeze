# ReBreeze Storage: what takes space on the disks (each disk's used and
# free space, a breakdown by category, the largest files and folders) and
# a safe clean-up: every category shows its size, an explanation and a
# safe choice, and asks before anything is removed. Btrfs snapshots,
# logs, the package cache, old kernels and crash reports go through
# polkit (pkexec). An automatic clean-up and the low-space warning run
# from a systemd user timer (rebreeze-storage --auto).
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./storage.sh run | install | uninstall | test
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-storage VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Concurrent Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps; also the
# test switches (REBREEZE_TEST_HOOKS, src/testhooks.h) for every target here
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)

# measuring and cleaning, shared by the app and the unit test
add_library(storagecore STATIC
    src/sys.cpp src/sys.h
    src/scan.cpp src/scan.h
    src/cleaners.cpp src/cleaners.h
    src/autoclean.cpp src/autoclean.h
)
target_include_directories(storagecore PUBLIC src ${REBREEZE_UI_SRC})
target_link_libraries(storagecore PUBLIC Qt6::Core Qt6::DBus KF6::ConfigCore KF6::CoreAddons KF6::I18n)

qt_add_executable(rebreeze-storage
    src/main.cpp
    src/storage.cpp src/storage.h
)
# the window tests' helpers: only in a test build
if(REBREEZE_TEST_HOOKS)
    target_sources(rebreeze-storage PRIVATE src/testtools.h)
endif()

file(GLOB storage_pages RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/qml/*.qml)
qt_add_resources(rebreeze-storage "qml"
    PREFIX "/"
    FILES ${storage_pages}
)

rebreeze_add_ui(rebreeze-storage)

target_link_libraries(rebreeze-storage PRIVATE
    storagecore
    Qt6::Core Qt6::Concurrent Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
)

install(TARGETS rebreeze-storage ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.storage.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.storage.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.storage.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.storage.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: tests/run.sh unit <build>/storagetest (a throw-away session);
# only in a test build: without the test switches it would see the real
# system (its tools, /var, pkexec)
if(BUILD_TESTING AND REBREEZE_TEST_HOOKS)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(storagetest tests/storagetest.cpp)
        target_link_libraries(storagetest PRIVATE storagecore Qt6::Test)
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-storage.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-storage.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
