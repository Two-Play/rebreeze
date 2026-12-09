# ReBreeze Media Player: music and videos in the look of the other ReBreeze
# apps, laid out like the Windows 11 media player.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# Playback is QtMultimedia, used only from QML ("import QtMultimedia"): the
# build needs no QtMultimedia headers, the program needs the QtMultimedia
# QML module at run time (qt6-qtmultimedia).
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-mediaplayer VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Concurrent Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n FileMetaData KIO WindowSystem)

qt_add_executable(rebreeze-mediaplayer
    src/main.cpp
    src/app.cpp src/app.h
    src/config.cpp src/config.h
    src/library.cpp src/library.h
    src/mpris.cpp src/mpris.h
)

qt_add_resources(rebreeze-mediaplayer "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Player.qml
        qml/Sidebar.qml
        qml/PlayerBar.qml
        qml/NowPlaying.qml
        qml/HomePage.qml
        qml/MusicPage.qml
        qml/VideosPage.qml
        qml/QueuePage.qml
        qml/SettingsPage.qml
        qml/SongRow.qml
        qml/MediaTile.qml
        qml/CoverArt.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-mediaplayer)

target_link_libraries(rebreeze-mediaplayer PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Concurrent Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::FileMetaData KF6::KIOCore KF6::KIOGui KF6::WindowSystem
)

install(TARGETS rebreeze-mediaplayer ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.mediaplayer.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.mediaplayer.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.mediaplayer.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.mediaplayer.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-mediaplayer.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-mediaplayer.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
