/*
    The typed password, shared by the lock screens of all screens (one
    window each, one QML engine): typing works whichever screen has the
    keyboard. Lives only in memory, for as long as the greeter runs.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick

QtObject {
    property string password
}
