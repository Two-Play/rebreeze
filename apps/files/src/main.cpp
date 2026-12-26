/*
    ReBreeze Files

      rebreeze-files [folder …]   one window, a tab for every folder given
      rebreeze-files --portal     the file picker service for the desktop
                                  portal (see picker.h), started by D-Bus

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "glass.h"
#include "testhooks.h"
#include "files.h"
#include "foldermodel.h"
#include "places.h"
#include "quickpreview.h"
#include "archives.h"
#include "details.h"
#include "filemenuentries.h"
#include "picker.h"
#include "properties.h"
#include "thumbnails.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include <QAbstractButton>
#include <QApplication>
#include <QDialog>
#include <QLabel>
#include <QCommandLineParser>
#include <QDir>
#include <QIcon>
#include <QKeyEvent>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>

using namespace Qt::StringLiterals;

#ifdef REBREEZE_TEST_HOOKS
// development: lets the test save pictures of the window
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    // KDE's question dialogs (widgets): their texts, and a way to close them
    Q_INVOKABLE QString dialogText()
    {
        QStringList out;
        for (QWidget *w : QApplication::topLevelWidgets()) {
            if (!w->isVisible() || !qobject_cast<QDialog *>(w)) continue;
            out.append(w->windowTitle());
            for (QLabel *l : w->findChildren<QLabel *>()) out.append(l->text());
            for (QAbstractButton *b : w->findChildren<QAbstractButton *>()) out.append(u'[' + b->text() + u']');
        }
        return out.join(u' ');
    }
    // press the button of an open dialog whose text holds this
    Q_INVOKABLE bool press(const QString &text)
    {
        for (QWidget *w : QApplication::topLevelWidgets()) {
            if (!w->isVisible() || !qobject_cast<QDialog *>(w)) continue;
            for (QAbstractButton *b : w->findChildren<QAbstractButton *>()) {
                if (QString(b->text()).remove(u'&').contains(text)) {
                    b->click();
                    return true;
                }
            }
        }
        return false;
    }
    Q_INVOKABLE void rejectDialogs()
    {
        for (QWidget *w : QApplication::topLevelWidgets()) {
            if (auto *d = qobject_cast<QDialog *>(w); d && d->isVisible()) d->reject();
        }
    }
    Q_INVOKABLE bool grab(QWindow *window, const QString &path)
    {
        auto *quick = qobject_cast<QQuickWindow *>(window);
        return quick && quick->grabWindow().save(path);
    }
    // a key press as if typed (to the item with the keyboard focus)
    Q_INVOKABLE void click(QWindow *window, qreal x, qreal y)
    {
        const QPointF at(x, y), global = window->mapToGlobal(at);
        QMouseEvent press(QEvent::MouseButtonPress, at, global, Qt::LeftButton, Qt::LeftButton, Qt::NoModifier);
        QMouseEvent release(QEvent::MouseButtonRelease, at, global, Qt::LeftButton, Qt::NoButton, Qt::NoModifier);
        QCoreApplication::sendEvent(window, &press);
        QCoreApplication::sendEvent(window, &release);
    }
    Q_INVOKABLE void key(QWindow *window, int key, int modifiers, const QString &text)
    {
        QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
        QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
        QCoreApplication::sendEvent(window, &press);
        QCoreApplication::sendEvent(window, &release);
    }
};
#endif

int main(int argc, char **argv)
{
    if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
    // QApplication: KIO's dialogs (conflicts, properties, open with) are widgets
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("rebreeze-files");
    app.setWindowIcon(QIcon::fromTheme(u"system-file-manager"_s));
    app.setDesktopFileName(u"org.kde.rebreeze.files"_s);
    // for the rounded corners of a window with its own frame
    QQuickWindow::setDefaultAlphaBuffer(true);

    KAboutData about(u"rebreeze-files"_s, i18n("Files"), u"0.1"_s, i18n("A file manager in the ReBreeze style"), KAboutLicense::GPL);
    about.setDesktopFileName(u"org.kde.rebreeze.files"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    const QCommandLineOption portalOption(u"portal"_s, i18n("Run as the file picker of the desktop portal"));
    parser.addOption(portalOption);
    parser.addPositionalArgument(u"folders"_s, i18n("Folders to open, each in its own tab"), u"[folder…]"_s);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    QStringList start;
    for (const QString &arg : parser.positionalArguments()) {
        // the start page (a tab pulled out of a window)
        if (arg == u"rebreeze:home"_s) {
            start.append(arg);
            continue;
        }
        const QUrl url = QUrl::fromUserInput(arg, QDir::currentPath(), QUrl::AssumeLocalFile);
        if (url.isValid()) start.append(url.toString());
    }

    Glass::applyControlStyle();

    // created here, so it lives in the main thread (the provider runs in others)
    Thumbnailer::self();

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    engine.addImageProvider(u"thumb"_s, new ThumbProvider);

    Files files;
    Places places;
    Archives archives(&files);
    QuickPreview quickPreview;
    qmlRegisterSingletonInstance("ReBreeze.Files", 1, 0, "Files", &files);
    qmlRegisterSingletonInstance("ReBreeze.Files", 1, 0, "Places", &places);
    qmlRegisterSingletonInstance("ReBreeze.Files", 1, 0, "Archives", &archives);
    qmlRegisterSingletonInstance("ReBreeze.Files", 1, 0, "QuickPreview", &quickPreview);
    qmlRegisterType<FolderModel>("ReBreeze.Files", 1, 0, "FolderModel");
    qmlRegisterType<FileProperties>("ReBreeze.Files", 1, 0, "FileProperties");
    qmlRegisterType<FileDetails>("ReBreeze.Files", 1, 0, "FileDetails");
    registerFileMenuEntries();
    qmlRegisterSingletonType(QUrl(u"qrc:/qml/Look.qml"_s), "ReBreeze.Files", 1, 0, "Look");

    // test build only (testhooks.h)
    const QString test = TEST_ENV("REBREEZE_FILES_TEST");
#ifdef REBREEZE_TEST_HOOKS
    TestTools testTools;
    if (!test.isEmpty()) qmlRegisterSingletonInstance("ReBreeze.Files", 1, 0, "TestTools", &testTools);
#endif

    if (parser.isSet(portalOption)) {
        // no window of its own: a dialog per request, then quit when idle
        app.setQuitOnLastWindowClosed(false);
        // else the app quits as soon as a KIO job (places, …) has finished
        // while no dialog is open; only the portal's idle timer ends it
        QCoreApplication::setQuitLockEnabled(false);
        PickerPortal portal(&engine);
        if (!portal.start()) return 1;
#ifdef REBREEZE_TEST_HOOKS
        if (!test.isEmpty()) new PickerTest(&portal);
#endif
        return app.exec();
    }

    engine.rootContext()->setContextProperty(u"startUrls"_s, start);
    engine.rootContext()->setContextProperty(u"testOutput"_s, TEST_ENV("REBREEZE_FILES_SHOTS"));
    engine.rootContext()->setContextProperty(u"testDir"_s, QUrl::fromLocalFile(TEST_ENV("REBREEZE_FILES_DIR")));
    engine.load(test.isEmpty() ? QUrl(u"qrc:/qml/Main.qml"_s) : QUrl::fromLocalFile(test));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}

#include "main.moc"
