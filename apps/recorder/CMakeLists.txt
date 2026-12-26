# ReBreeze Voice Recorder: records from a microphone, keeps a list of the
# recordings, plays them with a waveform, trims and cuts them, and writes
# down what was said when whisper.cpp is installed – in the look of the
# other ReBreeze apps.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./recorder.sh run | install | uninstall | test
#
# Recording and playback go through QtMultimedia, used only from QML
# ("import QtMultimedia": CaptureSession, AudioInput, MediaRecorder,
# MediaPlayer): the build needs no QtMultimedia headers, the program needs
# the QtMultimedia QML module at run time (qt6-qtmultimedia). At run time
# it also uses, when present: pw-record (PipeWire) for the live level and
# waveform, ffmpeg/ffprobe for lengths, waveforms of other files and the
# edits, whisper-cli (whisper.cpp) for transcripts.
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-recorder VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n KIO StatusNotifierItem WindowSystem)

# ReBreeze.Ui and the test switches (REBREEZE_TEST_HOOKS, for every target below)
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)

# the parts without a window, shared by the app and the unit test
add_library(recordercore STATIC
    src/config.cpp src/config.h
    src/meter.cpp src/meter.h
    src/library.cpp src/library.h
    src/editor.cpp src/editor.h
)
# Editor uses Async (also compiled into the app by rebreeze_add_ui)
target_sources(recordercore PRIVATE ${REBREEZE_UI_SRC}/async.cpp ${REBREEZE_UI_SRC}/async.h)
target_include_directories(recordercore PUBLIC src ${REBREEZE_UI_SRC})
target_link_libraries(recordercore PUBLIC Qt6::Core Qt6::Gui Qt6::Quick Qt6::DBus Qt6::Concurrent KF6::ConfigCore KF6::I18n KF6::KIOCore KF6::KIOGui)

qt_add_executable(rebreeze-recorder
    src/main.cpp
    src/recorder.cpp src/recorder.h
    src/waveform.cpp src/waveform.h
)

qt_add_resources(rebreeze-recorder "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Sidebar.qml
        qml/RecordingRow.qml
        qml/RecordPage.qml
        qml/PlayerPage.qml
        qml/EditBar.qml
        qml/SettingsPage.qml
        qml/LevelMeter.qml
        qml/RoundButton.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
rebreeze_add_ui(rebreeze-recorder)

target_link_libraries(rebreeze-recorder PRIVATE
    recordercore
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::KIOGui KF6::StatusNotifierItem KF6::WindowSystem
)

install(TARGETS rebreeze-recorder ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.recorder.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.recorder.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.recorder.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.recorder.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: ctest --test-dir <build folder>
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(recordertest tests/recordertest.cpp)
        target_link_libraries(recordertest PRIVATE recordercore Qt6::Test)
        add_test(NAME recorder COMMAND recordertest)
        set_tests_properties(recorder PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;LANGUAGE=en")
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-recorder.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-recorder.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
