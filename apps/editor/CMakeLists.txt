# ReBreeze Editor: a text and code editor with tabs, syntax highlighting
# (KSyntaxHighlighting, used through its QML type), find and replace, find
# in files, encodings and line endings, and a folder as workspace.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
#
# Needs at run time the QML module org.kde.syntaxhighlighting
# (kf6-syntax-highlighting); no headers of it are needed to build.
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-editor VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 DBus)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n WindowSystem)

set(EDITOR_CORE
    src/textcodec.cpp src/textcodec.h
    src/document.cpp src/document.h
    src/linelayout.cpp src/linelayout.h
    src/editorview.cpp src/editorview.h
    src/findinfiles.cpp src/findinfiles.h
)

qt_add_executable(rebreeze-editor
    src/main.cpp
    ${EDITOR_CORE}
    src/config.cpp src/config.h
    src/app.cpp src/app.h
)

qt_add_resources(rebreeze-editor "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/TabStrip.qml
        qml/EditorTab.qml
        qml/EditorPage.qml
        qml/FindBar.qml
        qml/MenuBar.qml
        qml/StatusBar.qml
        qml/SidePanel.qml
        qml/FindInFilesPanel.qml
        qml/SettingsPage.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-editor)

target_link_libraries(rebreeze-editor PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::WindowSystem
)

install(TARGETS rebreeze-editor ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.editor.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.editor.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.editor.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.editor.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: ctest --test-dir <build folder> (tests/run.sh runs them isolated)
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(editortest tests/editortest.cpp ${EDITOR_CORE})
        target_include_directories(editortest PRIVATE src)
        target_link_libraries(editortest PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::Test KF6::I18n)
        add_test(NAME editor COMMAND editortest)
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-editor.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-editor.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
