/*
    Web search keywords of KIO, as KDE's "Web Search Keywords" module
    keeps them: every search provider is a .desktop file in
    kf6/searchproviders (Name, Keys, Query with \{@} for the search,
    Charset). Changing or adding one writes the user's own copy in
    ~/.local/share/kf6/searchproviders; deleting one of the system writes
    a copy with Hidden=true. The KUriFilter plugins re-read through the
    D-Bus signal org.kde.KUriFilterPlugin.configure.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class AppsWeb : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit AppsWeb(QObject *parent = nullptr);
    int revision() const { return m_revision; }

    // [{id, name, keys, query, charset, system (comes with the system),
    //   own (the user's copy exists)}], sorted by name, hidden ones left out
    Q_INVOKABLE QVariantList providers() const;
    // write a provider (id "" = a new one, named after the first key);
    // returns the id
    Q_INVOKABLE QString save(const QString &id, const QString &name, const QStringList &keys, const QString &query, const QString &charset);
    Q_INVOKABLE void remove(const QString &id);
    // a key already used by another provider: its name, else ""
    Q_INVOKABLE QString keyUsedBy(const QString &key, const QString &exceptId) const;
    // character sets for the query
    Q_INVOKABLE QStringList charsets() const;
    Q_INVOKABLE QString userFolder() const;
    // tell KIO's filter plugins about a change (kuriikwsfilterrc too)
    Q_INVOKABLE void notify();

Q_SIGNALS:
    void changed();

private:
    int m_revision = 0;
};
