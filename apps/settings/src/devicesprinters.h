/*
    Printers for the "Printers" page (replaces kcm_printer_manager and
    the separate print queue and printer settings windows).

    Reading needs no rights: CUPS' own tools (lpstat, lpoptions, lpinfo,
    cupsctl) and the printer's PPD from the local CUPS web server.
    Changing goes through cups-pk-helper on the system bus, the polkit
    helper GNOME and system-config-printer use, so the system asks for a
    password where needed and nothing runs with sudo. Own print jobs are
    held, released and cancelled with lp/cancel directly (CUPS allows
    that to their owner). Driver recommendations come from
    system-config-printer's session service when it is installed.

    Every change is asynchronous: done(action, error) follows ("" = ok),
    then the lists are read again.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class QProcess;
class QDBusPendingCallWatcher;

class DevicesPrinters : public QObject
{
    Q_OBJECT
    // [{name, description, location, makeModel, uri, state ("idle",
    //   "printing", "stopped"), stateReasons, accepting, shared, isClass,
    //   members, isDefault, jobs (waiting), commands, markers: [{name,
    //   type, level, low}], temporary}]
    Q_PROPERTY(QVariantList printers READ printers NOTIFY printersChanged)
    // the name of the user's default printer, "" if none
    Q_PROPERTY(QString defaultPrinter READ defaultPrinter NOTIFY printersChanged)
    // CUPS answers at all
    Q_PROPERTY(bool available READ available NOTIFY printersChanged)
    // a change through cups-pk-helper is on its way
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    // looking for printers on the network and USB
    Q_PROPERTY(bool searching READ searching NOTIFY searchingChanged)
    // the result of the last search: [{uri, info, makeModel, cls ("direct",
    //   "network"), id (IEEE 1284 device id), location}]
    Q_PROPERTY(QVariantList found READ found NOTIFY searchingChanged)
public:
    explicit DevicesPrinters(QObject *parent = nullptr);

    QVariantList printers() const { return m_printers; }
    QString defaultPrinter() const { return m_default; }
    bool available() const { return m_available; }
    bool busy() const { return m_busy > 0; }
    bool searching() const { return m_searching; }
    QVariantList found() const { return m_found; }

    // reads the printers again (the page calls this every few seconds)
    Q_INVOKABLE void refresh();

    // print jobs of a printer ("" = all): [{id, printer, user, size, time,
    // status, held, completed, own}]; which: "not-completed" or "completed"
    Q_INVOKABLE QVariantList jobs(const QString &printer, const QString &which) const;
    // the printer's choices from its PPD: [{key, label, group, values:
    // [{value, text}], current}]
    Q_INVOKABLE QVariantList options(const QString &printer) const;
    // server settings of CUPS (cupsctl): {_share_printers: "0", …}
    Q_INVOKABLE QVariantMap serverSettings() const;
    // all drivers CUPS knows: [{ppd, text, make}] (cached)
    Q_INVOKABLE QVariantList drivers();
    // makes ("HP", "Brother", …) of the drivers
    Q_INVOKABLE QStringList makes();
    // whether a name is free and valid for a new printer
    Q_INVOKABLE bool validName(const QString &name) const;
    // a free queue name made from a description
    Q_INVOKABLE QString suggestName(const QString &text) const;

    // ---- without password: the user's own things
    Q_INVOKABLE void makeDefault(const QString &printer);
    Q_INVOKABLE void printTestPage(const QString &printer);
    // a maintenance command the printer offers ("Clean", "PrintSelfTestPage")
    Q_INVOKABLE void printerCommand(const QString &printer, const QString &command);
    Q_INVOKABLE void cancelJob(int id, bool own);
    Q_INVOKABLE void holdJob(int id, bool hold, bool own);
    Q_INVOKABLE void restartJob(int id, bool own);

    // ---- through cups-pk-helper (may ask for a password)
    Q_INVOKABLE void setEnabled(const QString &printer, bool enabled);
    Q_INVOKABLE void setAccepting(const QString &printer, bool accepting);
    Q_INVOKABLE void setShared(const QString &printer, bool shared);
    Q_INVOKABLE void setDescription(const QString &printer, const QString &text);
    Q_INVOKABLE void setLocation(const QString &printer, const QString &text);
    Q_INVOKABLE void setDevice(const QString &printer, const QString &uri);
    Q_INVOKABLE void setOption(const QString &printer, const QString &key, const QString &value);
    Q_INVOKABLE void setSystemDefault(const QString &printer);
    Q_INVOKABLE void remove(const QString &printer, bool isClass);
    // ppd: a driver from drivers(), "everywhere" (IPP Everywhere) or a
    // .ppd file path; also changes the driver of an existing printer
    Q_INVOKABLE void addPrinter(const QString &name, const QString &uri, const QString &ppd, const QString &description, const QString &location);
    // a printer group: the members it has afterwards
    Q_INVOKABLE void setClassMembers(const QString &name, const QStringList &members);
    Q_INVOKABLE void setServerSetting(const QString &key, bool on);

    // looks for printers (cups-pk-helper DevicesGet), found and searching follow
    Q_INVOKABLE void search();
    // the printers a remote CUPS server offers ("host", "host:port" or an
    // ipp(s):// address): remotePrinters(address, list, error) follows
    // with [{uri, info, makeModel, isClass}]; only reads, no password
    Q_INVOKABLE void searchHost(const QString &address);
    // recommended drivers for a found device: bestDrivers(uri, list) follows
    // with [{ppd, text, fit}] (system-config-printer)
    Q_INVOKABLE void recommend(const QString &deviceId, const QString &makeModel, const QString &uri);

Q_SIGNALS:
    void printersChanged();
    void busyChanged();
    void searchingChanged();
    void done(const QString &action, const QString &error);
    void bestDrivers(const QString &uri, const QVariantList &drivers);
    void remotePrinters(const QString &address, const QVariantList &printers, const QString &error);

private:
    void admin(const QString &action, const QString &method, const QVariantList &args);
    QProcess *own(const QString &action, const QString &program, const QStringList &args);
    QVariantList m_printers;
    QString m_default;
    bool m_available = false;
    int m_busy = 0;
    bool m_searching = false;
    QVariantList m_found;
    QVariantList m_drivers;
};
