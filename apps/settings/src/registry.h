/*
    Lets a helper object register itself for QML, so a new helper needs
    no change in main.cpp: in its .cpp file

        REBREEZE_SINGLETON(Fonts)

    makes "Fonts" available in QML (import ReBreeze.Settings) as a single
    object, created on first use.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QCoreApplication>
#include <QQmlEngine>

#define REBREEZE_SINGLETON(Type)                                                                                                                     \
    static void rebreezeRegister##Type()                                                                                                             \
    {                                                                                                                                                \
        qmlRegisterSingletonType<Type>("ReBreeze.Settings", 1, 0, #Type, [](QQmlEngine *, QJSEngine *) -> QObject * {                               \
            return new Type;                                                                                                                         \
        });                                                                                                                                          \
    }                                                                                                                                                \
    Q_COREAPP_STARTUP_FUNCTION(rebreezeRegister##Type)
