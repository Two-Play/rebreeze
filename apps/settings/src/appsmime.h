/*
    File types and default apps, as KDE's "File Associations" and "Default
    Applications" modules keep them: the order of apps per type in
    mimeapps.list (Added/Removed Associations, Default Applications), the
    embedded viewers (KParts) in "Added KDE Service Associations", the
    "show in the file manager" choice in filetypesrc, and own or changed
    type definitions as XML in ~/.local/share/mime/packages (followed by
    update-mime-database). After a change ksycoca is rebuilt, then
    `revision` bumps so QML re-reads.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class AppsMime : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    // true while ksycoca is rebuilt after a change
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit AppsMime(QObject *parent = nullptr);

    int revision() const { return m_revision; }
    bool busy() const { return m_busy; }

    // major types with their number of types: [{name, count}]
    Q_INVOKABLE QVariantList groups() const;
    // the types of a group, or (group "") all types matching a text in the
    // name, description or patterns: [{name, comment, icon, patterns, own}]
    Q_INVOKABLE QVariantList types(const QString &group, const QString &query) const;
    // {name, comment, icon, patterns, aliases, parents, own (defined by the
    //  user only), changed (user file overrides the system), apps, parts,
    //  embed (0 like the group, 1 show inside, 2 open the app), embedDefault}
    Q_INVOKABLE QVariantMap details(const QString &name) const;
    // apps for a type in the order of preference: [{id, name, icon}]
    Q_INVOKABLE QVariantList appsFor(const QString &name) const;
    // embedded viewers (KParts) for a type, in order: [{id, name, icon}]
    Q_INVOKABLE QVariantList partsFor(const QString &name) const;
    // all embedded viewers installed: [{id, name, icon}]
    Q_INVOKABLE QVariantList allParts() const;
    // set the whole order of the apps (ids of desktop files)
    Q_INVOKABLE void setApps(const QString &name, const QStringList &ids);
    Q_INVOKABLE void setParts(const QString &name, const QStringList &ids);
    // 0 like the group, 1 inside the file manager, 2 in the app; for a
    // group (no '/'): 1 or 2
    Q_INVOKABLE int embedding(const QString &name) const;
    Q_INVOKABLE void setEmbedding(const QString &name, int mode);
    // own definition of a type: description, icon and patterns
    Q_INVOKABLE void setDefinition(const QString &name, const QString &comment, const QString &icon, const QStringList &patterns);
    // a new own type "group/sub"; false if it exists or is invalid
    Q_INVOKABLE bool addType(const QString &group, const QString &sub);
    // remove the own definition (a type of the user disappears, a changed
    // system type returns to the system's definition)
    Q_INVOKABLE void removeDefinition(const QString &name);

    // every app with a window: [{id, name, icon, comment}]
    Q_INVOKABLE QVariantList allApps() const;
    // apps that open a MIME type (unordered by preference, by name); with
    // terminal = true the terminal emulators
    Q_INVOKABLE QVariantList appsSupporting(const QString &mime, bool terminal) const;
    // the types of a list an app does not say it can open
    Q_INVOKABLE QStringList unsupported(const QString &appId, const QStringList &mimes) const;
    // the types of a family (all "image/" types the app supports, …) the
    // app opens: used for picture, music and video players
    Q_INVOKABLE QStringList supportedOf(const QString &appId, const QString &prefix) const;
    // make an app the default for MIME types, as the "Default
    // Applications" module does (Default Applications and first in Added
    // Associations); the browser also goes to kdeglobals
    Q_INVOKABLE void setDefault(const QStringList &mimes, const QString &appId);
    Q_INVOKABLE QString defaultFor(const QString &mime) const;
    Q_INVOKABLE QString defaultTerminal() const;
    Q_INVOKABLE void setDefaultTerminal(const QString &appId);
    Q_INVOKABLE QVariantMap app(const QString &appId) const;

    // the folder own definitions are written to (for tests)
    Q_INVOKABLE QString packagesDir() const;

Q_SIGNALS:
    void changed();
    void busyChanged();

private:
    void rebuild(bool mimeDatabase);
    int m_revision = 0;
    bool m_busy = false;
    int m_pending = 0;
};
