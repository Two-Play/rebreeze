# ReBreezeUi: the library all ReBreeze apps share, built and installed once.
#
#   libReBreezeUi.so      the C++ part (Glass, NativeMenu, Async, OfflineFactory;
#                         registers the QML module ReBreeze.Ui.Native) and the
#                         QML module ReBreeze.Ui (cards, navigation, Style, …)
#   libReBreezeStyle.so   the QML module ReBreeze.Style, the Qt Quick Controls
#                         style of the apps
#   the modules' plugins, qmldir and type files below <libdir>/qml/ReBreeze
#   headers in <includedir>/ReBreezeUi, the CMake package ReBreezeUi
#
# An app uses it like any other library (see README.md):
#
#   find_package(ReBreezeUi 1.0 REQUIRED)
#   rebreeze_ui_app(my-app)          # links ReBreeze::Ui, finds it once installed
#   (ReBreeze::TestHooks: only the headers, for testhooks.h)
#
# Build: cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# From this repository tools/build.sh does it (rebreeze_ui_build) before
# it builds an app, into a build folder of its own; nothing is installed
# for that.
#
# No test switches in here (src/testhooks.h is a header for the apps): the
# same library serves the normal and the test build of an app.
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
# the version: see "Versions" in README.md. The major number is the
# SOVERSION and changes when an app built against the old one would break.
project(ReBreezeUi VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
# only what is marked REBREEZEUI_EXPORT is visible to the apps
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(CMakePackageConfigHelpers)
include(GenerateExportHeader)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Concurrent Network Qml Quick QuickControls2)
find_package(KF6 REQUIRED COMPONENTS Config WindowSystem)
qt_policy(SET QTP0001 NEW)   # the modules' resources below :/qt/qml
if(QT_KNOWN_POLICY_QTP0004)
    qt_policy(SET QTP0004 NEW)
endif()

# ---- public and private -------------------------------------------------------
# Public headers: installed, and the only ones an app of this repository
# sees (they are copied to the build folder, the apps do not get src/).
set(REBREEZE_UI_PUBLIC_HEADERS
    src/glass.h         # Glass, WindowGlass
    src/nativemenu.h    # NativeMenu
    src/async.h         # Async::run, call, onWorker
    src/offline.h       # OfflineFactory
    src/testhooks.h     # TEST_ENV, TestHooks (header only)
)
# Private: icons.h and palette.h (reached from QML only, as Icons and Palette
# of ReBreeze.Ui.Native).
set(REBREEZE_UI_INCLUDE_BUILD_DIR ${CMAKE_BINARY_DIR}/include/ReBreezeUi)
file(MAKE_DIRECTORY ${REBREEZE_UI_INCLUDE_BUILD_DIR})
foreach(header ${REBREEZE_UI_PUBLIC_HEADERS})
    get_filename_component(name ${header} NAME)
    configure_file(${header} ${REBREEZE_UI_INCLUDE_BUILD_DIR}/${name} COPYONLY)
endforeach()

# ---- ReBreeze.Style: the Qt Quick Controls style -------------------------------
set(style_qml
    ReBreeze/Style/Button.qml
    ReBreeze/Style/ComboBox.qml
    ReBreeze/Style/Slider.qml
    ReBreeze/Style/SpinBox.qml
    ReBreeze/Style/TextArea.qml
    ReBreeze/Style/TextField.qml
    ReBreeze/Style/ToolButton.qml
)
# internal: only for the files of the style itself
set(style_internal_qml
    ReBreeze/Style/FieldFrame.qml
    ReBreeze/Style/HoverFill.qml
)
set_source_files_properties(${style_internal_qml} PROPERTIES QT_QML_INTERNAL_TYPE TRUE)

# ---- ReBreeze.Ui: the building blocks -----------------------------------------
# All of them are public (README.md lists them); a type only for the
# library's own files would go into ui_internal_qml.
set(ui_qml
    ReBreeze/Ui/AccentButton.qml
    ReBreeze/Ui/BarButton.qml
    ReBreeze/Ui/Card.qml
    ReBreeze/Ui/CardBackground.qml
    ReBreeze/Ui/Chevron.qml
    ReBreeze/Ui/ColorCard.qml
    ReBreeze/Ui/ComboCard.qml
    ReBreeze/Ui/ConfirmDialog.qml
    ReBreeze/Ui/ContentSurface.qml
    ReBreeze/Ui/ExpanderCard.qml
    ReBreeze/Ui/FormDialog.qml
    ReBreeze/Ui/InfoRow.qml
    ReBreeze/Ui/NavHighlight.qml
    ReBreeze/Ui/NavItem.qml
    ReBreeze/Ui/Notice.qml
    ReBreeze/Ui/PageTitle.qml
    ReBreeze/Ui/PathCard.qml
    ReBreeze/Ui/PillTabs.qml
    ReBreeze/Ui/PinnedHeader.qml
    ReBreeze/Ui/PreviewTile.qml
    ReBreeze/Ui/RadioCard.qml
    ReBreeze/Ui/ScrollPage.qml
    ReBreeze/Ui/SearchField.qml
    ReBreeze/Ui/SectionLabel.qml
    ReBreeze/Ui/SettingCard.qml
    ReBreeze/Ui/SidebarHeader.qml
    ReBreeze/Ui/SliderCard.qml
    ReBreeze/Ui/SpinCard.qml
    ReBreeze/Ui/Style.qml
    ReBreeze/Ui/SwitchCard.qml
    ReBreeze/Ui/TabStrip.qml
    ReBreeze/Ui/TextCard.qml
    ReBreeze/Ui/Tile.qml
    ReBreeze/Ui/TitleBar.qml
    ReBreeze/Ui/UsageBar.qml
    ReBreeze/Ui/WheelGuard.qml
    ReBreeze/Ui/WindowButtons.qml
    ReBreeze/Ui/WindowGlass.qml
)
set(ui_internal_qml)
set_source_files_properties(ReBreeze/Ui/Style.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
if(ui_internal_qml)
    set_source_files_properties(${ui_internal_qml} PROPERTIES QT_QML_INTERNAL_TYPE TRUE)
endif()
# the files of a module side by side, as "import ReBreeze.Ui" expects them
foreach(file ${ui_qml} ${ui_internal_qml} ${style_qml} ${style_internal_qml})
    get_filename_component(name ${file} NAME)
    set_source_files_properties(${file} PROPERTIES QT_RESOURCE_ALIAS ${name})
endforeach()

# The files are compiled to byte code at build time and are part of the
# libraries (below :/qt/qml, where every QML engine looks): an app that
# links ReBreeze::Ui needs no import path. The plugin, qmldir and type
# file in <libdir>/qml are for tools and for programs that do not link it.
qt_add_qml_module(ReBreezeStyle SHARED
    URI ReBreeze.Style
    VERSION 1.0
    # controls the style does not have come from KDE's desktop style
    IMPORTS org.kde.desktop/auto
    QML_FILES ${style_qml} ${style_internal_qml}
    RESOURCE_PREFIX /qt/qml
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/ReBreeze/Style
    PLUGIN_TARGET ReBreezeStyleplugin
)

qt_add_library(ReBreezeUi SHARED
    src/glass.cpp src/glass.h
    src/nativemenu.cpp src/nativemenu.h
    src/async.cpp src/async.h
    src/offline.cpp src/offline.h
    src/icons.cpp src/icons.h
    src/palette.cpp src/palette.h
    src/testhooks.h
)
qt_add_qml_module(ReBreezeUi
    URI ReBreeze.Ui
    VERSION 1.0
    QML_FILES ${ui_qml} ${ui_internal_qml}
    RESOURCE_PREFIX /qt/qml
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/ReBreeze/Ui
    PLUGIN_TARGET ReBreezeUiplugin
)
generate_export_header(ReBreezeUi BASE_NAME ReBreezeUi
    EXPORT_FILE_NAME ${REBREEZE_UI_INCLUDE_BUILD_DIR}/rebreezeui_export.h)

foreach(target ReBreezeUi ReBreezeStyle)
    # byte code only: what the compiler can turn into C++ depends on the QML
    # modules found on the build machine (Kirigami, the desktop style), and
    # the apps must behave the same wherever they were built
    set_target_properties(${target} PROPERTIES
        VERSION ${PROJECT_VERSION}
        SOVERSION ${PROJECT_VERSION_MAJOR}
        QT_QMLCACHEGEN_ARGUMENTS "--only-bytecode"
        LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/lib
    )
endforeach()
set_target_properties(ReBreezeUi PROPERTIES EXPORT_NAME Ui)
set_target_properties(ReBreezeStyle PROPERTIES EXPORT_NAME Style)

target_include_directories(ReBreezeUi
    PRIVATE src
    PUBLIC $<BUILD_INTERFACE:${REBREEZE_UI_INCLUDE_BUILD_DIR}>
           $<INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}/ReBreezeUi>
)
# public: the headers use them, and the apps got all of them from the
# former rebreeze_add_ui
target_link_libraries(ReBreezeUi
    PUBLIC Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Concurrent Qt6::Qml Qt6::Quick Qt6::QuickControls2
           KF6::ConfigCore KF6::WindowSystem
    PRIVATE Qt6::Network ReBreezeStyle
)

# only the include folder: for a target that needs just testhooks.h (a
# core library, a unit test) and should not link the library
add_library(ReBreezeTestHooks INTERFACE)
set_target_properties(ReBreezeTestHooks PROPERTIES EXPORT_NAME TestHooks)
target_include_directories(ReBreezeTestHooks INTERFACE
    $<BUILD_INTERFACE:${REBREEZE_UI_INCLUDE_BUILD_DIR}>
    $<INSTALL_INTERFACE:${KDE_INSTALL_INCLUDEDIR}/ReBreezeUi>)
target_link_libraries(ReBreezeTestHooks INTERFACE Qt6::Core)

# the plugins find their library next to the qml folder once installed
file(RELATIVE_PATH qml_to_lib ${KDE_INSTALL_FULL_QMLDIR}/ReBreeze/Ui ${KDE_INSTALL_FULL_LIBDIR})
set_target_properties(ReBreezeUiplugin ReBreezeStyleplugin PROPERTIES INSTALL_RPATH "$ORIGIN/${qml_to_lib}")
set_target_properties(ReBreezeUi PROPERTIES INSTALL_RPATH "$ORIGIN")

# ---- install ---------------------------------------------------------------------
install(TARGETS ReBreezeUi ReBreezeStyle ReBreezeTestHooks EXPORT ReBreezeUiTargets
    LIBRARY DESTINATION ${KDE_INSTALL_LIBDIR}
    INCLUDES DESTINATION ${KDE_INSTALL_INCLUDEDIR}/ReBreezeUi)
install(FILES ${REBREEZE_UI_PUBLIC_HEADERS} ${REBREEZE_UI_INCLUDE_BUILD_DIR}/rebreezeui_export.h
    DESTINATION ${KDE_INSTALL_INCLUDEDIR}/ReBreezeUi)
foreach(module Ui Style)
    install(TARGETS ReBreeze${module}plugin LIBRARY DESTINATION ${KDE_INSTALL_QMLDIR}/ReBreeze/${module})
    install(FILES ${CMAKE_BINARY_DIR}/qml/ReBreeze/${module}/qmldir
                  ${CMAKE_BINARY_DIR}/qml/ReBreeze/${module}/ReBreeze${module}.qmltypes
        DESTINATION ${KDE_INSTALL_QMLDIR}/ReBreeze/${module})
endforeach()

# ---- the CMake package: find_package(ReBreezeUi 1.0 REQUIRED) ------------------------
# Usable from the build folder too (tools/build.sh and the CI point
# CMAKE_PREFIX_PATH at it), so nothing has to be installed to build an app.
set(package_build_dir ${CMAKE_BINARY_DIR}/lib/cmake/ReBreezeUi)
set(package_install_dir ${KDE_INSTALL_CMAKEPACKAGEDIR}/ReBreezeUi)
configure_package_config_file(cmake/ReBreezeUiConfig.cmake.in ${package_build_dir}/ReBreezeUiConfig.cmake
    INSTALL_DESTINATION ${package_install_dir})
write_basic_package_version_file(${package_build_dir}/ReBreezeUiConfigVersion.cmake
    VERSION ${PROJECT_VERSION} COMPATIBILITY SameMajorVersion)
configure_file(cmake/ReBreezeUiMacros.cmake ${package_build_dir}/ReBreezeUiMacros.cmake COPYONLY)
export(EXPORT ReBreezeUiTargets NAMESPACE ReBreeze:: FILE ${package_build_dir}/ReBreezeUiTargets.cmake)
install(EXPORT ReBreezeUiTargets NAMESPACE ReBreeze:: DESTINATION ${package_install_dir})
install(FILES ${package_build_dir}/ReBreezeUiConfig.cmake
              ${package_build_dir}/ReBreezeUiConfigVersion.cmake
              cmake/ReBreezeUiMacros.cmake
    DESTINATION ${package_install_dir})
