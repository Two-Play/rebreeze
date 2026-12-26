# ReBreeze Backup: backs up the home folder (or chosen folders) to a drive,
# a folder or a network share with restic (or rsync --link-dest when
# restic is not installed), on a schedule; browses and restores from the
# backups; shows the system's Btrfs snapshots (snapper) read-only.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./backup.sh run | install | uninstall | test
#
# At run time: restic (or rsync), secret-tool (libsecret) for encrypted
# backups, snapper for the system snapshots. None of them is needed to
# build.
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-backup VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2 Concurrent)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n ColorScheme Solid)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps; also the
# test switches (REBREEZE_TEST_HOOKS, src/testhooks.h) for every target here
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)

# the logic, shared by the app and the unit test
add_library(backupcore STATIC
    src/common.cpp src/common.h
    src/engine.cpp src/engine.h
    src/retention.cpp src/retention.h
    src/secrets.cpp src/secrets.h
    src/settings.cpp src/settings.h
    src/system.cpp src/system.h
    src/backups.cpp src/backups.h
    src/timeline.cpp src/timeline.h
    src/snapper.cpp src/snapper.h
)
target_include_directories(backupcore PUBLIC src ${REBREEZE_UI_SRC})
target_link_libraries(backupcore PUBLIC Qt6::Core Qt6::Gui Qt6::DBus Qt6::Quick Qt6::Concurrent
    KF6::ConfigCore KF6::CoreAddons KF6::I18n KF6::ColorScheme KF6::Solid)

qt_add_executable(rebreeze-backup src/main.cpp)

qt_add_resources(rebreeze-backup "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Sidebar.qml
        qml/OverviewPage.qml
        qml/RestorePage.qml
        qml/SnapshotsPage.qml
        qml/SetupPage.qml
        qml/FileRow.qml
        qml/RestoreDialog.qml
        qml/VersionsDialog.qml
        qml/PasswordDialog.qml
        qml/LimitsDialog.qml
        qml/StatusHero.qml
        qml/EmptyState.qml
)

rebreeze_add_ui(rebreeze-backup)

target_link_libraries(rebreeze-backup PRIVATE
    backupcore
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::ColorScheme
)

install(TARGETS rebreeze-backup ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.backup.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.backup.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.backup.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.backup.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# the unit test (tests/run.sh unit): only in a test build, without the test
# switches it would use the real snapper, password store and drives
if(BUILD_TESTING AND REBREEZE_TEST_HOOKS)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(backuptest tests/backuptest.cpp)
        target_link_libraries(backuptest PRIVATE backupcore Qt6::Test)
        # no add_test: it runs only in the throw-away session of tests/run.sh
    endif()
endif()

find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-backup.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-backup.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
