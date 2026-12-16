# ReBreeze Clock: alarms, timers, a stopwatch, a world clock and focus
# sessions in the look of the other ReBreeze apps. A background part
# (rebreeze-clock --background, a systemd user unit) rings alarms and
# timers while the window is closed.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./clock.sh run | install | uninstall | test
#
# Sounds play through QtMultimedia, used only from QML ("import
# QtMultimedia"): the build needs no QtMultimedia headers, the program
# needs the QtMultimedia QML module at run time (qt6-qtmultimedia).
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-clock VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n ColorScheme)

# the clock's logic, shared by the app and the unit test
add_library(clockcore STATIC
    src/clocksource.cpp src/clocksource.h
    src/config.cpp src/config.h
    src/alarms.cpp src/alarms.h
    src/timers.cpp src/timers.h
    src/stopwatch.cpp src/stopwatch.h
    src/worldclock.cpp src/worldclock.h
    src/focus.cpp src/focus.h
)
target_include_directories(clockcore PUBLIC src)
target_link_libraries(clockcore PUBLIC Qt6::Core Qt6::Gui Qt6::DBus Qt6::Quick KF6::ConfigCore KF6::I18n)

qt_add_executable(rebreeze-clock
    src/main.cpp
    src/system.cpp src/system.h
)

qt_add_resources(rebreeze-clock "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/TitleBar.qml
        qml/Sidebar.qml
        qml/AlarmsPage.qml
        qml/AlarmCard.qml
        qml/AlarmDialog.qml
        qml/TimePicker.qml
        qml/TimerPage.qml
        qml/TimerCard.qml
        qml/TimerDialog.qml
        qml/ProgressRing.qml
        qml/StopwatchPage.qml
        qml/WorldPage.qml
        qml/ClockFace.qml
        qml/CityDialog.qml
        qml/FocusPage.qml
        qml/SettingsPage.qml
        qml/RingWindow.qml
        qml/MiniTimer.qml
        qml/Ringer.qml
        qml/EmptyState.qml
        qml/SoundPlayer.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-clock)

target_link_libraries(rebreeze-clock PRIVATE
    clockcore
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::ColorScheme
)

install(TARGETS rebreeze-clock ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.clock.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.clock.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.clock.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.clock.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: ctest --test-dir <build folder>
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(clocktest tests/clocktest.cpp)
        target_link_libraries(clocktest PRIVATE clockcore Qt6::Test)
        add_test(NAME clock COMMAND clocktest)
        set_tests_properties(clock PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;LANGUAGE=en")
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-clock.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-clock.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
