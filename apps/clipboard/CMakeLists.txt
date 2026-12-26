# ReBreeze Clipboard: two small popups of the desktop, the clipboard history
# (Meta+V, on Klipper's own history) and an emoji picker (Meta+.).
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./clipboard.sh run | install | enable | disable | uninstall | test
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-clipboard VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n WindowSystem GuiAddons)
find_package(PkgConfig REQUIRED)
pkg_check_modules(WaylandClient REQUIRED IMPORTED_TARGET wayland-client)
find_program(WAYLAND_SCANNER wayland-scanner REQUIRED)

# KWin's fake-input protocol (protocols/fake-input.xml, from
# plasma-wayland-protocols): the keys that paste into the focused window
set(FAKE_XML ${CMAKE_CURRENT_SOURCE_DIR}/protocols/fake-input.xml)
set(FAKE_H ${CMAKE_CURRENT_BINARY_DIR}/fake-input-client-protocol.h)
set(FAKE_C ${CMAKE_CURRENT_BINARY_DIR}/fake-input-protocol.c)
add_custom_command(OUTPUT ${FAKE_H} COMMAND ${WAYLAND_SCANNER} client-header ${FAKE_XML} ${FAKE_H} DEPENDS ${FAKE_XML})
add_custom_command(OUTPUT ${FAKE_C} COMMAND ${WAYLAND_SCANNER} private-code ${FAKE_XML} ${FAKE_C} DEPENDS ${FAKE_XML})

qt_add_executable(rebreeze-clipboard
    src/main.cpp
    src/emoji.cpp src/emoji.h
    src/history.cpp src/history.h
    src/paster.cpp src/paster.h
    src/popup.cpp src/popup.h
    src/shortcuts.cpp src/shortcuts.h
    ${FAKE_H} ${FAKE_C}
)
target_include_directories(rebreeze-clipboard PRIVATE ${CMAKE_CURRENT_BINARY_DIR})

qt_add_resources(rebreeze-clipboard "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/HistoryPage.qml
        qml/EmojiPage.qml
        qml/IconButton.qml
)

find_package(ReBreezeUi 1.0 REQUIRED)
rebreeze_ui_app(rebreeze-clipboard)

target_link_libraries(rebreeze-clipboard PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::WindowSystem KF6::GuiAddons
    PkgConfig::WaylandClient
)

if(REBREEZE_TEST_HOOKS)
    target_sources(rebreeze-clipboard PRIVATE src/testtools.cpp src/testtools.h)
endif()

install(TARGETS rebreeze-clipboard ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the desktop file (the shortcuts, and KWin's permission to paste) is
# written by clipboard.sh: it needs the program's full path

# German translation
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-clipboard.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-clipboard.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
