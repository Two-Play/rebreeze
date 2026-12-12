# ReBreeze Store: find, install, update and remove apps in the look of the
# other ReBreeze apps (like the Windows 11 Store). Reads the AppStream
# catalogues of Flathub and the distribution itself; installs through
# PackageKit (D-Bus) and the flatpak tool.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-store VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n KIO Service StatusNotifierItem WindowSystem)
find_package(ZLIB REQUIRED)

qt_add_executable(rebreeze-store
    src/main.cpp
    src/catalog.cpp src/catalog.h
    src/store.cpp src/store.h
    src/notifier.cpp src/notifier.h
    src/updatepolicy.cpp src/updatepolicy.h
)

qt_add_resources(rebreeze-store "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Sidebar.qml
        qml/HomePage.qml
        qml/BrowsePage.qml
        qml/AppPage.qml
        qml/InstalledPage.qml
        qml/UpdatesPage.qml
        qml/AppCard.qml
        qml/AppRow.qml
        qml/UpdateRow.qml
        qml/ActionButton.qml
        qml/WhenMenu.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-store)

target_link_libraries(rebreeze-store PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::KIOGui KF6::Service KF6::StatusNotifierItem KF6::WindowSystem
    ZLIB::ZLIB
)

install(TARGETS rebreeze-store ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.store.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.store.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.store.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.store.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# the update watcher in the tray, started with the session (store.sh
# copies it to ~/.config/autostart: an install to ~/.local would put it
# under ~/.local/etc/xdg, where no session looks)
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.store.notifier.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.store.notifier.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.store.notifier.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.store.notifier.desktop DESTINATION ${KDE_INSTALL_AUTOSTARTDIR})
# also as an application (hidden, NoDisplay): the desktop portal looks the
# notifier up there by its name
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.store.notifier.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-store.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-store.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
