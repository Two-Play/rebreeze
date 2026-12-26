/*
    What the notes need from the desktop.

    Where a note window is: on Wayland a program can neither place its
    windows nor learn where they are. A small KWin script (loaded while
    the notes run) does both: a new note window carries a caption like
    "rbnote:<id>:<x>:<y>:<on top>" for a moment (Qt adds the program's
    name on Wayland: " — Notes"); the script moves it to
    that place, keeps it out of the task bar, and reports it and every
    move or resize back here (report(), over D-Bus). Then the window gets
    its real title. On X11 the windows are placed by Qt itself.

    Also: keeping a note above other windows, bringing one to the front,
    the shortcut for a new note (a file for KDE's global shortcuts), and
    whether the background part starts with the session.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KSharedConfig>

#include <QHash>
#include <QObject>
#include <QPointer>
#include <QRect>
#include <QVariantMap>

class QWindow;

class Desktop : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Notes")
    // started with --background: no overview at first, and it stays
    Q_PROPERTY(bool background READ background CONSTANT)
    // windows are placed by the KWin script (Wayland), not by Qt
    Q_PROPERTY(bool tracked READ tracked NOTIFY trackedChanged)
    Q_PROPERTY(bool wayland READ wayland CONSTANT)
    // the background part starts with the session (notes.sh install)
    Q_PROPERTY(bool autostart READ autostart CONSTANT)
    // the shortcut for a new note is set up for KDE's global shortcuts
    Q_PROPERTY(bool globalShortcut READ globalShortcut WRITE setGlobalShortcut NOTIFY globalShortcutChanged)
    Q_PROPERTY(QString shortcutKeys READ shortcutKeys CONSTANT)

public:
    explicit Desktop(bool background, QObject *parent = nullptr);
    ~Desktop() override;

    bool background() const { return m_background; }
    bool tracked() const { return m_scriptLoaded; }
    bool wayland() const;
    bool autostart() const;
    bool globalShortcut() const;
    void setGlobalShortcut(bool on);
    QString shortcutKeys() const;

    // load the tracking script into KWin (needs the D-Bus name)
    void start();
    void stop();

    // the caption a new note window starts with
    Q_INVOKABLE QString tag(const QString &id, int x, int y, bool above) const;
    // on X11: place the window (Wayland: the script does it)
    Q_INVOKABLE void place(QWindow *window, int x, int y, bool above);
    Q_INVOKABLE void setAbove(QWindow *window, const QString &id, bool above);
    // bring a window up (KWin may refuse focus to a program not clicked)
    Q_INVOKABLE void activate(QWindow *window, const QString &id = QString());
    // move a note window (KWin; tests)
    Q_INVOKABLE void move(const QString &id, int x, int y);
    // place and size at once, through KWin: a window that resizes itself
    // is kept centred by KWin instead (rolling a note up would move it)
    Q_INVOKABLE void setGeometry(const QString &id, int x, int y, int width, int height);
    // what KWin last reported about a note's window
    Q_INVOKABLE QVariantMap windowState(const QString &id) const;
    Q_INVOKABLE void forget(const QString &id);
    // a round colour patch as a picture (menus)
    Q_INVOKABLE QString swatch(const QString &color, bool current = false) const;

public Q_SLOTS:
    // from the KWin script
    Q_SCRIPTABLE void report(const QString &data);
    // a second start of the program
    Q_SCRIPTABLE void activateHub(const QString &token);
    Q_SCRIPTABLE void newNote(const QString &token);

Q_SIGNALS:
    void trackedChanged();
    void globalShortcutChanged();
    // KWin has the window: it may take its real title now
    void windowTracked(const QString &id);
    // a note window was moved or resized by the user (or KWin)
    void windowMoved(const QString &id, int x, int y, int width, int height);
    void hubRequested();
    void newNoteRequested();

private:
    void runScript(const QString &code);
    QString scriptFor(const QString &id, const QString &body) const;

    bool m_background;
    bool m_scriptLoaded = false;
    QString m_scriptName;
    QString m_scriptPath;
    int m_scriptCount = 0;
    // KWin's id of each note's window, and what it reported
    QHash<QString, QString> m_uuidToId;
    QHash<QString, QVariantMap> m_state;
};

// the settings (rebreeze-notesrc)
class Settings : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString defaultColor READ defaultColor WRITE setDefaultColor NOTIFY changed)
    // the text size of the notes, in percent
    Q_PROPERTY(int textScale READ textScale WRITE setTextScale NOTIFY changed)
    // the overview's view: notes, archive or trash
    Q_PROPERTY(QString view READ view WRITE setView NOTIFY changed)
public:
    explicit Settings(QObject *parent = nullptr);
    QString defaultColor() const;
    void setDefaultColor(const QString &c);
    int textScale() const;
    void setTextScale(int s);
    QString view() const;
    void setView(const QString &v);
Q_SIGNALS:
    void changed();

private:
    KSharedConfigPtr m_config;
};

#ifdef REBREEZE_TEST_HOOKS
// development only (test build): pictures, keys and files for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    // a picture of the desktop: the wallpaper and these windows
    // ([{window, x, y}]) where KWin has them
    Q_INVOKABLE bool composite(const QString &path, const QVariantList &windows, int width, int height);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    Q_INVOKABLE void press(QWindow *window, int key, int modifiers = 0, const QString &text = QString());
    Q_INVOKABLE void type(QWindow *window, const QString &text);
    Q_INVOKABLE void click(QWindow *window, qreal x, qreal y, int modifiers = 0);
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE bool writeFile(const QString &path, const QString &text);
    Q_INVOKABLE bool exists(const QString &path) const;
    Q_INVOKABLE QStringList files(const QString &dir) const;
    Q_INVOKABLE bool makePicture(const QString &path, int width, int height, const QString &color);
    Q_INVOKABLE void setClipboardImage(const QString &path);
    Q_INVOKABLE void setClipboardHtml(const QString &html, const QString &text);
    Q_INVOKABLE QString setting(const QString &file, const QString &group, const QString &key) const;
};
#endif
