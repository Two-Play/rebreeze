/*
    Backend of the page "Login screen": reads the settings of the login
    manager in use (SDDM or Plasma Login), lists themes, sessions and users,
    and saves through the same root helpers KDE's modules use (KAuth over
    the system bus: org.kde.kcontrol.kcmsddm / kcmplasmalogin). The helpers
    ask for the administrator password through polkit.

    The arguments of every helper call are built by own functions
    (…Args), so they can be checked without saving anything.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class LookLogin : public QObject
{
    Q_OBJECT
    // a helper call is running (waiting for the password or the helper)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    // bumps after a successful save, so QML re-reads the settings
    Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)
public:
    explicit LookLogin(QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    int revision() const { return m_revision; }

    // "sddm", "plasmalogin" (the enabled one) or "" (none of both)
    Q_INVOKABLE QString manager() const;
    // whether a login manager is installed at all
    Q_INVOKABLE bool installed(const QString &manager) const;

    // ---- SDDM ----
    // the effective settings: {"Group/Key": value} (SDDM reads
    // /usr/lib/sddm/sddm.conf.d, /etc/sddm.conf.d, /etc/sddm.conf in turn)
    Q_INVOKABLE QVariantMap sddmSettings() const;
    // [{id, name, description, author, preview, path, configFile,
    //   background (file or ""), showClock, local}]
    Q_INVOKABLE QVariantList sddmThemes() const;
    // the arguments of "save": all settings in values ("Group/Key"),
    // plus the theme's own background and clock (background "" = colour)
    Q_INVOKABLE QVariantMap sddmSaveArgs(const QVariantMap &values, const QString &themeId, const QString &background, bool showClock) const;
    // apply the Plasma look (cursor, fonts, screens, keyboard) to SDDM
    Q_INVOKABLE QVariantMap sddmSyncArgs() const;
    Q_INVOKABLE QVariantMap sddmResetArgs() const;
    // install a theme archive / remove an installed theme
    Q_INVOKABLE QVariantMap sddmInstallArgs(const QString &archive) const;
    Q_INVOKABLE QVariantMap sddmRemoveArgs(const QString &themePath) const;

    // ---- Plasma Login ----
    // effective settings {"Group/Key": value}; wallpaper settings as
    // "Greeter/Wallpaper/<plugin>/General/<key>"
    Q_INVOKABLE QVariantMap plasmaLoginSettings() const;
    // the arguments of "save": the new /etc/plasmalogin.conf (the current
    // one with changes applied; a null value removes a key) and the
    // wallpaper files the helper copies to the greeter's home
    Q_INVOKABLE QVariantMap plasmaLoginSaveArgs(const QVariantMap &changes) const;
    // copies of the user's Plasma settings for the greeter
    Q_INVOKABLE QVariantMap plasmaLoginSyncArgs() const;

    // ---- common ----
    // sessions: [{value: file name, text}]
    Q_INVOKABLE QVariantList sessions() const;
    // users that may log in: [{value: login, text}]
    Q_INVOKABLE QVariantList users(int minUid, int maxUid) const;
    // wallpaper plugins: [{value: id, text: name}]; systemOnly leaves out
    // the ones in the home (a login screen cannot read them)
    Q_INVOKABLE QVariantList wallpaperPlugins(bool systemOnly) const;
    // UID_MIN/UID_MAX of /etc/login.defs
    Q_INVOKABLE QVariantList uidRange() const;

    // the pictures a slide show goes through: [{key, preview, name}],
    // key as the slide show keeps it in UncheckedSlides (a picture's
    // path, or a wallpaper package's folder with "/"); "" or
    // "preferred://wallpaperlocations" = the installed wallpapers
    Q_INVOKABLE QVariantList slides(const QStringList &paths, int limit) const;

    // run a helper action ("org.kde.kcontrol.kcmsddm.save") without
    // waiting; args from the …Args functions ("_files": {key: path} are
    // opened here and sent as file descriptors). done() when it ends.
    Q_INVOKABLE void perform(const QString &action, const QVariantMap &args);

Q_SIGNALS:
    void busyChanged();
    void revisionChanged();
    void done(const QString &action, bool ok, const QString &message);

private:
    bool m_busy = false;
    int m_revision = 0;
};
