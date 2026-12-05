/*
    Name and icon of an app by its desktop id (from the .desktop file),
    remembered after the first look-up.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QString>

class AppInfo
{
public:
    struct Entry {
        QString name;
        QString icon;
        bool known = false; // a .desktop file was found
    };
    // program: name of the app's main process, used when no .desktop file
    // has the id as its name
    const Entry &lookup(const QString &desktopId, const QString &program = {});
    // a themed icon named like the program, or ""
    QString programIcon(const QString &program);

private:
    void buildIndex();
    QHash<QString, Entry> m_apps;
    // lower-case id parts, WM classes and program names → app
    QHash<QString, Entry> m_index;
    bool m_indexed = false;
    QHash<QString, QString> m_icons;
};
