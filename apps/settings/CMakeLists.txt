# ReBreeze Settings: own settings app in the ReBreeze look.
# Own pages for every setting KDE's settings modules (KCMs) offer; no KDE
# module is embedded or started.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-settings VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2 PrintSupport)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n Service)

# every source and page in src/ and qml/: new pages and helpers need no
# change here (helpers register themselves, see src/registry.h)
file(GLOB settings_sources CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/src/*.cpp ${CMAKE_CURRENT_SOURCE_DIR}/src/*.h)
file(GLOB settings_pages RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/qml/*.qml)
qt_add_executable(rebreeze-settings ${settings_sources})
# the update settings, the restart that is due and the store's state:
# shared with the store (one place for the keys Discover and the store read)
target_sources(rebreeze-settings PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../store/src/updatepolicy.cpp ${CMAKE_CURRENT_SOURCE_DIR}/../store/src/updatepolicy.h)
target_include_directories(rebreeze-settings PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../store/src)
qt_add_resources(rebreeze-settings "qml"
    PREFIX "/"
    FILES ${settings_pages}
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-settings)

target_link_libraries(rebreeze-settings PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::PrintSupport
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
    KF6::Service
)

install(TARGETS rebreeze-settings ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.settings.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.settings.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.settings.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.settings.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-settings.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-settings.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
