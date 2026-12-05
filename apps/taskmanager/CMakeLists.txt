# ReBreeze Task Manager: running apps, processor and memory in the look of
# the ReBreeze settings app; warns when the memory is almost full.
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
    src/system.cpp src/system.h
    src/watcher.cpp src/watcher.h
    src/hardware.cpp src/hardware.h
)

# building blocks shared with the settings app, so both look the same
set(SHARED Style.qml SettingCard.qml SwitchCard.qml SectionLabel.qml ComboCard.qml)
set(SHARED_FILES)
foreach(f ${SHARED})
    set(src ${CMAKE_CURRENT_SOURCE_DIR}/../settings/qml/${f})
    set_source_files_properties(${src} PROPERTIES QT_RESOURCE_ALIAS qml/${f})
    list(APPEND SHARED_FILES ${src})
endforeach()

qt_add_resources(rebreeze-taskmanager "qml"
    PREFIX "/"
    FILES
        ${SHARED_FILES}
        qml/Main.qml
        qml/Sidebar.qml
        qml/ProcessesPage.qml
        qml/ProcessRow.qml
        qml/PerformancePage.qml
        qml/SettingsPage.qml
        qml/Graph.qml
        qml/DeviceTab.qml
        qml/Fact.qml
        qml/MemoryBanner.qml
        qml/PageTitle.qml
)

target_link_libraries(rebreeze-taskmanager PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::Service
)

install(TARGETS rebreeze-taskmanager ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES org.kde.rebreeze.taskmanager.desktop DESTINATION ${KDE_INSTALL_APPDIR})
# Ctrl+Shift+Esc as the default shortcut (kglobalaccel reads this folder)
install(FILES org.kde.rebreeze.taskmanager.desktop DESTINATION ${KDE_INSTALL_DATADIR}/kglobalaccel)
# the RAM watcher's autostart entry goes to ~/.config/autostart (taskmanager.sh)

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-taskmanager.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-taskmanager.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
