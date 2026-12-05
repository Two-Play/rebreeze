/*
    Loads KDE settings modules (KCMs) into our own QML scene, like
    KCMUtils does for System Settings. QML modules are embedded; the few
    remaining widget modules open in their own window (kcmshell6).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <memory>

class QQmlEngine;
class KQuickConfigModule;

class ModuleHost : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
public:
    ModuleHost(std::shared_ptr<QQmlEngine> engine, QObject *parent = nullptr);

    // Returns the KQuickConfigModule (or null, see error). The previous
    // module is released; there is only ever one open.
    Q_INVOKABLE QObject *load(const QString &id);
    Q_INVOKABLE void release();
    Q_INVOKABLE void openExternal(const QString &id);
    // load/save/defaults are not slots in KCMUtils, so QML calls them here
    Q_INVOKABLE void save();
    Q_INVOKABLE void reload();
    Q_INVOKABLE void defaults();
    Q_INVOKABLE QObject *subPage(int index) const;
    Q_INVOKABLE void setCurrentIndex(int index);

    QString error() const;

Q_SIGNALS:
    void errorChanged();

private:
    std::shared_ptr<QQmlEngine> m_engine;
    QPointer<KQuickConfigModule> m_current;
    QString m_error;
};
