/*
    Only loads KDE's taskbar library (see kdetasks/qmldir). Loading it
    reports a harmless error, because the library is not a QML plugin in the
    usual sense – its types are registered anyway.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import "kdetasks"

Item {}
