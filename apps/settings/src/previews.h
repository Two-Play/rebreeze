/*
    Pictures of window frames and application styles, as KDE's own pages
    show them. They are drawn by this program started again in a hidden
    mode (offscreen): a frame or style plugin that crashes then only costs
    its picture, not the settings window. The pictures are kept in the
    cache until the colours or the button layout change.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QSet>
#include <QStringList>

class QProcess;

class Previews : public QObject
{
    Q_OBJECT
    // goes up whenever a picture is ready (bindings read it to update)
    Q_PROPERTY(int revision READ revision NOTIFY ready)

public:
    explicit Previews(QObject *parent = nullptr);

    int revision() const { return m_revision; }

    // a window frame (plugin, theme as KDE names them); "" while it is
    // being drawn, "!" if it could not be drawn, else a file URL
    Q_INVOKABLE QString decoration(const QString &plugin, const QString &theme, const QString &caption);
    // an application style with a few controls; labels: two buttons, a
    // check box, a radio button, a list and a text field
    Q_INVOKABLE QString style(const QString &name, const QStringList &labels);
    // the window frame plugins: [{id, name}]
    Q_INVOKABLE QVariantList decorationPlugins() const;

Q_SIGNALS:
    void ready();

private:
    QString request(const QString &kind, const QStringList &args);
    void next();

    int m_revision = 0;
    QStringList m_queue;   // cache files still to draw
    QHash<QString, QStringList> m_jobs;   // file → arguments
    QSet<QString> m_failed;
    QProcess *m_running = nullptr;
};

// the hidden drawing mode: rebreeze-settings --render-decoration|--render-style …
bool isPreviewRender(int argc, char **argv);
int renderPreview(int argc, char **argv);
