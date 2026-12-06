/*
    The catalogue: every app the system knows from its AppStream files
    (Fedora and RPM Fusion packages in /usr/share/swcatalog, Flathub in the
    Flatpak caches), merged by id, with what is installed.

    Reading the XML takes a few seconds, so it runs in a thread and the
    result is kept in ~/.cache/rebreeze-store until a source changes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDataStream>
#include <QHash>
#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>

// one way to get an app: a Flatpak from a remote or a distribution package
struct Offer {
    QString kind; // "flatpak" or "package"
    QString origin; // "flathub", "fedora", "rpmfusion-free-45", …
    QString ref; // flatpak: the app id, package: the package name
    QString version;
    // set from the system, not cached
    bool installed = false;
    QString installation; // flatpak: "user" or "system"
};

// one release from <releases>, newest first
struct Release {
    QString version;
    qint64 timestamp = 0;
    QString description; // simple rich text
    QString url;
};

struct App {
    QString id;
    QString name;
    QString summary;
    QString description; // simple rich text: <p>, <ul>, <li>
    QString developer;
    QString icon; // a file path, an icon name or an URL
    QString license;
    QString homepage;
    QString desktopId;
    QStringList categories;
    QStringList keywords;
    QStringList screenshots; // a medium thumbnail each
    QStringList screenshotsFull;
    qint64 released = 0; // newest release, seconds since 1970
    QList<Offer> offers;
    // more facts for the app page
    QHash<QString, QString> urls; // type ("homepage", "bugtracker", "help", …) → address
    QList<Release> releases; // up to a few, newest first
    bool rated = false; // has a <content_rating>
    QHash<QString, QString> rating; // OARS attribute → none, mild, moderate, intense
    QString projectGroup; // KDE, GNOME, …
    bool verified = false; // the developer confirmed the app on Flathub
    int languages = 0; // translations listed
    bool localized = false; // translated into the user's language
    QStringList mimeTypes; // file types it opens
    QString runtime; // Flatpak: the runtime it builds on
    QStringList aliases; // other ids of the same app that were merged into it

    bool installed() const
    {
        for (const Offer &o : offers)
            if (o.installed) return true;
        return false;
    }
};

QDataStream &operator<<(QDataStream &s, const Offer &o);
QDataStream &operator>>(QDataStream &s, Offer &o);
QDataStream &operator<<(QDataStream &s, const Release &r);
QDataStream &operator>>(QDataStream &s, Release &r);
QDataStream &operator<<(QDataStream &s, const App &a);
QDataStream &operator>>(QDataStream &s, App &a);

namespace Catalog
{
// the AppStream files that are read, with what they provide
struct Source {
    QString path;
    QString iconDir; // where its cached icons are (…/icons)
    QString kind; // "flatpak" or "package"
};
QList<Source> sources();

// reads all sources (or the cache when nothing changed); runs long
QList<App> load(const QStringList &languages);

// the main category an AppStream category belongs to ("" = none)
QString mainCategory(const QString &category);
}
