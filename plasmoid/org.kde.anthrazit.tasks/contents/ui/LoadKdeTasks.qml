/*
    Lädt nur KDEs Taskleisten-Bibliothek (siehe kdetasks/qmldir). Das Laden
    meldet einen harmlosen Fehler, weil die Bibliothek kein QML-Plugin im
    üblichen Sinn ist – ihre Typen sind danach trotzdem registriert.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import "kdetasks"

Item {}
