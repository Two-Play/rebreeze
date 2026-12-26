# ReBreeze Notes: sticky notes on the desktop, each a small window with
# its own colour, and an overview with search, colours, pinning, an
# archive and the recently deleted notes. Notes are Markdown files with a
# front matter in ~/.local/share/rebreeze-notes, so other programs and
# sync folders can read them. No Akonadi.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./notes.sh run | install | uninstall | test
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-notes VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Network Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n)

# ReBreeze.Ui and the test switches (REBREEZE_TEST_HOOKS, for every target below)
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)

# the notes' logic, shared by the app and the unit test
add_library(notescore STATIC
    src/markdown.cpp src/markdown.h
    src/notestore.cpp src/notestore.h
    src/noteeditor.cpp src/noteeditor.h
)
target_include_directories(notescore PUBLIC src ${REBREEZE_UI_SRC})
target_link_libraries(notescore PUBLIC Qt6::Core Qt6::Gui Qt6::Quick)

qt_add_executable(rebreeze-notes
    src/main.cpp
    src/desktop.cpp src/desktop.h
)

qt_add_resources(rebreeze-notes "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Hub.qml
        qml/NoteCard.qml
        qml/NoteWindow.qml
        qml/NoteButton.qml
        qml/LinkPopup.qml
        qml/SettingsDialog.qml
        qml/EmptyState.qml
        qml/colors.js
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
rebreeze_add_ui(rebreeze-notes)

target_link_libraries(rebreeze-notes PRIVATE
    notescore
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
)

install(TARGETS rebreeze-notes ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.notes.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.notes.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.notes.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.notes.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: ctest --test-dir <build folder>
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(notestest tests/notestest.cpp)
        target_link_libraries(notestest PRIVATE notescore Qt6::Test)
        add_test(NAME notes COMMAND notestest)
        set_tests_properties(notes PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;LANGUAGE=en")
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-notes.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-notes.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
