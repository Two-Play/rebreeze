/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "modulehost.h"

#include <KPluginMetaData>
#include <KQuickConfigModule>
#include <KQuickConfigModuleLoader>

#include <QProcess>
#include <QQuickItem>
#include <QQmlEngine>

using namespace Qt::StringLiterals;

ModuleHost::ModuleHost(std::shared_ptr<QQmlEngine> engine, QObject *parent)
    : QObject(parent)
    , m_engine(std::move(engine))
{
}

QObject *ModuleHost::load(const QString &id)
{
    release();
    m_error.clear();

    const KPluginMetaData md = KPluginMetaData::findPluginById(u"plasma/kcms/systemsettings"_s, id);
    if (!md.isValid()) {
        m_error = u"Module %1 not found"_s.arg(id);
        Q_EMIT errorChanged();
        return nullptr;
    }
    const auto result = KQuickConfigModuleLoader::loadModule(md, this, {}, m_engine);
    if (!result) {
        m_error = result.errorText;
        Q_EMIT errorChanged();
        return nullptr;
    }
    KQuickConfigModule *kcm = result.plugin;
    // create the UI first, then read the settings (same order as System Settings)
    if (!kcm->mainUi()) {
        m_error = kcm->errorString();
        Q_EMIT errorChanged();
        delete kcm;
        return nullptr;
    }
    kcm->load();
    QQmlEngine::setObjectOwnership(kcm, QQmlEngine::CppOwnership);
    m_current = kcm;
    Q_EMIT errorChanged();
    return kcm;
}

void ModuleHost::release()
{
    if (m_current) {
        m_current->deleteLater();
        m_current = nullptr;
    }
}

void ModuleHost::openExternal(const QString &id)
{
    QProcess::startDetached(u"kcmshell6"_s, {id});
}

void ModuleHost::save()
{
    if (m_current) {
        m_current->save();
        m_current->setNeedsSave(false);
    }
}

void ModuleHost::reload()
{
    if (m_current) {
        m_current->load();
    }
}

void ModuleHost::defaults()
{
    if (m_current) {
        m_current->defaults();
    }
}

QObject *ModuleHost::subPage(int index) const
{
    return m_current ? m_current->subPage(index) : nullptr;
}

void ModuleHost::setCurrentIndex(int index)
{
    if (m_current) {
        m_current->setCurrentIndex(index);
    }
}

QString ModuleHost::error() const
{
    return m_error;
}
