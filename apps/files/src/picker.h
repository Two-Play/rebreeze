/*
    The file picker: a backend for the XDG desktop portal
    (org.freedesktop.impl.portal.FileChooser). When an app asks
    xdg-desktop-portal for "Open file…" or "Save as…" (Firefox, Chromium,
    Flatpak apps, GTK apps with portals on), the portal calls this service
    and it shows qml/Picker.qml: the folders, places, address bar and views
    of Files with a bar for the name, the file type and the buttons.

    rebreeze-files --portal runs the service (D-Bus activated as
    org.freedesktop.impl.portal.desktop.rebreeze); it quits a while after
    the last dialog closed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDBusArgument>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QObject>
#include <QPointer>
#include <QQuickWindow>
#include <QTimer>
#include <QVariantMap>

class QQmlEngine;

namespace PortalTypes
{
// a(us): 0 = shell glob ("*.png"), 1 = MIME type ("image/png")
struct FilterRule {
    uint type = 0;
    QString pattern;
    bool operator==(const FilterRule &) const = default;
};
// (sa(us)): a name and its rules
struct Filter {
    QString name;
    QList<FilterRule> rules;
    bool operator==(const Filter &) const = default;
};
// (ss): an option of a choice, or a result (choice id, chosen option)
struct ChoiceOption {
    QString id;
    QString label;
};
// (ssa(ss)s): a drop-down box, or a check box when it has no options
// (then selected is "true" or "false")
struct Choice {
    QString id;
    QString label;
    QList<ChoiceOption> options;
    QString selected;
};
using FilterList = QList<Filter>;
using ChoiceList = QList<Choice>;
using ChoiceResults = QList<ChoiceOption>;
}

Q_DECLARE_METATYPE(PortalTypes::FilterRule)
Q_DECLARE_METATYPE(PortalTypes::Filter)
Q_DECLARE_METATYPE(PortalTypes::ChoiceOption)
Q_DECLARE_METATYPE(PortalTypes::Choice)
Q_DECLARE_METATYPE(PortalTypes::FilterList)
Q_DECLARE_METATYPE(PortalTypes::ChoiceList)
Q_DECLARE_METATYPE(PortalTypes::ChoiceResults)

class PickerPortal;

// one open dialog; also the Request object the portal may Close()
class PickerRequest : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public:
    PickerRequest(PickerPortal *portal, const QDBusMessage &call, const QString &handle, QQuickWindow *window);
    ~PickerRequest() override;
    QQuickWindow *window() const { return m_window; }

    // what the dialog shows, for turning its answer back into D-Bus types
    PortalTypes::FilterList filters;
    PortalTypes::ChoiceList choices;
    QStringList saveFiles; // SaveFiles: the names that go into the chosen folder

public Q_SLOTS:
    // the app gave up asking (org.freedesktop.impl.portal.Request.Close)
    void Close();

private Q_SLOTS:
    // Picker.qml's finished(result)
    void onFinished(const QVariant &result);

private:
    void finish(const QVariantMap &result);
    void reply(uint response, const QVariantMap &results);

    PickerPortal *m_portal;
    QDBusMessage m_call;
    QString m_handle;
    QPointer<QQuickWindow> m_window;
    bool m_replied = false;
};

class PickerPortal : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
public:
    static constexpr const char *serviceName = "org.freedesktop.impl.portal.desktop.rebreeze";

    explicit PickerPortal(QQmlEngine *engine, QObject *parent = nullptr);
    // registers the object and the service name on the session bus
    bool start();

    QQmlEngine *engine() const { return m_engine; }
    void requestDone(PickerRequest *request);
    // the dialog opened last (the test hook)
    QQuickWindow *lastWindow() const;
    int openCount() const { return m_requests.size(); }

    // folders and URLs of other places become file:// URLs (KIO's local
    // path, or a KIO FUSE mount); empty when that is not possible
    static QUrl toLocal(const QUrl &url);

public Q_SLOTS:
    uint OpenFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                  const QVariantMap &options, const QDBusMessage &message, QVariantMap &results);
    uint SaveFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                  const QVariantMap &options, const QDBusMessage &message, QVariantMap &results);
    uint SaveFiles(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                   const QVariantMap &options, const QDBusMessage &message, QVariantMap &results);

private:
    enum Mode { Open, Save, SaveMany };
    void show(Mode mode, const QDBusObjectPath &handle, const QString &parentWindow, const QString &title, const QVariantMap &options,
              const QDBusMessage &message);

    QQmlEngine *m_engine;
    QList<QPointer<PickerRequest>> m_requests;
    QTimer m_idle;
};

#ifdef REBREEZE_TEST_HOOKS
// development: lets tests/picker.sh look into and work the dialogs over
// D-Bus (test build only, with REBREEZE_FILES_TEST set)
class PickerTest : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.files.PickerTest")
public:
    explicit PickerTest(PickerPortal *portal);

public Q_SLOTS:
    // how many dialogs are open
    int Count() const;
    // runs JavaScript in the dialog opened last ("picker" is its window)
    // and returns the result as JSON
    QString Eval(const QString &script);
    // saves a picture of the dialog opened last
    bool Grab(const QString &path);

private:
    PickerPortal *m_portal;
};
#endif
