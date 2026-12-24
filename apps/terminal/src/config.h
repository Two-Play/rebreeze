/*
    The terminal's settings (rebreeze-terminalrc): the shell of a new tab,
    font, colour scheme, cursor, scrollback and a few habits. Also lists
    what can be chosen: the shells in /etc/shells, the fixed-width fonts
    and the colour schemes with their 16 colours.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KSharedConfig>

#include <QObject>
#include <QVariant>

class QWindow;

class Config : public QObject
{
    Q_OBJECT
    // the program of a new tab; empty: the user's login shell
    Q_PROPERTY(QString defaultShell READ defaultShell WRITE setDefaultShell NOTIFY changed)
    // [{text, value}] for the choice of shells (value: full path)
    Q_PROPERTY(QVariantList shells READ shells CONSTANT)
    // the system's default shell for the user: the login shell of the
    // passwd entry, else $SHELL, else /bin/sh (shown as "default")
    Q_PROPERTY(QString loginShell READ loginShell CONSTANT)
    // what a new tab starts: the chosen shell, or the default one
    Q_PROPERTY(QString effectiveShell READ effectiveShell NOTIFY changed)
    Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY changed)
    // [{text, value}] of the fixed-width fonts
    Q_PROPERTY(QVariantList fonts READ fonts CONSTANT)
    Q_PROPERTY(qreal fontSize READ fontSize WRITE setFontSize NOTIFY changed)
    // "auto" follows the window's light or dark look
    Q_PROPERTY(QString colorScheme READ colorScheme WRITE setColorScheme NOTIFY changed)
    Q_PROPERTY(QVariantList schemes READ schemes CONSTANT)
    // 0 block, 1 bar, 2 underline
    Q_PROPERTY(int cursorShape READ cursorShape WRITE setCursorShape NOTIFY changed)
    Q_PROPERTY(bool cursorBlink READ cursorBlink WRITE setCursorBlink NOTIFY changed)
    Q_PROPERTY(int scrollbackLines READ scrollbackLines WRITE setScrollbackLines NOTIFY changed)
    Q_PROPERTY(bool copyOnSelect READ copyOnSelect WRITE setCopyOnSelect NOTIFY changed)
    // ask before closing a tab where a program still runs, or several tabs
    Q_PROPERTY(bool confirmClose READ confirmClose WRITE setConfirmClose NOTIFY changed)
    // how much of the terminal background stays when the window is see-through
    Q_PROPERTY(qreal backgroundOpacity READ backgroundOpacity WRITE setBackgroundOpacity NOTIFY changed)
    // the app draws its own title bar (tabs in it, rounded corners) instead
    // of the system's, like the Files app
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY changed)

public:
    explicit Config(QObject *parent = nullptr);

    QString defaultShell() const;
    void setDefaultShell(const QString &v);
    QVariantList shells() const { return m_shells; }
    QString loginShell() const { return m_loginShell; }
    QString effectiveShell() const;
    QString fontFamily() const;
    void setFontFamily(const QString &v);
    QVariantList fonts() const;
    qreal fontSize() const;
    void setFontSize(qreal v);
    QString colorScheme() const;
    void setColorScheme(const QString &v);
    QVariantList schemes() const;
    int cursorShape() const;
    void setCursorShape(int v);
    bool cursorBlink() const;
    void setCursorBlink(bool v);
    int scrollbackLines() const;
    void setScrollbackLines(int v);
    bool copyOnSelect() const;
    void setCopyOnSelect(bool v);
    bool confirmClose() const;
    void setConfirmClose(bool v);
    qreal backgroundOpacity() const;
    void setBackgroundOpacity(qreal v);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool v);

    // the colours of a scheme: {background, foreground, cursor, selection,
    // palette: [16]}; "auto" picks the dark or light one, its background
    // is left out (the window's own surface colour is used)
    Q_INVOKABLE QVariantMap scheme(const QString &id, bool dark) const;
    // back to the size of the system's fixed-width font (Ctrl+0)
    Q_INVOKABLE void resetFontSize();
    // drops the platform window, so it is made anew with the other frame
    Q_INVOKABLE void releaseWindow(QWindow *window);

Q_SIGNALS:
    void changed();

private:
    template<typename T>
    T read(const char *key, const T &def) const;
    template<typename T>
    void write(const char *key, const T &value);

    KSharedConfigPtr m_config;
    QVariantList m_shells;
    QString m_loginShell;
    mutable QVariantList m_fonts;
};

#ifdef REBREEZE_TEST_HOOKS
// development only: pictures and the clipboard for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE void setClipboardText(const QString &text);
    // what Shift+Insert pastes: the selection (the clipboard where there is none)
    Q_INVOKABLE void setPrimaryText(const QString &text);
    // a key press and release sent to the window (the focused item gets it; no window shortcuts)
    Q_INVOKABLE void key(QWindow *window, int key, int modifiers = 0);
    // does the window's own shortcut get this key while the item has the focus (true),
    // or does the item keep it for the program running in it (false)
    Q_INVOKABLE bool shortcutPasses(QObject *item, int key, int modifiers);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
};
#endif
