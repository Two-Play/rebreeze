/*
    Small helpers for the own pages, so most of them can be plain QML:
    KDE config files (written with "notify", so running Plasma services
    pick the change up), D-Bus calls and properties, short commands and
    a few facts about the system.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QJSValue>
#include <QObject>
#include <QVariant>

class Sys : public QObject
{
    Q_OBJECT
    // bumps after every write, so QML re-reads its read() bindings
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit Sys(QObject *parent = nullptr);

    int revision() const;
    // re-read everything (after an asynchronous change)
    Q_INVOKABLE void touch();

    // file: "kwinrc"; group: "NightColor" or nested "AC/Display"
    Q_INVOKABLE QVariant read(const QString &file, const QString &group, const QString &key, const QVariant &fallback = {}) const;
    Q_INVOKABLE void write(const QString &file, const QString &group, const QString &key, const QVariant &value);
    // remove a key (back to the default)
    Q_INVOKABLE void reset(const QString &file, const QString &group, const QString &key);
    Q_INVOKABLE void removeGroup(const QString &file, const QString &group);
    // several groups at once in one write: {group: {key: value}}; a group
    // with the value null is removed. For files a program watches and
    // rewrites (kwinrulesrc), so it never sees half a change.
    Q_INVOKABLE void writeAll(const QString &file, const QVariantMap &groups);
    Q_INVOKABLE QStringList groups(const QString &file, const QString &group = {}) const;

    // bus: "session" or "system"
    Q_INVOKABLE QVariant call(const QString &bus, const QString &service, const QString &path, const QString &iface,
                              const QString &method, const QVariantList &args = {});
    // the same without waiting (for calls that may ask for a password)
    Q_INVOKABLE void callAsync(const QString &bus, const QString &service, const QString &path, const QString &iface,
                               const QString &method, const QVariantList &args = {});
    Q_INVOKABLE QVariant prop(const QString &bus, const QString &service, const QString &path, const QString &iface,
                                  const QString &name) const;
    // waits up to 30 s (a password may be asked): for tests and scripts;
    // pages use setPropAsync
    Q_INVOKABLE bool setProp(const QString &bus, const QString &service, const QString &path, const QString &iface,
                                 const QString &name, const QVariant &value, const QString &type = {});
    // the same without waiting: when the answer is there the revision goes
    // up (also after a failure, so the pages read the real value again) and
    // callFinished("setProp", ok, error) follows
    Q_INVOKABLE void setPropAsync(const QString &bus, const QString &service, const QString &path, const QString &iface,
                                  const QString &name, const QVariant &value, const QString &type = {});
    // a D-Bus call without waiting: then(value, error) gets the first value
    // of the answer (undefined and the error text if it failed, at most
    // after 5 s). Nothing is called once owner (the page) is gone. Unlike
    // call(), arguments are sent as they come (whole numbers as int).
    Q_INVOKABLE void callThen(QObject *owner, const QString &bus, const QString &service, const QString &path, const QString &iface,
                              const QString &method, const QVariantList &args, const QJSValue &then);
    // emits a D-Bus signal (e.g. KWin's "reloadConfig")
    // a signal on the session bus; numbers in args are sent as int
    Q_INVOKABLE void emitSignal(const QString &path, const QString &iface, const QString &name, const QVariantList &args = {});

    // run a short command and return its output (stdout), at most 5 s
    Q_INVOKABLE QString run(const QString &program, const QStringList &args = {}) const;
    Q_INVOKABLE void start(const QString &program, const QStringList &args = {});
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE bool exists(const QString &path) const;
    // a file below one of the data folders ($XDG_DATA_HOME, …)
    Q_INVOKABLE bool hasData(const QString &relative) const;
    // monitor model from the EDID of a connector ("DP-3"), or ""
    Q_INVOKABLE QString monitorName(const QString &connector) const;
    Q_INVOKABLE bool hasProgram(const QString &program) const;
    // apps that open a MIME type: [{id, name, icon}]; "TerminalEmulator"
    // as type lists the terminals
    Q_INVOKABLE QVariantList appsFor(const QString &mimeType) const;
    // make an app the default for MIME types (mimeapps.list, like KDE)
    Q_INVOKABLE void setDefaultApp(const QStringList &mimeTypes, const QString &desktopId);
    // file names in a folder matching a pattern ("*.desktop")
    Q_INVOKABLE QStringList listDir(const QString &path, const QString &pattern) const;
    // {name, icon, hidden, exec} of a .desktop file by path
    Q_INVOKABLE QVariantMap desktopFile(const QString &path) const;
    Q_INVOKABLE QString homePath() const;
    // a random password from the system's secure source (no look-alike characters)
    Q_INVOKABLE QString randomPassword(int length = 12) const;
    // installed colour schemes: [{id, name, window, view, text, accent}]
    Q_INVOKABLE QVariantList colorSchemes() const;
    // installed wallpapers: [{id (folder or file), name, preview}]
    Q_INVOKABLE QVariantList wallpapers() const;
    // global themes: [{id, name, preview}]
    Q_INVOKABLE QVariantList lookAndFeels() const;
    // application (widget) styles Qt can load
    Q_INVOKABLE QStringList widgetStyles() const;
    // GTK themes (with a GTK 3 or 4 part), by folder name
    Q_INVOKABLE QStringList gtkThemes() const;
    // makes a GTK theme reach the apps KDE's own setting does not: GTK 4 /
    // libadwaita apps (through ~/.config/gtk-4.0/gtk.css) and, if flatpak
    // is true, Flatpak apps (a global user override: theme folders read-only
    // and GTK_THEME); the built-in themes take both back out
    Q_INVOKABLE void applyGtkTheme(const QString &theme, bool flatpak);
    // whether Flatpak apps get the GTK theme (see applyGtkTheme)
    Q_INVOKABLE bool gtkThemeForFlatpak() const;
    // the main colours of a GTK theme, read from its style sheet, for a
    // small drawn preview: {bg, fg, base, text, accent, header, found}
    Q_INVOKABLE QVariantMap gtkThemeColors(const QString &theme) const;
    // languages Plasma is translated into: [{value, text}] (text in that language)
    Q_INVOKABLE QVariantList languages() const;
    // regions (UTF-8 locales installed): [{value: "de_DE.UTF-8", text}]
    Q_INVOKABLE QVariantList regions() const;
    // spell check dictionaries: [{value, text}]
    Q_INVOKABLE QVariantList dictionaries() const;
    // search (KRunner) plugins: [{id, name, description, icon, byDefault}]
    Q_INVOKABLE QVariantList searchPlugins() const;
    // sound themes: [{id, name, sample}] (sample: a sound file to preview)
    Q_INVOKABLE QVariantList soundThemes() const;
    // file types matching a text (name, description or pattern), or the
    // given names: [{name, comment, patterns, icon}]
    Q_INVOKABLE QVariantList mimeTypes(const QString &query, int limit) const;
    Q_INVOKABLE QVariantList mimeTypesNamed(const QStringList &names) const;
    // installed KWin scripts: [{id, name, description, icon, byDefault}]
    Q_INVOKABLE QVariantList kwinScripts() const;
    // background services of kded: [{id, name, description, startup, onDemand}]
    Q_INVOKABLE QVariantList kdedModules() const;
    // web search keywords of KIO: [{id, name, keys}] without hidden ones
    Q_INVOKABLE QVariantList searchProviders() const;
    // on-screen keyboards for Wayland: [{value: desktop file path, text}]
    Q_INVOKABLE QVariantList virtualKeyboards() const;
    // global shortcuts from kglobalaccel: [{component, componentName,
    // action, name, keys, defaults}] (keys as portable text)
    Q_INVOKABLE QVariantList shortcuts() const;
    // set the keys of a global shortcut (portable text, "" = none)
    Q_INVOKABLE bool setShortcut(const QString &component, const QString &action, const QStringList &keys);
    // a key sequence as text, for showing it
    Q_INVOKABLE QString keyText(const QVariant &sequence) const;
    // a key sequence from QML as portable text ("Meta+E")
    Q_INVOKABLE QString keyPortable(const QVariant &sequence) const;
    // font families, only fixed-width ones if fixed
    Q_INVOKABLE QStringList fontFamilies(bool fixed) const;
    // file of an icon in a given theme ("" if the theme has none)
    Q_INVOKABLE QString themeIcon(const QString &theme, const QString &name) const;
    // ~/.config (or $XDG_CONFIG_HOME)
    Q_INVOKABLE QString configPath() const;
    // {name, icon} of an app by its desktop file id ("org.kde.dolphin")
    Q_INVOKABLE QVariantMap appInfo(const QString &desktopId) const;

Q_SIGNALS:
    void changed();
    // an asynchronous callAsync() is answered: ok, or the error text of D-Bus
    void callFinished(const QString &method, bool ok, const QString &error);

private:
    int m_revision = 0;
};
