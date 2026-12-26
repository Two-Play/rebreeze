# What comes with find_package(ReBreezeUi) besides the targets.
#
# SPDX-License-Identifier: GPL-2.0-or-later

# Test switches (testhooks.h): only with -DREBREEZE_TEST_HOOKS=ON, the test
# build of tools/build.sh. A normal (installed) build ignores
# REBREEZE_<APP>_TEST and the like; their names are not even in the binary.
# For every target of the app's folder, also the unit tests. The library
# itself has no switches: both builds use the same one.
option(REBREEZE_TEST_HOOKS "Test switches (REBREEZE_<APP>_TEST, …): only for the test build, never install it" OFF)
if(REBREEZE_TEST_HOOKS)
    add_compile_definitions(REBREEZE_TEST_HOOKS)
    message(STATUS "ReBreeze: test build (REBREEZE_TEST_HOOKS=ON) – not for installing")
endif()

# rebreeze_ui_app(<target>): the program uses the library. Links
# ReBreeze::Ui and lets the installed program find the library in the lib
# folder next to its bin folder (~/.local/lib64 is not a place the system
# looks in by itself). In the build folder CMake's own run path points at
# the library that was found; the installed program must not keep that
# path (KDE's settings would add every link folder, here the build folder).
function(rebreeze_ui_app target)
    target_link_libraries(${target} PRIVATE ReBreeze::Ui)
    include(GNUInstallDirs)
    file(RELATIVE_PATH _to_lib ${CMAKE_INSTALL_FULL_BINDIR} ${CMAKE_INSTALL_FULL_LIBDIR})
    set_property(TARGET ${target} APPEND PROPERTY INSTALL_RPATH "$ORIGIN/${_to_lib}")
    set_target_properties(${target} PROPERTIES INSTALL_RPATH_USE_LINK_PATH FALSE)
endfunction()
