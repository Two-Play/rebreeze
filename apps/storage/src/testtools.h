/*
    For the window tests only (REBREEZE_STORAGE_TEST_QML): pictures of
    the window, the environment, and a look at the files of the test home.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QObject>
#include <QQuickWindow>

class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path)
    {
        auto *quick = qobject_cast<QQuickWindow *>(window);
        if (!quick) return false;
        QElapsedTimer waited;
        waited.start();
        while (!quick->isExposed() && waited.elapsed() < 3000) QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        return quick->isExposed() && quick->grabWindow().save(path);
    }
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    Q_INVOKABLE bool exists(const QString &path) const { return QFileInfo::exists(path) || QFileInfo(path).isSymLink(); }
    Q_INVOKABLE QString read(const QString &path) const
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
    }
};
