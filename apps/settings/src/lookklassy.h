/*
    Presets of the Klassy window frame, like klassy-settings keeps them:
    in klassy/windecopresetsrc as [Windeco Preset <name>] groups with
    every option of the frame (choices by name) plus KwinBorderSize,
    KwinButtonsOnLeft and KwinButtonsOnRight from kwinrc. Klassy's own
    presets come as .klpw files next to its settings module; those that
    were never copied into windecopresetsrc are listed from there.
    Using a preset writes its options into klassy/klassyrc (options at
    their default are removed) and its border and buttons into kwinrc.
    Preset files have a [Klassy Window Decoration Preset File] group
    with Klassy's version and one preset group.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class LookKlassy : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit LookKlassy(QObject *parent = nullptr);
    int revision() const { return m_revision; }

    // Klassy's version ("6.7.3"), from its own preset files; "" if unknown
    Q_INVOKABLE QString version() const;
    // [{name, bundled, saved (in windecopresetsrc)}] sorted by name
    Q_INVOKABLE QVariantList presets() const;
    // "" or why it failed
    Q_INVOKABLE QString applyPreset(const QString &name);
    // saves the current settings as a preset (replaces one of that name)
    Q_INVOKABLE QString savePreset(const QString &name);
    Q_INVOKABLE bool removePreset(const QString &name);
    // {name, error, warning}: copies the preset of a .klpw file into
    // windecopresetsrc; warning when it was made by another version
    Q_INVOKABLE QVariantMap importPreset(const QString &fileUrl);
    Q_INVOKABLE QString exportPreset(const QString &name, const QString &fileUrl);

Q_SIGNALS:
    void changed();

private:
    void bump();
    int m_revision = 0;
};
