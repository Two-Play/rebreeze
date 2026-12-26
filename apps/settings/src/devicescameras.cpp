/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "devicescameras.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedString>
#include <QLibrary>
#include <QMutexLocker>
#include <QThread>

#include <QSet>

#include <cstring>
#include <functional>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DevicesCameras)

namespace
{
// ---- the parts of the gPhoto2 2.5 C API used here ------------------------
using Ptr = void *;
// CameraAbilities (gphoto2-abilities-list.h); passed by value to
// gp_camera_set_abilities, so its size is checked against the library
// at run time before that is used
struct CameraAbilities {
    char model[128];
    int status;          // 0 production, 1 testing, 2 experimental, 3 deprecated
    int port;            // GPPortType bits: 1 serial, 4 usb, …
    int speed[64];
    int operations, fileOperations, folderOperations;
    int usbVendor, usbProduct, usbClass, usbSubclass, usbProtocol;
    char library[1024];
    char id[1024];
    int deviceType;
    int reserved[7];
};
struct CameraText {
    char text[32 * 1024];
};
enum WidgetType { Window = 0, Section, Text, Range, Toggle, Radio, Menu, Button, Date };
// the value of a button widget: what pressing it does (CameraWidgetCallback)
using ButtonAction = int (*)(Ptr camera, Ptr widget, Ptr context);
const int portSerial = 1;
const int portUsb = 4;

KConfig kamerarc()
{
    return KConfig(u"kamerarc"_s, KConfig::SimpleConfig);
}
}

struct DevicesCameras::Lib {
    QLibrary gphoto{u"gphoto2"_s, 6};
    QLibrary port{u"gphoto2_port"_s, 12};
    bool abilitiesBySize = false;   // CameraAbilities above matches the library

    Ptr (*context_new)() = nullptr;
    void (*context_unref)(Ptr) = nullptr;
    int (*abilities_list_new)(Ptr *) = nullptr;
    int (*abilities_list_load)(Ptr, Ptr) = nullptr;
    int (*abilities_list_count)(Ptr) = nullptr;
    int (*abilities_list_get_abilities)(Ptr, int, void *) = nullptr;
    int (*abilities_list_lookup_model)(Ptr, const char *) = nullptr;
    int (*abilities_list_detect)(Ptr, Ptr, Ptr, Ptr) = nullptr;
    int (*abilities_list_free)(Ptr) = nullptr;
    int (*port_info_list_new)(Ptr *) = nullptr;
    int (*port_info_list_load)(Ptr) = nullptr;
    int (*port_info_list_count)(Ptr) = nullptr;
    int (*port_info_list_get_info)(Ptr, int, Ptr *) = nullptr;
    int (*port_info_list_lookup_path)(Ptr, const char *) = nullptr;
    int (*port_info_list_free)(Ptr) = nullptr;
    int (*port_info_get_path)(Ptr, char **) = nullptr;
    int (*list_new)(Ptr *) = nullptr;
    int (*list_count)(Ptr) = nullptr;
    int (*list_get_name)(Ptr, int, const char **) = nullptr;
    int (*list_get_value)(Ptr, int, const char **) = nullptr;
    int (*list_free)(Ptr) = nullptr;
    int (*camera_new)(Ptr *) = nullptr;
    int (*camera_set_abilities)(Ptr, CameraAbilities) = nullptr;
    int (*camera_set_port_info)(Ptr, Ptr) = nullptr;
    int (*camera_init)(Ptr, Ptr) = nullptr;
    int (*camera_exit)(Ptr, Ptr) = nullptr;
    int (*camera_unref)(Ptr) = nullptr;
    int (*camera_get_summary)(Ptr, CameraText *, Ptr) = nullptr;
    int (*camera_get_config)(Ptr, Ptr *, Ptr) = nullptr;
    int (*camera_set_config)(Ptr, Ptr, Ptr) = nullptr;
    int (*widget_count_children)(Ptr) = nullptr;
    int (*widget_get_child)(Ptr, int, Ptr *) = nullptr;
    int (*widget_get_child_by_name)(Ptr, const char *, Ptr *) = nullptr;
    int (*widget_get_type)(Ptr, int *) = nullptr;
    int (*widget_get_label)(Ptr, const char **) = nullptr;
    int (*widget_get_name)(Ptr, const char **) = nullptr;
    int (*widget_get_value)(Ptr, void *) = nullptr;
    int (*widget_set_value)(Ptr, const void *) = nullptr;
    int (*widget_count_choices)(Ptr) = nullptr;
    int (*widget_get_choice)(Ptr, int, const char **) = nullptr;
    int (*widget_get_range)(Ptr, float *, float *, float *) = nullptr;
    int (*widget_get_readonly)(Ptr, int *) = nullptr;
    int (*widget_free)(Ptr) = nullptr;
    const char *(*result_as_string)(int) = nullptr;

    bool load()
    {
        if (!gphoto.load() || !port.load()) return false;
        bool ok = true;
        auto get = [&](QLibrary &lib, auto &fn, const char *name) {
            fn = reinterpret_cast<std::remove_reference_t<decltype(fn)>>(lib.resolve(name));
            if (!fn) ok = false;
        };
        get(gphoto, context_new, "gp_context_new");
        get(gphoto, context_unref, "gp_context_unref");
        get(gphoto, abilities_list_new, "gp_abilities_list_new");
        get(gphoto, abilities_list_load, "gp_abilities_list_load");
        get(gphoto, abilities_list_count, "gp_abilities_list_count");
        get(gphoto, abilities_list_get_abilities, "gp_abilities_list_get_abilities");
        get(gphoto, abilities_list_lookup_model, "gp_abilities_list_lookup_model");
        get(gphoto, abilities_list_detect, "gp_abilities_list_detect");
        get(gphoto, abilities_list_free, "gp_abilities_list_free");
        get(port, port_info_list_new, "gp_port_info_list_new");
        get(port, port_info_list_load, "gp_port_info_list_load");
        get(port, port_info_list_count, "gp_port_info_list_count");
        get(port, port_info_list_get_info, "gp_port_info_list_get_info");
        get(port, port_info_list_lookup_path, "gp_port_info_list_lookup_path");
        get(port, port_info_list_free, "gp_port_info_list_free");
        get(port, port_info_get_path, "gp_port_info_get_path");
        get(gphoto, list_new, "gp_list_new");
        get(gphoto, list_count, "gp_list_count");
        get(gphoto, list_get_name, "gp_list_get_name");
        get(gphoto, list_get_value, "gp_list_get_value");
        get(gphoto, list_free, "gp_list_free");
        get(gphoto, camera_new, "gp_camera_new");
        get(gphoto, camera_set_abilities, "gp_camera_set_abilities");
        get(gphoto, camera_set_port_info, "gp_camera_set_port_info");
        get(gphoto, camera_init, "gp_camera_init");
        get(gphoto, camera_exit, "gp_camera_exit");
        get(gphoto, camera_unref, "gp_camera_unref");
        get(gphoto, camera_get_summary, "gp_camera_get_summary");
        get(gphoto, camera_get_config, "gp_camera_get_config");
        get(gphoto, camera_set_config, "gp_camera_set_config");
        get(gphoto, widget_count_children, "gp_widget_count_children");
        get(gphoto, widget_get_child, "gp_widget_get_child");
        get(gphoto, widget_get_child_by_name, "gp_widget_get_child_by_name");
        get(gphoto, widget_get_type, "gp_widget_get_type");
        get(gphoto, widget_get_label, "gp_widget_get_label");
        get(gphoto, widget_get_name, "gp_widget_get_name");
        get(gphoto, widget_get_value, "gp_widget_get_value");
        get(gphoto, widget_set_value, "gp_widget_set_value");
        get(gphoto, widget_count_choices, "gp_widget_count_choices");
        get(gphoto, widget_get_choice, "gp_widget_get_choice");
        get(gphoto, widget_get_range, "gp_widget_get_range");
        get(gphoto, widget_get_readonly, "gp_widget_get_readonly");
        get(gphoto, widget_free, "gp_widget_free");
        get(gphoto, result_as_string, "gp_result_as_string");
        return ok;
    }
    QString error(int code) const
    {
        return QString::fromUtf8(result_as_string(code));
    }
};

DevicesCameras::DevicesCameras(QObject *parent)
    : QObject(parent)
    , m_lib(new Lib)
{
    m_ok = m_lib->load();
    if (m_ok) {
        // how much the library writes for one CameraAbilities: the copy
        // ends with zeroed reserved fields, so the last changed byte marks
        // its size
        Ptr ctx = m_lib->context_new();
        Ptr list = nullptr;
        m_lib->abilities_list_new(&list);
        if (m_lib->abilities_list_load(list, ctx) >= 0 && m_lib->abilities_list_count(list) > 0) {
            QByteArray buf(16384, char(0xAA));
            m_lib->abilities_list_get_abilities(list, 0, buf.data());
            int last = buf.size() - 1;
            while (last > 0 && buf[last] == char(0xAA)) --last;
            m_lib->abilitiesBySize = last + 1 == int(sizeof(CameraAbilities));
        }
        m_lib->abilities_list_free(list);
        m_lib->context_unref(ctx);
    }
    refresh();
}

DevicesCameras::~DevicesCameras()
{
    // the workers use this object: they must be over first
    if (m_thread) m_thread->wait();
    if (m_detect) m_detect->wait();
    QMutexLocker lock(&m_mutex);
    delete m_lib;
}

QVariantList DevicesCameras::models()
{
    if (!m_ok || !m_models.isEmpty()) return m_models;
    QMutexLocker lock(&m_mutex);
    Ptr ctx = m_lib->context_new();
    Ptr list = nullptr;
    m_lib->abilities_list_new(&list);
    if (m_lib->abilities_list_load(list, ctx) >= 0) {
        CameraAbilities a;
        const int n = m_lib->abilities_list_count(list);
        QByteArray buf(16384, 0);
        for (int i = 0; i < n; ++i) {
            if (m_lib->abilities_list_get_abilities(list, i, buf.data()) < 0) continue;
            std::memcpy(&a, buf.constData(), sizeof(a));
            a.model[sizeof(a.model) - 1] = 0;
            m_models << QVariantMap{{u"model"_s, QString::fromUtf8(a.model)},
                                    {u"usb"_s, (a.port & portUsb) != 0},
                                    {u"serial"_s, (a.port & portSerial) != 0},
                                    {u"status"_s, a.status}};
        }
    }
    m_lib->abilities_list_free(list);
    m_lib->context_unref(ctx);
    return m_models;
}

QStringList DevicesCameras::serialPorts()
{
    QStringList out;
    if (!m_ok) return out;
    QMutexLocker lock(&m_mutex);
    Ptr list = nullptr;
    m_lib->port_info_list_new(&list);
    if (m_lib->port_info_list_load(list) >= 0) {
        const int n = m_lib->port_info_list_count(list);
        for (int i = 0; i < n; ++i) {
            Ptr info = nullptr;
            char *path = nullptr;
            if (m_lib->port_info_list_get_info(list, i, &info) < 0 || m_lib->port_info_get_path(info, &path) < 0 || !path) continue;
            const QString p = QString::fromUtf8(path);
            if (p.startsWith(u"serial:"_s) && p != u"serial:"_s) out << p;
        }
    }
    m_lib->port_info_list_free(list);
    return out;
}

// the cameras saved in kamerarc
QVariantList DevicesCameras::savedCameras() const
{
    QVariantList out;
    const KConfig config = kamerarc();
    for (const QString &g : config.groupList()) {
        const KConfigGroup grp = config.group(g);
        const QString model = grp.readEntry("Model", g);
        out << QVariantMap{{u"name"_s, g}, {u"model"_s, model}, {u"path"_s, grp.readEntry("Path", u"usb:"_s)},
                           {u"saved"_s, true}, {u"connected"_s, false}};
    }
    return out;
}

// the saved cameras at once; the look for plugged-in ones (libgphoto2 can
// take seconds) runs in a thread and adds them when it is done
void DevicesCameras::refresh()
{
    m_cameras = savedCameras();
    Q_EMIT camerasChanged();
    if (!m_ok || (m_detect && m_detect->isRunning())) return;
    auto *found = new QList<QPair<QString, QString>>;
    QThread *thread = QThread::create([this, found] {
        if (!m_mutex.tryLock()) return;   // an operation is running: the next refresh looks again
        Ptr ctx = m_lib->context_new();
        Ptr abilities = nullptr, ports = nullptr, list = nullptr;
        m_lib->abilities_list_new(&abilities);
        m_lib->port_info_list_new(&ports);
        m_lib->list_new(&list);
        if (m_lib->abilities_list_load(abilities, ctx) >= 0 && m_lib->port_info_list_load(ports) >= 0
            && m_lib->abilities_list_detect(abilities, ports, list, ctx) >= 0) {
            const int n = m_lib->list_count(list);
            for (int i = 0; i < n; ++i) {
                const char *name = nullptr, *value = nullptr;
                m_lib->list_get_name(list, i, &name);
                m_lib->list_get_value(list, i, &value);
                found->append({QString::fromUtf8(name), QString::fromUtf8(value)});
            }
        }
        m_lib->list_free(list);
        m_lib->port_info_list_free(ports);
        m_lib->abilities_list_free(abilities);
        m_lib->context_unref(ctx);
        m_mutex.unlock();
    });
    connect(thread, &QThread::finished, this, [this, thread, found] {
        QVariantList out = savedCameras();
        for (const auto &f : std::as_const(*found)) {
            bool known = false;
            for (QVariant &c : out) {
                QVariantMap m = c.toMap();
                if (m.value(u"model"_s).toString() == f.first) {
                    m[u"connected"_s] = true;
                    c = m;
                    known = true;
                }
            }
            if (!known)
                out << QVariantMap{{u"name"_s, f.first}, {u"model"_s, f.first}, {u"path"_s, f.second}, {u"saved"_s, false}, {u"connected"_s, true}};
        }
        delete found;
        thread->deleteLater();
        if (out != m_cameras) {
            m_cameras = out;
            Q_EMIT camerasChanged();
        }
    });
    m_detect = thread;
    thread->start();
}

void DevicesCameras::add(const QString &model, const QString &path)
{
    if (model.isEmpty()) return;
    KConfig config = kamerarc();
    KConfigGroup g = config.group(model);
    g.writeEntry("Model", model);
    // a plugged-in USB camera's exact port ("usb:001,005") changes: keep "usb:"
    g.writeEntry("Path", path.startsWith(u"usb:"_s) ? u"usb:"_s : path);
    config.sync();
    refresh();
}

void DevicesCameras::remove(const QString &name)
{
    KConfig config = kamerarc();
    config.deleteGroup(name);
    config.sync();
    refresh();
}

void DevicesCameras::test(const QString &model, const QString &path)
{
    run(u"test"_s, model, path, {});
}

void DevicesCameras::summary(const QString &model, const QString &path)
{
    run(u"summary"_s, model, path, {});
}

void DevicesCameras::config(const QString &model, const QString &path)
{
    run(u"config"_s, model, path, {});
}

void DevicesCameras::setConfig(const QString &model, const QString &path, const QVariantMap &values)
{
    run(u"set"_s, model, path, values);
}

void DevicesCameras::press(const QString &model, const QString &path, const QString &name)
{
    run(u"press"_s, model, path, {{u"name"_s, name}});
}

void DevicesCameras::run(const QString &op, const QString &model, const QString &path, const QVariantMap &values)
{
    if (!m_ok) {
        Q_EMIT finished(op, i18n("gPhoto2 is not installed."), {});
        return;
    }
    if (m_busy) return;
    m_busy = true;
    Q_EMIT busyChanged();
    QThread *thread = QThread::create([this, op, model, path, values] {
        QString error;
        QVariant result;
        {
            QMutexLocker lock(&m_mutex);
            Lib *l = m_lib;
            Ptr ctx = l->context_new();
            Ptr cam = nullptr;
            l->camera_new(&cam);
            Ptr abilities = nullptr, ports = nullptr;
            l->abilities_list_new(&abilities);
            l->port_info_list_new(&ports);
            l->abilities_list_load(abilities, ctx);
            l->port_info_list_load(ports);
            // the model (only if CameraAbilities matches; otherwise
            // gPhoto2 finds the model on the port itself)
            const int mi = l->abilities_list_lookup_model(abilities, model.toUtf8().constData());
            if (mi >= 0 && l->abilitiesBySize) {
                CameraAbilities a;
                l->abilities_list_get_abilities(abilities, mi, &a);
                l->camera_set_abilities(cam, a);
            }
            const int pi = l->port_info_list_lookup_path(ports, path.toUtf8().constData());
            if (pi >= 0) {
                Ptr info = nullptr;
                l->port_info_list_get_info(ports, pi, &info);
                l->camera_set_port_info(cam, info);
            }
            int rc = l->camera_init(cam, ctx);
            const bool opened = rc >= 0;
            if (rc < 0) {
                error = i18n("The camera does not answer (%1). Check that it is plugged in, switched on and not used by another app.", l->error(rc));
            } else if (op == u"summary"_s) {
                auto *text = new CameraText;
                rc = l->camera_get_summary(cam, text, ctx);
                text->text[sizeof(text->text) - 1] = 0;
                if (rc < 0) error = i18n("The camera has no summary (%1).", l->error(rc));
                else result = QString::fromUtf8(text->text);
                delete text;
            } else if (op == u"config"_s || op == u"set"_s || op == u"press"_s) {
                Ptr top = nullptr;
                rc = l->camera_get_config(cam, &top, ctx);
                if (rc < 0) {
                    error = i18n("The camera has no settings to change (%1).", l->error(rc));
                } else if (op == u"press"_s) {
                    // a camera action (e.g. "autofocus", "erase card"): the
                    // widget holds the function that does it
                    Ptr w = nullptr;
                    ButtonAction action = nullptr;
                    const QByteArray name = values.value(u"name"_s).toString().toUtf8();
                    if (l->widget_get_child_by_name(top, name.constData(), &w) < 0 || l->widget_get_value(w, &action) < 0 || !action) {
                        error = i18n("The camera does not offer this action.");
                    } else {
                        rc = action(cam, w, ctx);
                        if (rc < 0) error = i18n("The camera could not do it (%1).", l->error(rc));
                    }
                } else if (op == u"set"_s) {
                    for (auto it = values.cbegin(); it != values.cend(); ++it) {
                        Ptr w = nullptr;
                        int type = 0;
                        if (l->widget_get_child_by_name(top, it.key().toUtf8().constData(), &w) < 0) continue;
                        l->widget_get_type(w, &type);
                        if (type == Text || type == Radio || type == Menu) {
                            const QByteArray s = it.value().toString().toUtf8();
                            l->widget_set_value(w, s.constData());
                        } else if (type == Range) {
                            const float f = it.value().toFloat();
                            l->widget_set_value(w, &f);
                        } else if (type == Toggle || type == Date) {
                            const int v = it.value().toInt();
                            l->widget_set_value(w, &v);
                        }
                    }
                    rc = l->camera_set_config(cam, top, ctx);
                    if (rc < 0) error = i18n("The camera did not take the settings (%1).", l->error(rc));
                } else {
                    QVariantList items;
                    std::function<void(Ptr, const QString &)> walk = [&](Ptr w, const QString &section) {
                        int type = 0, ro = 0;
                        const char *label = nullptr, *name = nullptr;
                        l->widget_get_type(w, &type);
                        l->widget_get_label(w, &label);
                        l->widget_get_name(w, &name);
                        if (type == Window || type == Section) {
                            const QString here = type == Section ? QString::fromUtf8(label) : section;
                            const int n = l->widget_count_children(w);
                            for (int i = 0; i < n; ++i) {
                                Ptr child = nullptr;
                                if (l->widget_get_child(w, i, &child) >= 0) walk(child, here);
                            }
                            return;
                        }
                        l->widget_get_readonly(w, &ro);
                        QVariantMap item{{u"name"_s, QString::fromUtf8(name)}, {u"label"_s, QString::fromUtf8(label)},
                                         {u"section"_s, section}, {u"readonly"_s, ro != 0}};
                        if (type == Text) {
                            const char *v = nullptr;
                            l->widget_get_value(w, &v);
                            item[u"type"_s] = u"text"_s;
                            item[u"value"_s] = QString::fromUtf8(v ? v : "");
                        } else if (type == Range) {
                            float v = 0, min = 0, max = 0, step = 0;
                            l->widget_get_value(w, &v);
                            l->widget_get_range(w, &min, &max, &step);
                            item[u"type"_s] = u"range"_s;
                            item[u"value"_s] = v;
                            item[u"min"_s] = min;
                            item[u"max"_s] = max;
                            item[u"step"_s] = step;
                        } else if (type == Toggle) {
                            int v = 0;
                            l->widget_get_value(w, &v);
                            item[u"type"_s] = u"toggle"_s;
                            item[u"value"_s] = v != 0;
                        } else if (type == Radio || type == Menu) {
                            const char *v = nullptr;
                            l->widget_get_value(w, &v);
                            QStringList choices;
                            const int n = l->widget_count_choices(w);
                            for (int i = 0; i < n; ++i) {
                                const char *c = nullptr;
                                if (l->widget_get_choice(w, i, &c) >= 0 && c) choices << QString::fromUtf8(c);
                            }
                            item[u"type"_s] = u"choice"_s;
                            item[u"value"_s] = QString::fromUtf8(v ? v : "");
                            item[u"choices"_s] = choices;
                        } else if (type == Date) {
                            int v = 0;
                            l->widget_get_value(w, &v);
                            item[u"type"_s] = u"date"_s;
                            item[u"value"_s] = qint64(v) * 1000;
                        } else if (type == Button) {
                            item[u"type"_s] = u"button"_s;
                        } else {
                            return;
                        }
                        items << item;
                    };
                    walk(top, QString());
                    result = items;
                }
                if (top) l->widget_free(top);
            }
            if (opened) l->camera_exit(cam, ctx);
            l->camera_unref(cam);
            l->port_info_list_free(ports);
            l->abilities_list_free(abilities);
            l->context_unref(ctx);
        }
        QMetaObject::invokeMethod(this, [this, op, error, result] {
            m_busy = false;
            Q_EMIT busyChanged();
            Q_EMIT finished(op, error, result);
        }, Qt::QueuedConnection);
    });
    connect(thread, &QThread::finished, thread, &QObject::deleteLater);
    m_thread = thread;
    thread->start();
}
