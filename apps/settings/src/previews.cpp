/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "previews.h"

#include <KConfig>
#include <KConfigGroup>
#include <KPluginMetaData>

#include <QApplication>
#include <QCheckBox>
#include <QComboBox>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QDateTime>
#include <QGridLayout>
#include <QLineEdit>
#include <QProcess>
#include <QProgressBar>
#include <QPushButton>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QRadioButton>
#include <QSlider>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

#include <sys/prctl.h>

using namespace Qt::StringLiterals;

namespace {
// size of a picture (logical pixels; drawn at twice the size)
constexpr int kWidth = 300;
constexpr int kHeight = 180;

QString cacheDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/rebreeze-settings/previews"_s;
}

// what changes the look of every picture: colours and the button layout
QString lookKey()
{
    KConfig globals(u"kdeglobals"_s);
    KConfig kwin(u"kwinrc"_s);
    const KConfigGroup deco = kwin.group(u"org.kde.kdecoration2"_s);
    const KConfigGroup general = globals.group(u"General"_s);
    return QStringList{
        u"3"_s, // drawing version
        general.readEntry("ColorScheme"), general.readEntry("AccentColor"),
        deco.readEntry("ButtonsOnLeft"), deco.readEntry("ButtonsOnRight"), deco.readEntry("BorderSize"),
        QString::number(QFileInfo(QStandardPaths::locate(QStandardPaths::GenericConfigLocation, u"kdeglobals"_s)).lastModified().toSecsSinceEpoch()),
    }.join(u'|');
}

// the frame preview: an inactive window behind an active one, like the
// KDE module draws them
const char kDecorationQml[] = R"QML(
import QtQuick
import QtQuick.Window
import org.kde.kwin.private.kdecoration as KDecoration
Window {
    width: shotWidth; height: shotHeight; visible: true; color: "transparent"
    Item {
        id: box
        anchors.fill: parent
        function place(item, topLeft, bottomRight) {
            const s = item.shadow, m = 8;
            item.anchors.leftMargin = m + topLeft - (s ? s.paddingLeft : 0);
            item.anchors.rightMargin = m + bottomRight - (s ? s.paddingRight : 0);
            item.anchors.topMargin = m + topLeft - (s ? s.paddingTop : 0);
            item.anchors.bottomMargin = m + bottomRight - (s ? s.paddingBottom : 0);
        }
        KDecoration.Bridge { id: bridge; plugin: shotPlugin; theme: shotTheme }
        KDecoration.Settings { id: settings; bridge: bridge.bridge }
        KDecoration.Decoration {
            id: back
            anchors.fill: parent
            bridge: bridge.bridge
            settings: settings
            onShadowChanged: box.place(back, 0, client.decoration.titleBar.height)
            Component.onCompleted: { client.active = false; client.caption = shotCaption; box.place(back, 0, client.decoration.titleBar.height); }
        }
        KDecoration.Decoration {
            id: front
            anchors.fill: parent
            bridge: bridge.bridge
            settings: settings
            onShadowChanged: box.place(front, client.decoration.titleBar.height, 0)
            Component.onCompleted: { client.active = true; client.caption = shotCaption; box.place(front, client.decoration.titleBar.height, 0); }
        }
    }
    Timer {
        interval: 1200; running: true
        onTriggered: {
            if (!bridge.valid) Qt.exit(2);
            else box.grabToImage(r => Qt.exit(r.saveToFile(shotOut) ? 0 : 3));
        }
    }
}
)QML";

// a few controls in a style, on the window colour
QWidget *styleSample(const QStringList &labels)
{
    auto *w = new QWidget;
    w->setAutoFillBackground(true);
    auto *grid = new QGridLayout(w);
    grid->setContentsMargins(12, 12, 12, 12);
    grid->setHorizontalSpacing(10);
    grid->setVerticalSpacing(8);
    auto *plain = new QPushButton(labels.value(0), w);
    auto *ok = new QPushButton(labels.value(1), w);
    ok->setDefault(true);
    auto *check = new QCheckBox(labels.value(2), w);
    check->setChecked(true);
    auto *radio = new QRadioButton(labels.value(3), w);
    radio->setChecked(true);
    auto *combo = new QComboBox(w);
    combo->addItem(labels.value(4));
    auto *slider = new QSlider(Qt::Horizontal, w);
    slider->setValue(60);
    auto *edit = new QLineEdit(labels.value(5), w);
    auto *progress = new QProgressBar(w);
    progress->setValue(65);
    progress->setTextVisible(false);
    grid->addWidget(plain, 0, 0);
    grid->addWidget(ok, 0, 1);
    grid->addWidget(check, 1, 0);
    grid->addWidget(radio, 1, 1);
    grid->addWidget(combo, 2, 0);
    grid->addWidget(slider, 2, 1);
    grid->addWidget(edit, 3, 0);
    grid->addWidget(progress, 3, 1);
    grid->setRowStretch(4, 1);
    return w;
}
}

Previews::Previews(QObject *parent)
    : QObject(parent)
{
}

QVariantList Previews::decorationPlugins() const
{
    QVariantList out;
    for (const KPluginMetaData &md : KPluginMetaData::findPlugins(u"org.kde.kdecoration3"_s))
        out.append(QVariantMap{{u"id"_s, md.pluginId()}, {u"name"_s, md.name()}});
    return out;
}

QString Previews::decoration(const QString &plugin, const QString &theme, const QString &caption)
{
    return request(u"--render-decoration"_s, {plugin, theme, caption});
}

QString Previews::style(const QString &name, const QStringList &labels)
{
    return request(u"--render-style"_s, QStringList{name} + labels);
}

QString Previews::request(const QString &kind, const QStringList &args)
{
    // the file names hold the colours of their time: once per start, the
    // oldest pictures beyond a number are removed so the folder cannot grow for ever
    static bool pruned = false;
    if (!pruned) {
        pruned = true;
        QFileInfoList old = QDir(cacheDir()).entryInfoList({u"*.png"_s}, QDir::Files, QDir::Time);   // newest first
        for (qsizetype i = 300; i < old.size(); ++i) QFile::remove(old.at(i).absoluteFilePath());
    }
    const QByteArray hash = QCryptographicHash::hash((kind + u'|' + args.join(u'|') + u'|' + lookKey()).toUtf8(), QCryptographicHash::Sha1).toHex().left(20);
    const QString file = cacheDir() + u'/' + QString::fromLatin1(hash) + u".png"_s;
    if (QFile::exists(file)) return QUrl::fromLocalFile(file).toString();
    if (m_failed.contains(file)) return u"!"_s;
    if (!m_jobs.contains(file)) {
        m_jobs.insert(file, QStringList{kind, file} + args);
        m_queue.append(file);
        next();
    }
    return {};
}

void Previews::next()
{
    if (m_running || m_queue.isEmpty()) return;
    const QString file = m_queue.takeFirst();
    QDir().mkpath(cacheDir());
    m_running = new QProcess(this);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"QT_QPA_PLATFORM"_s, u"offscreen"_s);
    env.insert(u"QT_QPA_PLATFORMTHEME"_s, u"kde"_s);
    env.insert(u"QT_SCALE_FACTOR"_s, u"2"_s);
#ifdef REBREEZE_TEST_HOOKS
    env.remove(u"REBREEZE_SETTINGS_TEST"_s);
#endif
    m_running->setProcessEnvironment(env);
    m_running->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    auto *proc = m_running;
    // a plugin that hangs is given up after a while
    QTimer::singleShot(10000, proc, [proc] { proc->kill(); });
    connect(proc, &QProcess::finished, this, [this, proc, file](int code, QProcess::ExitStatus status) {
        if (status != QProcess::NormalExit || code != 0 || !QFile::exists(file)) m_failed.insert(file);
        m_jobs.remove(file);
        proc->deleteLater();
        m_running = nullptr;
        ++m_revision;
        Q_EMIT ready();
        next();
    });
    proc->start(QCoreApplication::applicationFilePath(), m_jobs.value(file));
}

bool isPreviewRender(int argc, char **argv)
{
    return argc > 2 && (qstrcmp(argv[1], "--render-decoration") == 0 || qstrcmp(argv[1], "--render-style") == 0);
}

int renderPreview(int argc, char **argv)
{
    // a frame or style plugin that crashes here only costs its picture:
    // no core dump and no crash report window for it
    prctl(PR_SET_DUMPABLE, 0);
    // the parent sets these; started by hand they are set here
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM")) qputenv("QT_QPA_PLATFORM", "offscreen");
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORMTHEME")) qputenv("QT_QPA_PLATFORMTHEME", "kde");
    QApplication app(argc, argv);
    const QStringList args = app.arguments();
    const QString kind = args.value(1);
    const QString out = args.value(2);

    if (kind == u"--render-style"_s) {
        if (!QApplication::setStyle(args.value(3))) return 2;
        std::unique_ptr<QWidget> sample(styleSample(args.mid(4)));
        sample->resize(kWidth, kHeight);
        sample->ensurePolished();
        sample->layout()->activate();
        return sample->grab().save(out) ? 0 : 3;
    }

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(u"shotPlugin"_s, args.value(3));
    engine.rootContext()->setContextProperty(u"shotTheme"_s, args.value(4));
    engine.rootContext()->setContextProperty(u"shotCaption"_s, args.value(5));
    engine.rootContext()->setContextProperty(u"shotOut"_s, out);
    engine.rootContext()->setContextProperty(u"shotWidth"_s, kWidth);
    engine.rootContext()->setContextProperty(u"shotHeight"_s, kHeight);
    QObject::connect(&engine, &QQmlApplicationEngine::exit, &app, &QCoreApplication::exit, Qt::QueuedConnection);
    engine.loadData(QByteArray(kDecorationQml));
    if (engine.rootObjects().isEmpty()) return 4;
    return app.exec();
}
