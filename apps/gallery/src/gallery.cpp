/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "gallery.h"

#include <KColorSchemeManager>
#include <KColorSchemeModel>

#include <QAbstractItemModel>
#include <QQuickWindow>

Gallery::Gallery(QObject *parent)
    : QObject(parent)
{
    // the scheme picked here is for this window only: never written to a
    // configuration file, the next start shows the system's scheme again
    KColorSchemeManager::instance()->setAutosaveChanges(false);
}

QVariantList Gallery::schemes() const
{
    QVariantList out;
    const QAbstractItemModel *model = KColorSchemeManager::instance()->model();
    for (int i = 0; i < model->rowCount(); ++i) {
        const QModelIndex idx = model->index(i, 0);
        const QString id = idx.data(KColorSchemeModel::IdRole).toString();
        // the first row is "the system's scheme" (empty id)
        if (id.isEmpty()) continue;
        out << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("name"), idx.data(KColorSchemeModel::NameRole).toString()}};
    }
    return out;
}

void Gallery::setScheme(const QString &id)
{
    if (id == m_scheme) return;
    m_scheme = id;
    // an empty id is the system's scheme
    KColorSchemeManager::instance()->activateSchemeId(id);
    Q_EMIT schemeChanged();
}

bool Gallery::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}
