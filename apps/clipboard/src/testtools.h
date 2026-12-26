/*
    Test build only: what tests/pages.qml needs to play the user and the
    other programs: copying test entries (text, a picture, files, a
    password) like any program does, reading the clipboard, the pointer
    and keys through KWin's fake input, a window to paste into, pictures.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "paster.h"

#include <QColor>
#include <QObject>
#include <QProcess>
#include <QStringList>

class Popup;

class TestTools : public QObject
{
    Q_OBJECT
public:
    explicit TestTools(Popup *popup);
    ~TestTools() override;

    // "--test-target <file>": a normal window with a text field
    static int target(int argc, char **argv, const QString &file);
    // "--test-press v|period": Meta and that key through KWin's fake input
    static int press(int argc, char **argv, const QString &key);
    // writes "SHOWN <mode>" to <XDG_CACHE_HOME>/../started-<pid>.log whenever a popup opens
    static void logShown(Popup *popup);

    Q_INVOKABLE void copyText(const QString &text);
    // text marked as a password (x-kde-passwordManagerHint), as password managers do
    Q_INVOKABLE void copySecret(const QString &text);
    Q_INVOKABLE void copyImage(int width, int height, const QColor &colour);
    Q_INVOKABLE void copyFiles(const QStringList &paths);
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE QStringList clipboardFormats() const;
    Q_INVOKABLE bool writeFile(const QString &path, const QString &text);
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE QString home() const;

    // through KWin's fake input (when this program may use it)
    Q_INVOKABLE bool fakeInput() const;
    Q_INVOKABLE void movePointer(qreal x, qreal y);
    Q_INVOKABLE void click();
    // an evdev key code, pressed and released
    Q_INVOKABLE void key(uint code, const QList<uint> &modifiers = {});

    // the window to paste into: its text ends up in the file
    Q_INVOKABLE void startTarget(const QString &file);
    Q_INVOKABLE void stopTarget();

    Q_INVOKABLE int grabWindows(const QString &folder, const QString &prefix);
    Q_INVOKABLE QObject *window(const QString &objectName);
    Q_INVOKABLE void sendKey(QObject *window, int key, int modifiers = 0, const QString &text = {});

private:
    Popup *m_popup;
    // the tests' own fake input (pointer, keys), whatever the paste switch says
    Paster m_input;
    QProcess m_target;
};
