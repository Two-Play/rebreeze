/*
    Colour profiles for the "Colour profiles" page (replaces kcm_colord):
    the devices colord knows (screens, printers, scanners, cameras) with
    their profiles, and all profiles. Assigning a profile to a device,
    making it the one in use, taking it away, turning colour management
    of a device on or off, importing an ICC file (copied to
    ~/.local/share/icc like colord-kde does, then given to colord),
    removing imported profiles and installing one for all users. All
    through colord on the system bus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class DevicesColord : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // [{object, id, kind, title, model, vendor, serial, enabled,
    //   colorspace, mode, scope, profiles: [object]}]  (first = in use)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    // [{object, id, title, filename, kind, colorspace, created (ms),
    //   systemWide, removable, hasVcgt, qualifier, scope, warnings,
    //   metadata: {key: value}}]
    Q_PROPERTY(QVariantList profiles READ profiles NOTIFY changed)
public:
    explicit DevicesColord(QObject *parent = nullptr);

    bool available() const { return m_available; }
    QVariantList devices() const { return m_devices; }
    QVariantList profiles() const { return m_profiles; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void assign(const QString &device, const QString &profile);
    Q_INVOKABLE void makeDefault(const QString &device, const QString &profile);
    Q_INVOKABLE void unassign(const QString &device, const QString &profile);
    Q_INVOKABLE void setEnabled(const QString &device, bool enabled);
    // an ICC file; "" when done, else why not
    Q_INVOKABLE QString importFile(const QString &path);
    Q_INVOKABLE void removeProfile(const QString &profile);
    Q_INVOKABLE void installSystemWide(const QString &profile);

    // what an ICC file says about itself (read from the file, like the
    // KDE module does with lcms): {version, size, whitePoint (Kelvin, 0 =
    // unknown), description, model, copyright, namedColors: [{name,
    // color ("#rrggbb"), values (the stored numbers as text)}]}
    Q_INVOKABLE QVariantMap fileInfo(const QString &filename) const;
    // whether a device of this kind can be calibrated with the measuring
    // instruments colord sees: {possible, text, tool (a calibration app
    // installed here, "" if none)}
    Q_INVOKABLE QVariantMap calibration(const QString &deviceKind) const;

Q_SIGNALS:
    void changed();
    void done(const QString &action, const QString &error);

private Q_SLOTS:
    void changedLater();

private:
    void call(const QString &action, const QString &path, const QString &iface, const QString &method, const QVariantList &args);
    bool m_available = false;
    bool m_pending = false;
    QVariantList m_devices;
    QVariantList m_profiles;
};
