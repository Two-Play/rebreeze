/*
    Digital cameras for the "Cameras" page (replaces kcm_kamera): the
    cameras the camera:/ file access knows (kamerarc, like the KDE module)
    plus the ones plugged in right now, adding a camera by model and port
    (USB or serial), removing it, testing the connection, its summary and
    the camera's own settings (gPhoto2 configuration).

    libgphoto2 is loaded at run time (QLibrary), so building needs no
    gPhoto2 headers; the few structures used are declared here. Camera
    work runs in a thread, results come back as signals.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QMutex>
#include <QPointer>
#include <QThread>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class DevicesCameras : public QObject
{
    Q_OBJECT
    // libgphoto2 could be loaded
    Q_PROPERTY(bool available READ available CONSTANT)
    // [{name, model, path, saved (in kamerarc), connected}]
    Q_PROPERTY(QVariantList cameras READ cameras NOTIFY camerasChanged)
    // a camera operation is running
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit DevicesCameras(QObject *parent = nullptr);
    ~DevicesCameras() override;

    bool available() const { return m_ok; }
    QVariantList cameras() const { return m_cameras; }
    bool busy() const { return m_busy; }

    // reads kamerarc and looks for plugged-in cameras
    Q_INVOKABLE void refresh();
    // all camera models gPhoto2 supports: [{model, usb, serial, status}]
    Q_INVOKABLE QVariantList models();
    // serial ports: ["serial:/dev/ttyS0", …]
    Q_INVOKABLE QStringList serialPorts();
    // remembers a camera for camera:/ ("usb:" or "serial:/dev/…")
    Q_INVOKABLE void add(const QString &model, const QString &path);
    Q_INVOKABLE void remove(const QString &name);

    // asynchronous; finished(op, error, result) follows; op "test",
    // "summary" (result: text), "config" (result: [{name, label, section,
    // type ("text", "range", "toggle", "choice", "date", "button"),
    // value, choices, min, max, step, readonly}]), "set"
    Q_INVOKABLE void test(const QString &model, const QString &path);
    Q_INVOKABLE void summary(const QString &model, const QString &path);
    Q_INVOKABLE void config(const QString &model, const QString &path);
    // values: {name: value}
    Q_INVOKABLE void setConfig(const QString &model, const QString &path, const QVariantMap &values);
    // runs a camera action (a "button" of config()); op "press"
    Q_INVOKABLE void press(const QString &model, const QString &path, const QString &name);

Q_SIGNALS:
    void camerasChanged();
    void busyChanged();
    void finished(const QString &op, const QString &error, const QVariant &result);

private:
    struct Lib;
    QVariantList savedCameras() const;
    void run(const QString &op, const QString &model, const QString &path, const QVariantMap &values);
    bool m_ok = false;
    bool m_busy = false;
    Lib *m_lib = nullptr;
    QMutex m_mutex;
    QPointer<QThread> m_detect;   // the look for plugged-in cameras
    QPointer<QThread> m_thread;   // the running worker: waited for in the destructor
    QVariantList m_cameras;
    QVariantList m_models;
};
