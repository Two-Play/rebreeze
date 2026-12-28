# ReBreeze Calendar: events in a month, week, day and agenda view, in the
# look of the other ReBreeze apps. The calendars are iCalendar files in
# the user's data folder, read and written with KCalendarCore (no Akonadi,
# no account). A background part (rebreeze-calendar --background, a
# systemd user unit) shows reminders while the window is closed.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./calendar.sh run | install | uninstall | test
#
# Needs KCalendarCore (kf6-kcalendarcore-devel); holidays are shown when
# KHolidays (kf6-kholidays-devel) is there at build time.
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-calendar VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Network Concurrent Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config I18n CalendarCore)
# optional: the theme of this app alone (light or dark, whatever the system has)
find_package(KF6ColorScheme QUIET)
find_package(KF6Holidays QUIET)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
find_package(ReBreezeUi 1.0 REQUIRED)

# the calendar's logic, shared by the app and the unit test
add_library(calendarcore STATIC
    src/dates.cpp src/dates.h
    src/store.cpp src/store.h
    src/reminders.cpp src/reminders.h
)
target_include_directories(calendarcore PUBLIC src)
# Async (async.h) is header-only where the store uses it: the include
# folder is enough, the library itself is linked by the app
target_link_libraries(calendarcore PUBLIC Qt6::Core Qt6::Network Qt6::Concurrent Qt6::DBus KF6::CalendarCore KF6::I18n ReBreeze::TestHooks)
if(KF6Holidays_FOUND)
    target_link_libraries(calendarcore PUBLIC KF6::Holidays)
    target_compile_definitions(calendarcore PUBLIC HAVE_HOLIDAYS)
endif()

qt_add_executable(rebreeze-calendar
    src/main.cpp
    src/config.cpp src/config.h
    src/system.cpp src/system.h
)

qt_add_resources(rebreeze-calendar "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Sidebar.qml
        qml/MiniMonth.qml
        qml/ToolBar.qml
        qml/MonthView.qml
        qml/WeekView.qml
        qml/AgendaView.qml
        qml/EventChip.qml
        qml/EventPopup.qml
        qml/EventDialog.qml
        qml/DateField.qml
        qml/TimeField.qml
        qml/ScopeDialog.qml
        qml/CalendarDialog.qml
        qml/SettingsPage.qml
)

rebreeze_ui_app(rebreeze-calendar)

target_link_libraries(rebreeze-calendar PRIVATE
    calendarcore
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml
)
if(KF6ColorScheme_FOUND)
    target_link_libraries(rebreeze-calendar PRIVATE KF6::ColorScheme)
    target_compile_definitions(rebreeze-calendar PRIVATE HAVE_COLORSCHEME)
endif()

install(TARGETS rebreeze-calendar ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher with the full path: ~/.local/bin is often not in the
# session's PATH, and the start menu would not find the program
file(READ ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.calendar.desktop _desktop)
string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.calendar.desktop "${_desktop}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/org.kde.rebreeze.calendar.desktop)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.calendar.desktop DESTINATION ${KDE_INSTALL_APPDIR})

# tests: ctest --test-dir <build folder>
if(BUILD_TESTING)
    find_package(Qt6 COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(calendartest tests/calendartest.cpp)
        target_link_libraries(calendartest PRIVATE calendarcore ReBreeze::Ui Qt6::Test)
        add_test(NAME calendar COMMAND calendartest)
        set_tests_properties(calendar PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;LANGUAGE=en;LC_ALL=en_GB.UTF-8;TZ=Europe/Berlin")
    endif()
endif()

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-calendar.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-calendar.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
