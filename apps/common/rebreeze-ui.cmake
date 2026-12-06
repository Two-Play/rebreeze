# ReBreeze.Ui: the building blocks all ReBreeze apps share (colours,
# cards, navigation, page titles), so they look like one family.
#
#   include(${CMAKE_CURRENT_SOURCE_DIR}/../common/rebreeze-ui.cmake)
#   rebreeze_add_ui(my-target)
#
# The files go into the app's resources under qrc:/qt/qml/ReBreeze/Ui,
# a folder the QML engine searches by default: "import ReBreeze.Ui" works
# without any registration in C++.
#
# SPDX-License-Identifier: GPL-2.0-or-later

set(REBREEZE_UI_DIR ${CMAKE_CURRENT_LIST_DIR}/ReBreeze/Ui)

function(rebreeze_add_ui target)
    file(GLOB qml_files ${REBREEZE_UI_DIR}/*.qml)
    set(files ${REBREEZE_UI_DIR}/qmldir ${qml_files})
    foreach(f ${files})
        get_filename_component(name ${f} NAME)
        set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${name})
    endforeach()
    qt_add_resources(${target} "rebreeze_ui"
        PREFIX "/qt/qml/ReBreeze/Ui"
        FILES ${files}
    )
    # re-run cmake when a file is added to the module
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${REBREEZE_UI_DIR})
endfunction()
