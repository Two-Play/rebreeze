/*
    Sound themes for the "System sounds" page (replaces kcm_soundtheme):
    the installed themes with description and the themes they build on,
    the file of a named sound in a theme (following "Inherits" and the
    freedesktop fallback like libcanberra), previewing a sound, and
    installing themes from an archive into ~/.local/share/sounds (what
    the KDE module's "Install from File…" does) or removing them again.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class QProcess;

class DevicesSoundThemes : public QObject
{
    Q_OBJECT
    // bumps when themes were installed or removed
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    // the sound file that plays right now ("" when none)
    Q_PROPERTY(QString playing READ playing NOTIFY playingChanged)
public:
    explicit DevicesSoundThemes(QObject *parent = nullptr);

    int revision() const { return m_revision; }
    QString playing() const { return m_playing; }

    // [{id, name, comment, inherits: [ids], example, removable}]
    Q_INVOKABLE QVariantList themes() const;
    // the first of the named sounds the theme (or what it builds on) has, or ""
    Q_INVOKABLE QString soundFile(const QString &theme, const QStringList &names) const;
    // plays a file (stops what plays); stop() ends it
    Q_INVOKABLE void play(const QString &file);
    Q_INVOKABLE void stop();
    // installs every theme in an archive (.tar.*, .zip) or folder; returns
    // the ids installed, empty on failure (error() tells why)
    Q_INVOKABLE QStringList install(const QString &path);
    Q_INVOKABLE QString error() const { return m_error; }
    // removes a theme the user installed (in ~/.local/share/sounds)
    Q_INVOKABLE bool remove(const QString &id);

Q_SIGNALS:
    void changed();
    void playingChanged();

private:
    QString themeDir(const QString &id) const;
    int m_revision = 0;
    QString m_playing;
    QString m_error;
    QProcess *m_player = nullptr;
};
