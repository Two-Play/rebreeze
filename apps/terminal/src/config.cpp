/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "shell.h"

#include <KConfigGroup>
#include <KLocalizedString>

#include <QClipboard>
#include <QColor>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QQuickWindow>

#include <pwd.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
struct Scheme {
    const char *id;
    const char *background;
    const char *foreground;
    const char *cursor;
    const char *selection;
    const char *colors[16];
};

// the colours of each scheme: black, red, green, yellow, blue, magenta,
// cyan, white, then the bright ones
const Scheme kSchemes[] = {
    {"rebreeze-dark", "#191919", "#d6d6d6", "#e6e6e6", "#264f78",
     {"#2e2e2e", "#e05561", "#5fb873", "#e2b85a", "#4aa3f0", "#c376de", "#4fbfc9", "#d4d4d4",
      "#6e6e6e", "#ff7a85", "#82d895", "#f2cf7a", "#7cbcff", "#dd9cf1", "#7ddbe3", "#ffffff"}},
    {"rebreeze-light", "#fbfbfb", "#1f1f1f", "#1f1f1f", "#b4d3f5",
     {"#1f1f1f", "#c4272f", "#1d8a3e", "#946200", "#0f5fbf", "#8a3fb0", "#0e7f8a", "#8c8c8c",
      "#5c5c5c", "#de3b44", "#2aa552", "#b07c00", "#2f7fe0", "#a457cc", "#1899a5", "#b8b8b8"}},
    {"breeze", "#232627", "#fcfcfc", "#fcfcfc", "#2a5f8c",
     {"#232627", "#ed1515", "#11d116", "#f67400", "#1d99f3", "#9b59b6", "#1abc9c", "#fcfcfc",
      "#7f8c8d", "#c0392b", "#1cdc9a", "#fdbc4b", "#3daee9", "#8e44ad", "#16a085", "#ffffff"}},
    {"solarized-dark", "#002b36", "#839496", "#93a1a1", "#0b4a5a",
     {"#073642", "#dc322f", "#859900", "#b58900", "#268bd2", "#d33682", "#2aa198", "#eee8d5",
      "#002b36", "#cb4b16", "#586e75", "#657b83", "#839496", "#6c71c4", "#93a1a1", "#fdf6e3"}},
    {"solarized-light", "#fdf6e3", "#657b83", "#586e75", "#e4dcc3",
     {"#073642", "#dc322f", "#859900", "#b58900", "#268bd2", "#d33682", "#2aa198", "#eee8d5",
      "#002b36", "#cb4b16", "#586e75", "#657b83", "#839496", "#6c71c4", "#93a1a1", "#fdf6e3"}},
};

const Scheme *findScheme(const QString &id)
{
    for (const Scheme &s : kSchemes)
        if (id == QLatin1StringView(s.id)) return &s;
    return nullptr;
}

QFont fixedFont()
{
    return QFontDatabase::systemFont(QFontDatabase::FixedFont);
}
}

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-terminalrc"_s))
{
    m_loginShell = Shell::login();

    // the shells in /etc/shells that exist, each program once (/bin/bash
    // and /usr/bin/bash are the same)
    QStringList seen;
    QFile f(u"/etc/shells"_s);
    QStringList paths{m_loginShell};
    if (f.open(QIODevice::ReadOnly)) {
        for (const QByteArray &raw : f.readAll().split('\n')) {
            const QString line = QString::fromLocal8Bit(raw).trimmed();
            if (!line.isEmpty() && !line.startsWith(u'#')) paths << line;
        }
    }
    for (const QString &p : std::as_const(paths)) {
        const QFileInfo info(p);
        const QString name = info.fileName();
        if (!info.isExecutable() || seen.contains(name) || name == u"nologin" || name == u"false") continue;
        seen << name;
        m_shells << QVariantMap{{u"text"_s, name}, {u"value"_s, p}};
    }
}

template<typename T>
T Config::read(const char *key, const T &def) const
{
    return m_config->group(u"General"_s).readEntry(key, def);
}

template<typename T>
void Config::write(const char *key, const T &value)
{
    KConfigGroup g = m_config->group(u"General"_s);
    if (g.readEntry(key, T()) == value && g.hasKey(key)) return;
    g.writeEntry(key, value);
    m_config->sync();
    Q_EMIT changed();
}

QString Config::defaultShell() const
{
    return read("Shell", QString());
}

QString Config::effectiveShell() const
{
    // the user's choice while it can still be run, else the system's default
    const QString chosen = defaultShell();
    const QFileInfo info(chosen);
    return !chosen.isEmpty() && info.isFile() && info.isExecutable() ? chosen : m_loginShell;
}

void Config::setDefaultShell(const QString &v)
{
    write("Shell", v == m_loginShell ? QString() : v);
}

QString Config::fontFamily() const
{
    return read("FontFamily", fixedFont().family());
}

void Config::setFontFamily(const QString &v)
{
    write("FontFamily", v);
}

QVariantList Config::fonts() const
{
    if (m_fonts.isEmpty()) {
        QStringList names;
        for (const QString &family : QFontDatabase::families()) {
            if (!QFontDatabase::isFixedPitch(family) || QFontDatabase::isPrivateFamily(family)) continue;
            if (family.contains(u"Emoji"_s) || family.contains(u"Symbol"_s)) continue;
            names << family;
        }
        const QString current = fontFamily();
        if (!names.contains(current)) names << current;
        names.sort(Qt::CaseInsensitive);
        for (const QString &n : std::as_const(names)) m_fonts << QVariantMap{{u"text"_s, n}, {u"value"_s, n}};
    }
    return m_fonts;
}

qreal Config::fontSize() const
{
    const qreal def = fixedFont().pointSizeF() > 0 ? fixedFont().pointSizeF() : 10;
    return std::clamp(read("FontSize", def), 6.0, 40.0);
}

void Config::setFontSize(qreal v)
{
    write("FontSize", std::clamp(v, 6.0, 40.0));
}

void Config::resetFontSize()
{
    KConfigGroup g = m_config->group(u"General"_s);
    g.deleteEntry("FontSize");
    m_config->sync();
    Q_EMIT changed();
}

QString Config::colorScheme() const
{
    const QString s = read("ColorScheme", u"auto"_s);
    return s == u"auto" || findScheme(s) ? s : u"auto"_s;
}

void Config::setColorScheme(const QString &v)
{
    write("ColorScheme", v);
}

QVariantList Config::schemes() const
{
    return {
        QVariantMap{{u"text"_s, i18n("Like the window")}, {u"value"_s, u"auto"_s}},
        QVariantMap{{u"text"_s, i18n("ReBreeze dark")}, {u"value"_s, u"rebreeze-dark"_s}},
        QVariantMap{{u"text"_s, i18n("ReBreeze light")}, {u"value"_s, u"rebreeze-light"_s}},
        QVariantMap{{u"text"_s, i18n("Breeze")}, {u"value"_s, u"breeze"_s}},
        QVariantMap{{u"text"_s, i18n("Solarized dark")}, {u"value"_s, u"solarized-dark"_s}},
        QVariantMap{{u"text"_s, i18n("Solarized light")}, {u"value"_s, u"solarized-light"_s}},
    };
}

QVariantMap Config::scheme(const QString &id, bool dark) const
{
    const Scheme *s = findScheme(id);
    const bool automatic = !s;
    if (automatic) s = findScheme(dark ? u"rebreeze-dark"_s : u"rebreeze-light"_s);
    QVariantList colors;
    for (const char *c : s->colors) colors << QColor(QLatin1StringView(c));
    QVariantMap m{
        {u"foreground"_s, QColor(QLatin1StringView(s->foreground))},
        {u"cursor"_s, QColor(QLatin1StringView(s->cursor))},
        {u"selection"_s, QColor(QLatin1StringView(s->selection))},
        {u"palette"_s, colors},
        {u"automatic"_s, automatic},
    };
    m[u"background"_s] = QColor(QLatin1StringView(s->background));
    return m;
}

int Config::cursorShape() const
{
    return std::clamp(read("CursorShape", 1), 0, 2);
}

void Config::setCursorShape(int v)
{
    write("CursorShape", v);
}

bool Config::cursorBlink() const
{
    return read("CursorBlink", true);
}

void Config::setCursorBlink(bool v)
{
    write("CursorBlink", v);
}

int Config::scrollbackLines() const
{
    return std::clamp(read("ScrollbackLines", 10000), 0, 100000);
}

void Config::setScrollbackLines(int v)
{
    write("ScrollbackLines", std::clamp(v, 0, 100000));
}

bool Config::copyOnSelect() const
{
    return read("CopyOnSelect", false);
}

void Config::setCopyOnSelect(bool v)
{
    write("CopyOnSelect", v);
}

bool Config::confirmClose() const
{
    return read("ConfirmClose", true);
}

void Config::setConfirmClose(bool v)
{
    write("ConfirmClose", v);
}

qreal Config::backgroundOpacity() const
{
    return std::clamp(read("BackgroundOpacity", 0.85), 0.3, 1.0);
}

void Config::setBackgroundOpacity(qreal v)
{
    write("BackgroundOpacity", std::clamp(v, 0.3, 1.0));
}

bool Config::ownTitleBar() const
{
    return read("OwnTitleBar", false);
}

void Config::setOwnTitleBar(bool v)
{
    write("OwnTitleBar", v);
}

void Config::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

// ---- tests -------------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}

QString TestTools::clipboardText() const
{
    return QGuiApplication::clipboard()->text();
}

void TestTools::setClipboardText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

void TestTools::setPrimaryText(const QString &text)
{
    QClipboard *cb = QGuiApplication::clipboard();
    cb->setText(text, cb->supportsSelection() ? QClipboard::Selection : QClipboard::Clipboard);
}

void TestTools::key(QWindow *window, int key, int modifiers)
{
    if (!window) return;
    for (QEvent::Type type : {QEvent::KeyPress, QEvent::KeyRelease}) {
        QKeyEvent e(type, key, Qt::KeyboardModifiers(modifiers));
        QCoreApplication::sendEvent(window, &e);
    }
}

bool TestTools::shortcutPasses(QObject *item, int key, int modifiers)
{
    // the same question Qt asks before it looks for a shortcut
    QKeyEvent e(QEvent::ShortcutOverride, key, Qt::KeyboardModifiers(modifiers));
    e.ignore();
    QCoreApplication::sendEvent(item, &e);
    return !e.isAccepted();
}
#endif
