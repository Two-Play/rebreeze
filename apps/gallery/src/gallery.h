/*
    The little the gallery needs from C++:

      schemes        the installed colour schemes ({id, name})
      scheme         the one the gallery shows itself in ("" = the system's);
                     only for this window, nothing is saved, the desktop
                     keeps its own
      grab()         a picture of a window (tests)

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class QWindow;

class Gallery : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList schemes READ schemes CONSTANT)
    Q_PROPERTY(QString scheme READ scheme WRITE setScheme NOTIFY schemeChanged)
public:
    explicit Gallery(QObject *parent = nullptr);

    QVariantList schemes() const;
    QString scheme() const { return m_scheme; }
    void setScheme(const QString &id);

    Q_INVOKABLE bool grab(QWindow *window, const QString &path);

Q_SIGNALS:
    void schemeChanged();

private:
    QString m_scheme;
};
