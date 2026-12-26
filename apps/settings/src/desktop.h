/*
    Backend for the app's own pages: reads and writes the same settings
    as the KDE modules (kdeglobals, kwinrc, …) and tells the running
    session about changes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class Desktop : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString wallpaper READ wallpaper NOTIFY changed)
    Q_PROPERTY(QString colorScheme READ colorScheme NOTIFY changed)
    Q_PROPERTY(QVariantList accents READ accents CONSTANT)
    Q_PROPERTY(bool lightMode READ lightMode NOTIFY changed)
    Q_PROPERTY(bool blur READ blur WRITE setBlur NOTIFY changed)
    Q_PROPERTY(QString iconTheme READ iconTheme NOTIFY changed)
    Q_PROPERTY(QString cursorTheme READ cursorTheme NOTIFY changed)
    Q_PROPERTY(QString soundTheme READ soundTheme NOTIFY changed)
    Q_PROPERTY(QString userName READ userName CONSTANT)
public:
    explicit Desktop(QObject *parent = nullptr);

    QString wallpaper() const;
    QString colorScheme() const;
    // ReBreeze colour schemes: [{id, lightId, name, color, lightColor}]
    QVariantList accents() const;
    // a light colour scheme is active
    bool lightMode() const;
    Q_INVOKABLE void setLightMode(bool light);
    bool blur() const;
    void setBlur(bool on);
    QString iconTheme() const;
    QString cursorTheme() const;
    QString soundTheme() const;
    QString userName() const;

    Q_INVOKABLE void setColorScheme(const QString &id);
    // re-read everything (e.g. after returning from a KDE module)
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void changed();
    // plasma-apply-colorscheme did not work: what it said
    void colorSchemeFailed(const QString &error);

private:
    QVariantList m_accents;
};
