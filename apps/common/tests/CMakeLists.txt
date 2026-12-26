# Tests of the C++ part of ReBreeze.Ui. Run them with ./run.sh.
#
# SPDX-License-Identifier: GPL-2.0-or-later
cmake_minimum_required(VERSION 3.22)
project(rebreeze-ui-tests LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Qml Quick Test DBus Concurrent)

# one program for both (run.sh starts glasstest): Glass and Async
# against the library as an app uses it (run.sh builds it first)
find_package(ReBreezeUi 1.0 REQUIRED)
qt_add_executable(glasstest glasstest.cpp asynctest.cpp)
rebreeze_ui_app(glasstest)
target_link_libraries(glasstest PRIVATE Qt6::Qml Qt6::Test Qt6::DBus Qt6::Concurrent)
