# ReBreeze 3D Viewer: look at 3D models (glTF/GLB, OBJ, STL, PLY, FBX, …),
# turn them around, light them and play their animations.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# Qt Quick 3D is used from QML only (QtQuick3D, QtQuick3D.AssetUtils,
# QtQuick3D.Helpers): building needs no headers of it, running needs the
# runtime package (qt6-qtquick3d, which brings assimp for the file formats).
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-modelviewer VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

# Test: key presses and clicks of tests/pages.qml (QTest drives the window)
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2 Test)
find_package(KF6 6.16 REQUIRED COMPONENTS CoreAddons Config I18n KIO)

qt_add_executable(rebreeze-modelviewer
    src/main.cpp
    src/viewer.cpp src/viewer.h
    src/modelstats.cpp src/modelstats.h
)

qt_add_resources(rebreeze-modelviewer "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/ModelView.qml
        qml/StartPage.qml
        qml/SidePane.qml
        qml/AnimationBar.qml
        qml/SettingsPage.qml
        qml/BarButton.qml
        qml/WindowButtons.qml
        qml/RoundedMask.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-modelviewer)

target_link_libraries(rebreeze-modelviewer PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Test
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
    KF6::KIOCore KF6::KIOGui KF6::KIOWidgets
    ${CMAKE_DL_LIBS}
)

install(TARGETS rebreeze-modelviewer ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.modelviewer.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.modelviewer.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.modelviewer.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.modelviewer.desktop DESTINATION ${KDE_INSTALL_APPDIR})
# PLY and FBX have no MIME type in shared-mime-info: ours, so that
# "Open with" offers the viewer for them too
install(FILES rebreeze-modelviewer-mime.xml DESTINATION ${KDE_INSTALL_MIMEDIR})

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-modelviewer.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-modelviewer.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
