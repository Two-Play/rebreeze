/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "picker.h"
#include "files.h"
#include "testhooks.h"

#include <KIO/StatJob>
#include <KLocalizedString>
#include <KWindowSystem>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QDir>
#include <QFileInfo>
#include <QJSValue>
#include <QJsonDocument>
#include <QJsonValue>
#include <QLoggingCategory>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QQuickWindow>

using namespace Qt::StringLiterals;
using namespace PortalTypes;

Q_LOGGING_CATEGORY(PICKER, "rebreeze.files.picker", QtInfoMsg)

// ---- D-Bus types ----------------------------------------------------------------

QDBusArgument &operator<<(QDBusArgument &arg, const FilterRule &r)
{
    arg.beginStructure();
    arg << r.type << r.pattern;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, FilterRule &r)
{
    arg.beginStructure();
    arg >> r.type >> r.pattern;
    arg.endStructure();
    return arg;
}
QDBusArgument &operator<<(QDBusArgument &arg, const Filter &f)
{
    arg.beginStructure();
    arg << f.name << f.rules;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, Filter &f)
{
    arg.beginStructure();
    arg >> f.name >> f.rules;
    arg.endStructure();
    return arg;
}
QDBusArgument &operator<<(QDBusArgument &arg, const ChoiceOption &o)
{
    arg.beginStructure();
    arg << o.id << o.label;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, ChoiceOption &o)
{
    arg.beginStructure();
    arg >> o.id >> o.label;
    arg.endStructure();
    return arg;
}
QDBusArgument &operator<<(QDBusArgument &arg, const Choice &c)
{
    arg.beginStructure();
    arg << c.id << c.label << c.options << c.selected;
    arg.endStructure();
    return arg;
}
const QDBusArgument &operator>>(const QDBusArgument &arg, Choice &c)
{
    arg.beginStructure();
    arg >> c.id >> c.label >> c.options >> c.selected;
    arg.endStructure();
    return arg;
}

// an option that is a D-Bus structure arrives as QDBusArgument
template<typename T>
static T fromOption(const QVariantMap &options, const QString &key)
{
    const QVariant v = options.value(key);
    if (!v.isValid()) return T();
    if (v.canConvert<QDBusArgument>()) return qdbus_cast<T>(v.value<QDBusArgument>());
    return v.value<T>();
}

// "ay" paths end with a NUL byte
static QString pathOption(const QVariantMap &options, const QString &key)
{
    QByteArray bytes = options.value(key).toByteArray();
    while (bytes.endsWith('\0')) bytes.chop(1);
    return QFile::decodeName(bytes);
}

static QStringList byteArrayList(const QVariant &v)
{
    QStringList out;
    if (!v.canConvert<QDBusArgument>()) return out;
    const QDBusArgument arg = v.value<QDBusArgument>();
    arg.beginArray();
    while (!arg.atEnd()) {
        QByteArray b;
        arg >> b;
        while (b.endsWith('\0')) b.chop(1);
        out.append(QFile::decodeName(b));
    }
    arg.endArray();
    return out;
}

// GTK writes mnemonics as "_Open"; the dialog shows plain text
static QString plainLabel(QString label)
{
    label.replace(u"__"_s, u"\x01"_s);
    label.remove(u'_');
    label.replace(u"\x01"_s, u"_"_s);
    return label;
}

// ---- the request --------------------------------------------------------------------

PickerRequest::PickerRequest(PickerPortal *portal, const QDBusMessage &call, const QString &handle, QQuickWindow *window)
    : QObject(portal)
    , m_portal(portal)
    , m_call(call)
    , m_handle(handle)
    , m_window(window)
{
    if (!handle.isEmpty()) QDBusConnection::sessionBus().registerObject(handle, this, QDBusConnection::ExportAllSlots);
    connect(window, SIGNAL(finished(QVariant)), this, SLOT(onFinished(QVariant)));
}

PickerRequest::~PickerRequest()
{
    if (!m_handle.isEmpty()) QDBusConnection::sessionBus().unregisterObject(m_handle);
    if (m_window) m_window->deleteLater();
}

void PickerRequest::onFinished(const QVariant &result)
{
    finish(result.toMap());
}

void PickerRequest::Close()
{
    qCInfo(PICKER) << "request closed by the app" << m_handle;
    // no Response after Close; the call still gets its answer
    reply(2, {});
}

void PickerRequest::finish(const QVariantMap &result)
{
    if (!result.value(u"accepted"_s).toBool()) {
        reply(1, {});
        return;
    }
    QVariantMap results;
    QStringList uris;
    const QVariantList urls = result.value(u"urls"_s).toList();
    if (!saveFiles.isEmpty()) {
        // SaveFiles: the folder, each name in it
        const QUrl folder = urls.isEmpty() ? QUrl() : PickerPortal::toLocal(QUrl(urls.first().toString()));
        if (folder.isLocalFile()) {
            const QDir dir(folder.toLocalFile());
            for (const QString &given : std::as_const(saveFiles)) {
                // the app's name is only a name: no folder part, never "." or ".."
                const QString name = given.mid(given.lastIndexOf(u'/') + 1);
                if (name.isEmpty() || name == u"."_s || name == u".."_s) {
                    qCWarning(PICKER) << "left out, not a file name:" << given;
                    continue;
                }
                uris.append(QString::fromUtf8(QUrl::fromLocalFile(dir.filePath(name)).toEncoded()));
            }
        }
    } else {
        for (const QVariant &v : urls) {
            const QUrl url(v.toString());
            QUrl local = PickerPortal::toLocal(url);
            // a new file in a folder of another place: the folder is mounted
            if (local.isEmpty() && !url.isLocalFile()) {
                const QUrl folder = PickerPortal::toLocal(url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash));
                if (folder.isLocalFile()) local = QUrl::fromLocalFile(QDir(folder.toLocalFile()).filePath(url.fileName()));
            }
            if (local.isLocalFile()) uris.append(QString::fromUtf8(local.toEncoded()));
            else qCWarning(PICKER) << "left out, not reachable as a local file:" << url;
        }
    }
    if (uris.isEmpty()) {
        // nothing the app could open
        reply(2, {});
        return;
    }
    results.insert(u"uris"_s, uris);

    ChoiceResults chosen;
    const QVariantList values = result.value(u"choices"_s).toList();
    for (const QVariant &v : values) {
        const QVariantMap m = v.toMap();
        chosen.append({m.value(u"id"_s).toString(), m.value(u"value"_s).toString()});
    }
    if (!chosen.isEmpty()) results.insert(u"choices"_s, QVariant::fromValue(chosen));

    const int filter = result.value(u"filter"_s, -1).toInt();
    if (filter >= 0 && filter < filters.size()) results.insert(u"current_filter"_s, QVariant::fromValue(filters.at(filter)));
    reply(0, results);
}

void PickerRequest::reply(uint response, const QVariantMap &results)
{
    if (m_replied) return;
    m_replied = true;
    qCInfo(PICKER) << "response" << response << results.value(u"uris"_s).toStringList();
    QDBusMessage answer = m_call.createReply({response, results});
    QDBusConnection::sessionBus().send(answer);
    if (m_window) m_window->close();
    m_portal->requestDone(this);
}

// ---- the service ----------------------------------------------------------------------

PickerPortal::PickerPortal(QQmlEngine *engine, QObject *parent)
    : QObject(parent)
    , m_engine(engine)
{
    qDBusRegisterMetaType<FilterRule>();
    qDBusRegisterMetaType<QList<FilterRule>>();
    qDBusRegisterMetaType<Filter>();
    qDBusRegisterMetaType<FilterList>();
    qDBusRegisterMetaType<ChoiceOption>();
    qDBusRegisterMetaType<ChoiceResults>();
    qDBusRegisterMetaType<Choice>();
    qDBusRegisterMetaType<ChoiceList>();

    // D-Bus activated: gone again a while after the last dialog
    m_idle.setSingleShot(true);
    m_idle.setInterval(!TEST_ENV("REBREEZE_FILES_TEST").isEmpty() ? 600000 : 300000);
    // not while jobs started here (copy, move, trash …) still run
    connect(&m_idle, &QTimer::timeout, qApp, [this] {
        if (Files::runningJobs() > 0 || !m_requests.isEmpty()) m_idle.start();
        else QCoreApplication::quit();
    });
}

bool PickerPortal::start()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerObject(u"/org/freedesktop/portal/desktop"_s, this, QDBusConnection::ExportAllSlots)) {
        qCWarning(PICKER) << "could not register the portal object";
        return false;
    }
    if (!bus.registerService(QString::fromLatin1(serviceName))) {
        qCWarning(PICKER) << "the service name is taken:" << serviceName;
        return false;
    }
    m_idle.start();
    return true;
}

QQuickWindow *PickerPortal::lastWindow() const
{
    for (auto it = m_requests.crbegin(); it != m_requests.crend(); ++it) {
        if (*it && (*it)->window()) return (*it)->window();
    }
    return nullptr;
}

void PickerPortal::requestDone(PickerRequest *request)
{
    m_requests.removeAll(request);
    request->deleteLater();
    if (m_requests.isEmpty()) m_idle.start();
}

QUrl PickerPortal::toLocal(const QUrl &url)
{
    if (url.isLocalFile()) return url;
    if (!url.isValid()) return {};
    // desktop:/, search results, smb:// shares mounted by the system …
    KIO::StatJob *job = KIO::mostLocalUrl(url, KIO::HideProgressInfo);
    if (job->exec() && job->mostLocalUrl().isLocalFile()) return job->mostLocalUrl();
    // other places through KIO FUSE (kio-fuse), like Dolphin's portal
    QDBusInterface fuse(u"org.kde.KIOFuse"_s, u"/org/kde/KIOFuse"_s, u"org.kde.KIOFuse.VFS"_s);
    const QDBusReply<QString> path = fuse.call(u"mountUrl"_s, url.toString());
    if (path.isValid() && !path.value().isEmpty()) return QUrl::fromLocalFile(path.value());
    return {};
}

uint PickerPortal::OpenFile(const QDBusObjectPath &handle, const QString &, const QString &parent_window, const QString &title,
                            const QVariantMap &options, const QDBusMessage &message, QVariantMap &)
{
    show(Open, handle, parent_window, title, options, message);
    return 0;
}

uint PickerPortal::SaveFile(const QDBusObjectPath &handle, const QString &, const QString &parent_window, const QString &title,
                            const QVariantMap &options, const QDBusMessage &message, QVariantMap &)
{
    show(Save, handle, parent_window, title, options, message);
    return 0;
}

uint PickerPortal::SaveFiles(const QDBusObjectPath &handle, const QString &, const QString &parent_window, const QString &title,
                             const QVariantMap &options, const QDBusMessage &message, QVariantMap &)
{
    show(SaveMany, handle, parent_window, title, options, message);
    return 0;
}

void PickerPortal::show(Mode mode, const QDBusObjectPath &handle, const QString &parentWindow, const QString &title,
                        const QVariantMap &options, const QDBusMessage &message)
{
    // the answer comes when the dialog closes
    message.setDelayedReply(true);
    m_idle.stop();
    qCInfo(PICKER) << (mode == Open ? "OpenFile" : mode == Save ? "SaveFile" : "SaveFiles") << title << parentWindow << options.keys();

    // ---- what the app asked for ----
    FilterList filters = fromOption<FilterList>(options, u"filters"_s);
    int filterIndex = filters.isEmpty() ? -1 : 0;
    if (options.contains(u"current_filter"_s)) {
        const Filter current = fromOption<Filter>(options, u"current_filter"_s);
        if (!current.rules.isEmpty()) {
            filterIndex = filters.indexOf(current);
            if (filterIndex < 0) {
                filters.append(current);
                filterIndex = filters.size() - 1;
            }
        }
    }
    QVariantList filterList;
    for (const Filter &f : std::as_const(filters)) {
        QStringList globs, mimes;
        for (const FilterRule &r : f.rules) (r.type == 1 ? mimes : globs).append(r.pattern);
        filterList.append(QVariantMap{{u"name"_s, f.name}, {u"globs"_s, globs}, {u"mimes"_s, mimes}});
    }

    const ChoiceList choices = fromOption<ChoiceList>(options, u"choices"_s);
    QVariantList choiceList;
    for (const Choice &c : choices) {
        QVariantList opts;
        for (const ChoiceOption &o : c.options) opts.append(QVariantMap{{u"id"_s, o.id}, {u"label"_s, o.label}});
        choiceList.append(QVariantMap{{u"id"_s, c.id}, {u"label"_s, c.label}, {u"options"_s, opts}, {u"selected"_s, c.selected}});
    }

    QString folder = pathOption(options, u"current_folder"_s);
    QString name = options.value(u"current_name"_s).toString();
    const QString file = pathOption(options, u"current_file"_s);
    if (mode == Save && !file.isEmpty()) {
        const QFileInfo info(file);
        folder = info.absolutePath();
        name = info.fileName();
    }
    if (folder.isEmpty() || !QFileInfo(folder).isDir()) folder = QDir::homePath();
    const QStringList saveFiles = mode == SaveMany ? byteArrayList(options.value(u"files"_s)) : QStringList();

    const bool directory = options.value(u"directory"_s).toBool();
    QString dialogTitle = title;
    if (dialogTitle.isEmpty()) {
        dialogTitle = mode == Open ? (directory ? i18n("Choose a folder") : i18n("Open")) : mode == Save ? i18n("Save as") : i18n("Choose a folder to save in");
    }

    QVariantMap props{
        {u"mode"_s, mode == Open ? u"open"_s : mode == Save ? u"save"_s : u"saveFiles"_s},
        {u"title"_s, dialogTitle},
        {u"multiple"_s, mode == Open && options.value(u"multiple"_s).toBool()},
        {u"directory"_s, mode == SaveMany || (mode == Open && directory)},
        {u"acceptLabel"_s, plainLabel(options.value(u"accept_label"_s).toString())},
        {u"filters"_s, filterList},
        {u"filterIndex"_s, filterIndex},
        {u"choices"_s, choiceList},
        {u"startFolder"_s, QUrl::fromLocalFile(folder)},
        {u"currentName"_s, name},
        {u"saveFiles"_s, saveFiles},
        {u"hasParent"_s, !parentWindow.isEmpty()},
    };

    QQmlComponent component(m_engine, QUrl(u"qrc:/qml/Picker.qml"_s));
    QObject *object = component.createWithInitialProperties(props);
    auto *window = qobject_cast<QQuickWindow *>(object);
    if (!window) {
        qCWarning(PICKER) << component.errors();
        delete object;
        QDBusConnection::sessionBus().send(message.createReply({uint(2), QVariantMap()}));
        if (m_requests.isEmpty()) m_idle.start();
        return;
    }

    auto *request = new PickerRequest(this, message, handle.path(), window);
    request->filters = filters;
    request->choices = choices;
    request->saveFiles = saveFiles;
    m_requests.append(request);

    // in front of the app's window, as its dialog: "x11:<hex id>", or
    // "wayland:<xdg-foreign handle>" (KWindowSystem imports it)
    if (parentWindow.startsWith(u"x11:"_s)) {
        bool ok = false;
        const WId id = parentWindow.mid(4).toULongLong(&ok, 16);
        if (ok && KWindowSystem::isPlatformX11()) KWindowSystem::setMainWindow(window, id);
    } else if (parentWindow.startsWith(u"wayland:"_s)) {
        if (KWindowSystem::isPlatformWayland()) KWindowSystem::setMainWindow(window, parentWindow.mid(8));
    }
    window->show();
    window->requestActivate();
}

// ---- test hook (test build only) -------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS
PickerTest::PickerTest(PickerPortal *portal)
    : QObject(portal)
    , m_portal(portal)
{
    QDBusConnection::sessionBus().registerObject(u"/org/kde/rebreeze/files/PickerTest"_s, this, QDBusConnection::ExportAllSlots);
}

int PickerTest::Count() const
{
    return m_portal->openCount();
}

QString PickerTest::Eval(const QString &script)
{
    QQuickWindow *window = m_portal->lastWindow();
    if (!window) return u"null"_s;
    QQmlExpression expr(qmlContext(window), window, script);
    const QVariant v = expr.evaluate();
    if (expr.hasError()) return u"ERROR "_s + expr.error().toString();
    QVariant plain = v;
    if (plain.canConvert<QJSValue>()) plain = plain.value<QJSValue>().toVariant();
    return QString::fromUtf8(QJsonDocument::fromVariant(QVariantMap{{u"v"_s, plain}}).toJson(QJsonDocument::Compact));
}

bool PickerTest::Grab(const QString &path)
{
    QQuickWindow *window = m_portal->lastWindow();
    return window && window->grabWindow().save(path);
}
#endif
