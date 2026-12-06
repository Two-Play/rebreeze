/*
    See-through ReBreeze windows with the desktop blurred behind them (like
    the Mica/Acrylic look of Windows 11), shared by all apps:

      Glass         the setting, the same for every ReBreeze app
                    (rebreezerc, [Glass] Transparency and Blur), read live
      WindowGlass   put into a window to take part: asks KWin to blur
                    behind it while the setting is on

        import ReBreeze.Ui
        ApplicationWindow {
            id: win
            color: Style.windowBackground
            WindowGlass { window: win }
        }

    Apps without a WindowGlass stay solid, whatever the setting says. The
    colours for see-through surfaces are tokens of Style (windowBackground,
    surfaceBackground, raised, glassy(), …).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>

#include <QObject>
#include <QPointer>
#include <QWindow>

class Glass : public QObject
{
    Q_OBJECT
    // see-through surfaces
    Q_PROPERTY(bool transparency READ transparency WRITE setTransparency NOTIFY changed)
    // the desktop behind them blurred (only with transparency)
    Q_PROPERTY(bool blur READ blur WRITE setBlur NOTIFY changed)
    // the one switch of the settings app: see-through with blur, or solid
    // (writes both settings above, every ReBreeze app follows at once)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    // KWin can blur (the effect is on)
    Q_PROPERTY(bool available READ available CONSTANT)
    // this app takes part (it has a WindowGlass) and the setting is on
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(bool blurActive READ blurActive NOTIFY changed)

public:
    static Glass *self();

    bool transparency() const;
    void setTransparency(bool on);
    bool blur() const;
    void setBlur(bool on);
    bool enabled() const { return transparency() && blur(); }
    void setEnabled(bool on);
    bool available() const;
    bool active() const { return m_used && transparency(); }
    bool blurActive() const { return active() && blur(); }

    void use();

Q_SIGNALS:
    void changed();

private:
    explicit Glass(QObject *parent = nullptr);

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    bool m_used = false;
};

class WindowGlass : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    // off for a window that should stay solid (dialogs)
    Q_PROPERTY(bool enabled MEMBER m_enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    explicit WindowGlass(QObject *parent = nullptr);
    ~WindowGlass() override;

    QWindow *window() const { return m_window; }
    void setWindow(QWindow *window);
    void setEnabled(bool on);

Q_SIGNALS:
    void windowChanged();
    void enabledChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void apply();

    QPointer<QWindow> m_window;
    bool m_enabled = true;
};
