# ReBreeze Setup: the installation assistant with a window. It runs the
# scripts of this repository (install.sh, taskbar.sh, <app>.sh install …)
# with the options chosen in it. Started by ../../setup.sh; not installed.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-installer VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n)

qt_add_executable(rebreeze-installer
    src/main.cpp
    src/installer.cpp src/installer.h
)
get_filename_component(REPO_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../.. ABSOLUTE)
target_compile_definitions(rebreeze-installer PRIVATE
    REBREEZE_SOURCE_DIR="${REPO_DIR}"
    REBREEZE_LOCALE_DIR="${CMAKE_CURRENT_BINARY_DIR}/locale")

qt_add_resources(rebreeze-installer "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/StepRail.qml
        qml/WelcomePage.qml
        qml/LookPage.qml
        qml/DesktopPage.qml
        qml/AppsPage.qml
        qml/SummaryPage.qml
        qml/ProgressPage.qml
        qml/SchemePreview.qml
        qml/CheckRow.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-installer)

target_link_libraries(rebreeze-installer PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
)

# German translation (source strings are English), next to the program:
# it runs from the build folder
find_program(MSGFMT msgfmt)
set(PO ${REPO_DIR}/translations/de/LC_MESSAGES/rebreeze-installer.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/locale/de/LC_MESSAGES/rebreeze-installer.mo)
    add_custom_command(OUTPUT ${MO}
        COMMAND ${CMAKE_COMMAND} -E make_directory ${CMAKE_CURRENT_BINARY_DIR}/locale/de/LC_MESSAGES
        COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
endif()
