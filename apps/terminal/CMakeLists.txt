# ReBreeze Terminal: a terminal with tabs in the look of the other ReBreeze
# apps. The terminal emulation is its own (src/emulator.cpp) on forkpty()
# from the C library, so it needs no terminal library.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-terminal VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n)

qt_add_executable(rebreeze-terminal
    src/main.cpp
    src/emulator.cpp src/emulator.h
    src/pty.cpp src/pty.h
    src/terminalview.cpp src/terminalview.h
    src/config.cpp src/config.h
    src/shell.cpp src/shell.h
)

qt_add_resources(rebreeze-terminal "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/TerminalPage.qml
        qml/FindBar.qml
        qml/SettingsPage.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-terminal)

target_link_libraries(rebreeze-terminal PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
    util
)

install(TARGETS rebreeze-terminal ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.terminal.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.terminal.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.terminal.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.terminal.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: ctest --test-dir <build folder>
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(emulatortest tests/emulatortest.cpp src/emulator.cpp)
        target_include_directories(emulatortest PRIVATE src)
        target_link_libraries(emulatortest PRIVATE Qt6::Core Qt6::Gui Qt6::Test)
        add_test(NAME emulator COMMAND emulatortest)
        add_executable(shelltest tests/shelltest.cpp src/shell.cpp)
        target_include_directories(shelltest PRIVATE src)
        target_link_libraries(shelltest PRIVATE Qt6::Core Qt6::Test)
        add_test(NAME shell COMMAND shelltest)
        add_executable(ptytest tests/ptytest.cpp src/pty.cpp src/shell.cpp)
        # (no include folder: <pty.h> must stay the system's, src has a pty.h of its own)
        target_link_libraries(ptytest PRIVATE Qt6::Core Qt6::Test util)
        add_test(NAME pty COMMAND ptytest)
    endif()
    # tests/run.sh: a test user's passwd entry for the app (LD_PRELOAD),
    # so the default shell is tried without the real user
    add_library(fakepasswd MODULE tests/fakepasswd.c)
    set_target_properties(fakepasswd PROPERTIES PREFIX "" LINKER_LANGUAGE C)
    target_link_libraries(fakepasswd PRIVATE dl)
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-terminal.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-terminal.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
