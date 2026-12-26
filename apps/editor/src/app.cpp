/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "app.h"

#include <KWindowSystem>

#include <QClipboard>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QApplication>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMenu>
#include <QMouseEvent>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMimeDatabase>
#include <QQuickWindow>
#include <QSaveFile>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
const QString kService = u"org.kde.rebreeze.editor"_s;
const QString kPath = u"/Editor"_s;
}

App::App(const QStringList &files, int line, QObject *parent)
    : QObject(parent)
    , m_files(files)
    , m_line(line)
{
}

void App::trackMenuBar(bool on)
{
    if (on == m_trackMenuBar) return;
    m_trackMenuBar = on;
    m_menuPointer = {};
    if (on) qApp->installEventFilter(this);
    else qApp->removeEventFilter(this);
}

bool App::eventFilter(QObject *watched, QEvent *event)
{
    if (!m_trackMenuBar) return false;
    const auto type = event->type();
    if (type != QEvent::MouseMove && type != QEvent::KeyPress) return false;
    auto *menu = qobject_cast<QMenu *>(QApplication::activePopupWidget());
    if (!menu) return false;
    if (type == QEvent::MouseMove) {
        // the same move reaches the popup's window and the menu itself
        const QPointF at = static_cast<QMouseEvent *>(event)->globalPosition();
        if (at != m_menuPointer) {
            m_menuPointer = at;
            Q_EMIT menuPointerMoved(at);
        }
        return false;
    }
    if (watched != menu) return false;
    // only in the menu of the bar itself, not in one of its submenus, and
    // Right only where it does not open a submenu
    const int key = static_cast<QKeyEvent *>(event)->key();
    const bool topLevel = !qobject_cast<QMenu *>(menu->parentWidget());
    if (!topLevel) return false;
    if (key == Qt::Key_Left) {
        Q_EMIT menuStepRequested(-1);
        return true;
    }
    if (key == Qt::Key_Right && !(menu->activeAction() && menu->activeAction()->menu())) {
        Q_EMIT menuStepRequested(1);
        return true;
    }
    return false;
}

QString App::homePath() const
{
    return QDir::homePath();
}

bool App::handOver(const QStringList &files)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.interface()) return false;
    if (!bus.interface()->isServiceRegistered(kService)) return false;
    QDBusMessage m = QDBusMessage::createMethodCall(kService, kPath, kService, u"open"_s);
    m << files << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
    const QDBusMessage reply = bus.call(m, QDBus::Block, 3000);
    return reply.type() == QDBusMessage::ReplyMessage;
}

bool App::registerService()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return false;
    bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots);
    return bus.registerService(kService);
}

void App::open(const QStringList &files, const QString &activationToken)
{
    QStringList abs;
    for (const QString &f : files) abs << QFileInfo(f).absoluteFilePath();
    Q_EMIT openRequested(abs, activationToken);
}

void App::activate(QWindow *window, const QString &token)
{
    if (!window) return;
    if (!token.isEmpty()) KWindowSystem::setCurrentXdgActivationToken(token);
    KWindowSystem::activateWindow(window);
    window->requestActivate();
}

bool App::exists(const QString &path) const
{
    return !path.isEmpty() && QFileInfo::exists(path);
}

bool App::isDir(const QString &path) const
{
    return !path.isEmpty() && QFileInfo(path).isDir();
}

QString App::absolutePath(const QString &path) const
{
    return QFileInfo(path).absoluteFilePath();
}

QString App::canonicalPath(const QString &path) const
{
    const QFileInfo info(path);
    const QString real = info.canonicalFilePath();
    return real.isEmpty() ? info.absoluteFilePath() : real;
}

QString App::fileName(const QString &path) const
{
    return QFileInfo(path).fileName();
}

QString App::folderOf(const QString &path) const
{
    return QFileInfo(path).absolutePath();
}

QString App::toLocalFile(const QUrl &url) const
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString();
}

QUrl App::toUrl(const QString &path) const
{
    return QUrl::fromLocalFile(path);
}

QString App::formatSize(qint64 bytes) const
{
    return QLocale().formattedDataSize(bytes);
}

QString App::iconFor(const QString &path) const
{
    static QMimeDatabase db;
    if (QFileInfo(path).isDir()) return u"folder"_s;
    return db.mimeTypeForFile(path, QMimeDatabase::MatchExtension).iconName();
}

QVariantMap App::commentMarks(const QString &language) const
{
    static const QStringList slashes = {
        u"C++"_s, u"C"_s, u"Java"_s, u"JavaScript"_s, u"TypeScript"_s, u"JavaScript React (JSX)"_s, u"TypeScript React (TSX)"_s,
        u"QML"_s, u"Rust"_s, u"Go"_s, u"C#"_s, u"Kotlin"_s, u"Swift"_s, u"Dart"_s, u"Scala"_s, u"GLSL"_s, u"Objective-C"_s,
        u"Objective-C++"_s, u"PHP/PHP"_s, u"SCSS"_s, u"LESSCSS"_s, u"Groovy"_s, u"D"_s, u"Zig"_s, u"Vala"_s, u"Protobuf"_s,
        u"CUDA"_s, u"OpenCL"_s, u"ISO C++"_s, u"Solidity"_s, u"Verilog"_s, u"JSON5"_s, u"Jsonnet"_s, u"Haxe"_s,
    };
    static const QStringList hashes = {
        u"Python"_s, u"Bash"_s, u"Zsh"_s, u"Fish"_s, u"Perl"_s, u"Ruby"_s, u"YAML"_s, u"TOML"_s, u"CMake"_s, u"Makefile"_s,
        u"R Script"_s, u"Dockerfile"_s, u"Nix"_s, u"Meson"_s, u"PowerShell"_s, u"Elixir"_s, u"Tcl/Tk"_s, u"Julia"_s,
        u"Crystal"_s, u"Nim"_s, u"GDScript"_s, u"Desktop"_s, u"Diff"_s, u"Apache Configuration"_s, u"Git Ignore"_s,
        u"Sieve"_s, u"AWK"_s, u"Cython"_s, u"Gnuplot"_s, u"QMake"_s, u"Spec"_s,
    };
    static const QStringList dashes = {u"SQL"_s, u"SQL (MySQL)"_s, u"SQL (PostgreSQL)"_s, u"SQLite"_s, u"Lua"_s, u"Haskell"_s,
                                       u"Ada"_s, u"VHDL"_s, u"Elm"_s, u"PureScript"_s, u"Idris"_s};
    static const QStringList semicolons = {u"INI Files"_s, u"Common Lisp"_s, u"Scheme"_s, u"Clojure"_s, u"Emacs Lisp"_s,
                                           u"Intel x86 (NASM)"_s, u"GNU Assembler"_s, u"Asm6502"_s};
    static const QStringList percents = {u"LaTeX"_s, u"Matlab"_s, u"Octave"_s, u"Erlang"_s, u"PostScript"_s, u"BibTeX"_s, u"Prolog"_s};
    static const QStringList markup = {u"HTML"_s, u"XML"_s, u"Markdown"_s, u"SVG"_s, u"XML (Debug)"_s, u"XSLT"_s, u"Vue"_s, u"PHP (HTML)"_s};
    static const QStringList cssLike = {u"CSS"_s};

    QString line, start, end;
    if (slashes.contains(language)) {
        line = u"//"_s;
        start = u"/*"_s;
        end = u"*/"_s;
    } else if (hashes.contains(language)) {
        line = u"#"_s;
    } else if (dashes.contains(language)) {
        line = u"--"_s;
    } else if (semicolons.contains(language)) {
        line = u";"_s;
    } else if (percents.contains(language)) {
        line = u"%"_s;
    } else if (markup.contains(language)) {
        start = u"<!--"_s;
        end = u"-->"_s;
    } else if (cssLike.contains(language)) {
        start = u"/*"_s;
        end = u"*/"_s;
    } else if (language == u"Fortran"_s) {
        line = u"!"_s;
    } else if (language == u"Visual Basic"_s || language == u"VBScript"_s) {
        line = u"'"_s;
    } else if (language == u"Batch"_s || language == u"MS-DOS Batch"_s) {
        line = u"REM"_s;
    } else if (language == u"Pascal"_s) {
        line = u"//"_s;
        start = u"{"_s;
        end = u"}"_s;
    } else {
        // plain text and anything unknown: the most common mark
        line = u"#"_s;
    }
    return {{u"line"_s, line}, {u"blockStart"_s, start}, {u"blockEnd"_s, end}};
}

QString App::languageFromContent(const QString &firstLine) const
{
    const QString l = firstLine.trimmed();
    if (l.startsWith(u"#!")) {
        static const QList<QPair<QString, QString>> map = {
            {u"python"_s, u"Python"_s}, {u"bash"_s, u"Bash"_s}, {u"zsh"_s, u"Zsh"_s}, {u"fish"_s, u"Fish"_s},
            {u"perl"_s, u"Perl"_s}, {u"ruby"_s, u"Ruby"_s}, {u"node"_s, u"JavaScript"_s}, {u"php"_s, u"PHP/PHP"_s},
            {u"lua"_s, u"Lua"_s}, {u"/sh"_s, u"Bash"_s}, {u" sh"_s, u"Bash"_s}, {u"awk"_s, u"AWK"_s},
        };
        for (const auto &m : map)
            if (l.contains(m.first)) return m.second;
    }
    if (l.startsWith(u"<?xml")) return u"XML"_s;
    if (l.startsWith(u"<!DOCTYPE html", Qt::CaseInsensitive) || l.startsWith(u"<html", Qt::CaseInsensitive)) return u"HTML"_s;
    return {};
}

// ---- session --------------------------------------------------------------------

QString App::sessionFolder() const
{
    return QStandardPaths::writableLocation(QStandardPaths::StateLocation);
}

bool App::saveSession(const QVariantList &tabs, int current)
{
    // a second editor must not overwrite or delete the first one's texts
    if (!m_ownsSession) return false;
    const QString folder = sessionFolder();
    // the unsaved texts are private
    QDir().mkpath(folder + u"/texts"_s, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    bool complete = true;
    QJsonArray list;
    QSet<QString> kept;
    int n = 0;
    for (const QVariant &v : tabs) {
        QVariantMap t = v.toMap();
        const QString text = t.take(u"text"_s).toString();
        QJsonObject o = QJsonObject::fromVariantMap(t);
        if (t.value(u"modified"_s).toBool() || t.value(u"path"_s).toString().isEmpty()) {
            // the unsaved text in a file of its own
            const QString name = u"texts/%1.txt"_s.arg(++n);
            QSaveFile f(folder + u'/' + name);
            bool written = false;
            if (f.open(QIODevice::WriteOnly)) {
                f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
                const QByteArray bytes = text.toUtf8();
                written = f.write(bytes) == bytes.size() && f.commit();
                if (written) {
                    o[u"textFile"_s] = name;
                    kept.insert(name);
                }
            }
            // the text is not safe: the caller must say so
            if (!written) complete = false;
        }
        list.append(o);
    }
    // texts of tabs that are gone
    QDir texts(folder + u"/texts"_s);
    for (const QString &f : texts.entryList(QDir::Files))
        if (!kept.contains(u"texts/"_s + f)) texts.remove(f);
    QJsonObject root{{u"version"_s, 1}, {u"current"_s, current}, {u"tabs"_s, list}};
    QSaveFile f(folder + u"/session.json"_s);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    const QByteArray json = QJsonDocument(root).toJson();
    return f.write(json) == json.size() && f.commit() && complete;
}

void App::clearSession()
{
    if (!m_ownsSession) return;
    const QString folder = sessionFolder();
    QDir texts(folder + u"/texts"_s);
    for (const QString &f : texts.entryList(QDir::Files)) texts.remove(f);
    QFile::remove(folder + u"/session.json"_s);
}

QVariantMap App::loadSession() const
{
    const QString folder = sessionFolder();
    QFile f(folder + u"/session.json"_s);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
    QVariantList tabs;
    for (const QJsonValue &v : root.value(u"tabs"_s).toArray()) {
        QVariantMap t = v.toObject().toVariantMap();
        const QString textFile = t.value(u"textFile"_s).toString();
        if (!textFile.isEmpty()) {
            QFile tf(folder + u'/' + textFile);
            if (tf.open(QIODevice::ReadOnly)) t[u"text"_s] = QString::fromUtf8(tf.readAll());
            else t.remove(u"textFile"_s);
        }
        tabs << t;
    }
    return {{u"current"_s, root.value(u"current"_s).toInt()}, {u"tabs"_s, tabs}};
}

// ---- the folder tree --------------------------------------------------------------

WorkspaceModel::WorkspaceModel(QObject *parent)
    : QFileSystemModel(parent)
{
    setFilter(QDir::AllDirs | QDir::Files | QDir::NoDotAndDotDot);
    setReadOnly(true);
    setResolveSymlinks(true);
}

void WorkspaceModel::setFolder(const QString &f)
{
    if (m_folder == f) return;
    m_folder = f;
    if (!f.isEmpty()) setRootPath(f);
    Q_EMIT folderChanged();
}

QModelIndex WorkspaceModel::folderIndex() const
{
    return m_folder.isEmpty() ? QModelIndex() : index(m_folder);
}

QModelIndex WorkspaceModel::indexFor(const QString &path) const
{
    return index(path);
}

int WorkspaceModel::columnCount(const QModelIndex &) const
{
    return 1;
}

QVariant WorkspaceModel::data(const QModelIndex &index, int role) const
{
    switch (role) {
    case IconNameRole: {
        static QMimeDatabase db;
        if (isDir(index)) return u"folder"_s;
        return db.mimeTypeForFile(filePath(index), QMimeDatabase::MatchExtension).iconName();
    }
    case PathRole:
        return filePath(index);
    case IsFolderRole:
        return isDir(index);
    }
    return QFileSystemModel::data(index, role);
}

QHash<int, QByteArray> WorkspaceModel::roleNames() const
{
    QHash<int, QByteArray> r = QFileSystemModel::roleNames();
    r[IconNameRole] = "iconName";
    r[PathRole] = "path";
    r[IsFolderRole] = "isFolder";
    return r;
}

// ---- tests ------------------------------------------------------------------------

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

QString TestTools::env(const QString &name) const
{
    return qEnvironmentVariable(name.toLocal8Bit().constData());
}

QString TestTools::readHex(const QString &path) const
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromLatin1(f.readAll().toHex());
}

bool TestTools::writeHex(const QString &path, const QString &hex)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return false;
    const QByteArray bytes = QByteArray::fromHex(hex.toLatin1());
    return f.write(bytes) == bytes.size();
}

QString TestTools::readUtf8(const QString &path) const
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.readAll());
}

bool TestTools::writeUtf8(const QString &path, const QString &text)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return false;
    const QByteArray bytes = text.toUtf8();
    return f.write(bytes) == bytes.size();
}

bool TestTools::remove(const QString &path)
{
    return QFile::remove(path);
}

qint64 TestTools::elapsed() const
{
    static QElapsedTimer t;
    if (!t.isValid()) t.start();
    return t.elapsed();
}
#endif
