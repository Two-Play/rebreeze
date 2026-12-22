# ReBreeze Files: a file manager in the look of the ReBreeze settings app,
# laid out like the Windows 11 Explorer. Built on KIO, so every place
# Dolphin can open (trash, network, devices, search, recent files) works.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-files VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 DBus)
find_package(KF6 6.16 REQUIRED COMPONENTS CoreAddons Config I18n KIO Service Solid WindowSystem)
# optional: what files say about themselves (picture size, camera, artist, …)
# on the details page of the properties window
find_package(KF6FileMetaData QUIET)

qt_add_executable(rebreeze-files
    src/main.cpp
    src/foldermodel.cpp src/foldermodel.h
    src/places.cpp src/places.h
    src/files.cpp src/files.h
    src/thumbnails.cpp src/thumbnails.h
    src/properties.cpp src/properties.h
    src/details.cpp src/details.h
    src/filemenuentries.cpp src/filemenuentries.h
    src/archives.cpp src/archives.h
    src/picker.cpp src/picker.h
    src/quickpreview.cpp src/quickpreview.h
)
if(KF6FileMetaData_FOUND)
    target_compile_definitions(rebreeze-files PRIVATE HAVE_FILEMETADATA=1)
    target_link_libraries(rebreeze-files PRIVATE KF6::FileMetaData)
else()
    target_compile_definitions(rebreeze-files PRIVATE HAVE_FILEMETADATA=0)
    message(STATUS "KF6FileMetaData not found: the details page shows no file contents (install kf6-kfilemetadata-devel)")
endif()

qt_add_resources(rebreeze-files "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/TabStrip.qml
        qml/BrowserTab.qml
        qml/TabPage.qml
        qml/BatchRenameWindow.qml
        qml/AddressBar.qml
        qml/CommandBar.qml
        qml/BarButton.qml
        qml/Sidebar.qml
        qml/FolderView.qml
        qml/FileContextMenu.qml
        qml/HomePage.qml
        qml/DetailsPane.qml
        qml/StatusBar.qml
        qml/FileIcon.qml
        qml/Look.qml
        qml/PropertiesWindow.qml
        qml/OperationsDialog.qml
        qml/Picker.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-files)

target_link_libraries(rebreeze-files PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::Service
    KF6::KIOCore KF6::KIOGui KF6::KIOWidgets KF6::KIOFileWidgets KF6::Solid KF6::WindowSystem
)

install(TARGETS rebreeze-files ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# with the full path: ~/.local/bin is often not in the session's PATH
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.files.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.files.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.files.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.files.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# the file picker for the desktop portal: D-Bus starts "rebreeze-files
# --portal" when xdg-desktop-portal asks for it. Installing these changes
# nothing yet: the portal only uses the picker once a portals.conf names it
# for org.freedesktop.impl.portal.FileChooser (./files.sh picker on).
configure_file(portal/org.freedesktop.impl.portal.desktop.rebreeze.service.in
               ${CMAKE_CURRENT_BINARY_DIR}/org.freedesktop.impl.portal.desktop.rebreeze.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.freedesktop.impl.portal.desktop.rebreeze.service DESTINATION ${KDE_INSTALL_DBUSSERVICEDIR})
install(FILES portal/rebreeze.portal DESTINATION ${KDE_INSTALL_DATADIR}/xdg-desktop-portal/portals)

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-files.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-files.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
