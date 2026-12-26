# ReBreeze quick preview: select a file, press Space, and a window shows
# it without starting its app – pictures (also animated ones), videos and
# music, PDFs, text and code with colours, Markdown, archives, fonts, 3D
# models, folders, and the facts and a thumbnail of anything else.
#
# Build (in a toolbox with the same Fedora release as the host):
#   cmake -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build
# or ./quicklook.sh run | install | uninstall | test
#
# The previewers use QML modules only, so the build needs none of their
# headers; the program finds them at run time and shows the facts of a
# file when one is missing:
#   QtMultimedia (qt6-qtmultimedia)            videos and music
#   QtQuick.Pdf (qt6-qtpdf)                    PDFs
#   org.kde.syntaxhighlighting (kf6-syntax-highlighting)  code in colour
#   QtQuick3D (qt6-qtquick3d)                  3D models
# Archives are read through KIO's archive workers (kio-extras).
#
# SPDX-License-Identifier: GPL-2.0-or-later

cmake_minimum_required(VERSION 3.22)
project(rebreeze-quicklook VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets DBus Network Qml Quick QuickControls2)
find_package(KF6 6.16 REQUIRED COMPONENTS CoreAddons Config I18n KIO Service WindowSystem)

qt_add_executable(rebreeze-quicklook
    src/main.cpp
    src/preview.cpp src/preview.h
    src/placement.cpp src/placement.h
    src/thumbnails.cpp src/thumbnails.h
)

qt_add_resources(rebreeze-quicklook "qml"
    PREFIX "/"
    FILES
        qml/Main.qml
        qml/Header.qml
        qml/HeaderButton.qml
        qml/ImagePreview.qml
        qml/MediaPreview.qml
        qml/PdfPreview.qml
        qml/TextPreview.qml
        qml/MarkdownPreview.qml
        qml/ArchivePreview.qml
        qml/FontPreview.qml
        qml/ModelPreview.qml
        qml/InfoPreview.qml
)

# ReBreeze.Ui: the building blocks shared by all ReBreeze apps
include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
rebreeze_add_ui(rebreeze-quicklook)

target_link_libraries(rebreeze-quicklook PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2
    KF6::CoreAddons KF6::ConfigCore KF6::I18n KF6::I18nQml KF6::Service
    KF6::KIOCore KF6::KIOGui KF6::KIOWidgets KF6::WindowSystem
)

install(TARGETS rebreeze-quicklook ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
# the launcher and the file manager's menu entry with the full path:
# ~/.local/bin is often not in the session's PATH
foreach(_file org.kde.rebreeze.quicklook.desktop servicemenu/rebreeze-quicklook.desktop)
    get_filename_component(_name ${_file} NAME)
    file(READ ${CMAKE_CURRENT_SOURCE_DIR}/${_file} _desktop)
    string(REGEX REPLACE "\nExec=([^\n/])" "\nExec=${KDE_INSTALL_FULL_BINDIR}/\\1" _desktop "${_desktop}")
    file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/${_name} "${_desktop}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/${_file})
endforeach()
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.kde.rebreeze.quicklook.desktop DESTINATION ${KDE_INSTALL_APPDIR})
# Dolphin's "Preview" (a service menu outside the system folders must be executable)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-quicklook.desktop DESTINATION ${KDE_INSTALL_DATADIR}/kio/servicemenus
        PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)

# German translation (source strings are English)
find_program(MSGFMT msgfmt)
set(PO ${CMAKE_CURRENT_SOURCE_DIR}/../../translations/de/LC_MESSAGES/rebreeze-quicklook.po)
if(MSGFMT AND EXISTS ${PO})
    set(MO ${CMAKE_CURRENT_BINARY_DIR}/rebreeze-quicklook.mo)
    add_custom_command(OUTPUT ${MO} COMMAND ${MSGFMT} -o ${MO} ${PO} DEPENDS ${PO})
    add_custom_target(translations ALL DEPENDS ${MO})
    install(FILES ${MO} DESTINATION ${KDE_INSTALL_LOCALEDIR}/de/LC_MESSAGES)
endif()
