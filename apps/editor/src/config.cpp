/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"
#include "document.h"

#include <KConfigGroup>

#include <QFileInfo>
#include <QFontDatabase>
#include <QWindow>

using namespace Qt::StringLiterals;

namespace
{
QFont fixedFont()
{
    return QFontDatabase::systemFont(QFontDatabase::FixedFont);
}
}

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-editorrc"_s))
{
    Document::setHighlightLimit(qint64(highlightLimit()) * 1024 * 1024);
    m_syncTimer.setSingleShot(true);
    m_syncTimer.setInterval(500);
    connect(&m_syncTimer, &QTimer::timeout, this, [this] { m_config->sync(); });
}

Config::~Config()
{
    if (m_syncTimer.isActive()) m_config->sync();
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
    if (g.hasKey(key) && g.readEntry(key, T()) == value) return;
    g.writeEntry(key, value);
    m_syncTimer.start();
    Q_EMIT changed();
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
    g.deleteEntry("Zoom");
    m_config->sync();
    Q_EMIT changed();
}

int Config::zoom() const
{
    return std::clamp(read("Zoom", 100), 30, 400);
}

void Config::setZoom(int v)
{
    write("Zoom", std::clamp(v, 30, 400));
}

int Config::tabWidth() const
{
    return std::clamp(read("TabWidth", 4), 1, 16);
}

void Config::setTabWidth(int v)
{
    write("TabWidth", std::clamp(v, 1, 16));
}

bool Config::insertSpaces() const
{
    return read("InsertSpaces", true);
}

void Config::setInsertSpaces(bool v)
{
    write("InsertSpaces", v);
}

bool Config::autoIndent() const
{
    return read("AutoIndent", true);
}

void Config::setAutoIndent(bool v)
{
    write("AutoIndent", v);
}

bool Config::wordWrap() const
{
    return read("WordWrap", false);
}

void Config::setWordWrap(bool v)
{
    write("WordWrap", v);
}

bool Config::showWhitespace() const
{
    return read("ShowWhitespace", false);
}

void Config::setShowWhitespace(bool v)
{
    write("ShowWhitespace", v);
}

bool Config::showLineEndings() const
{
    return read("ShowLineEndings", false);
}

void Config::setShowLineEndings(bool v)
{
    write("ShowLineEndings", v);
}

bool Config::showLineNumbers() const
{
    return read("ShowLineNumbers", true);
}

void Config::setShowLineNumbers(bool v)
{
    write("ShowLineNumbers", v);
}

bool Config::highlightCurrentLine() const
{
    return read("HighlightCurrentLine", true);
}

void Config::setHighlightCurrentLine(bool v)
{
    write("HighlightCurrentLine", v);
}

bool Config::folding() const
{
    return read("Folding", true);
}

void Config::setFolding(bool v)
{
    write("Folding", v);
}

bool Config::restoreSession() const
{
    return read("RestoreSession", true);
}

void Config::setRestoreSession(bool v)
{
    write("RestoreSession", v);
}

bool Config::ownTitleBar() const
{
    return read("OwnTitleBar", false);
}

void Config::setOwnTitleBar(bool v)
{
    write("OwnTitleBar", v);
}

bool Config::sidePanel() const
{
    return read("SidePanel", false);
}

void Config::setSidePanel(bool v)
{
    write("SidePanel", v);
}

int Config::sidePanelWidth() const
{
    return std::clamp(read("SidePanelWidth", 260), 160, 800);
}

void Config::setSidePanelWidth(int v)
{
    write("SidePanelWidth", std::clamp(v, 160, 800));
}

QString Config::workspace() const
{
    const QString w = read("Workspace", QString());
    return QFileInfo(w).isDir() ? w : QString();
}

void Config::setWorkspace(const QString &v)
{
    write("Workspace", v);
}

int Config::highlightLimit() const
{
    return std::clamp(read("HighlightLimit", 2), 1, 64);
}

void Config::setHighlightLimit(int v)
{
    v = std::clamp(v, 1, 64);
    Document::setHighlightLimit(qint64(v) * 1024 * 1024);
    write("HighlightLimit", v);
}

QString Config::newEncoding() const
{
    return read("NewEncoding", u"UTF-8"_s);
}

void Config::setNewEncoding(const QString &v)
{
    write("NewEncoding", v);
}

QString Config::newLineEnding() const
{
    return read("NewLineEnding", u"LF"_s);
}

void Config::setNewLineEnding(const QString &v)
{
    write("NewLineEnding", v);
}

QStringList Config::recentFiles() const
{
    return m_config->group(u"Recent"_s).readEntry("Files", QStringList());
}

void Config::addRecentFile(const QString &path)
{
    if (path.isEmpty()) return;
    QStringList list = recentFiles();
    list.removeAll(path);
    list.prepend(path);
    while (list.size() > 12) list.removeLast();
    m_config->group(u"Recent"_s).writeEntry("Files", list);
    m_config->sync();
    Q_EMIT recentChanged();
}

void Config::clearRecentFiles()
{
    m_config->group(u"Recent"_s).deleteEntry("Files");
    m_config->sync();
    Q_EMIT recentChanged();
}

void Config::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}
