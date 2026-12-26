/*
    See-through ReBreeze windows (the Mica look),
    shared by all apps:

      Glass         the setting, the same for every ReBreeze app
                    (rebreezerc, [Glass] Transparency and Blur), read live
      WindowGlass   put into a window to take part

    Mica: only the desktop wallpaper shows through, blurred, never the
    windows behind (a white page behind would wash the window out, and
    KWin drops its blur in the overview and during some animations). The
    window draws the wallpaper itself: Glass reads the wallpaper of every
    screen from Plasma's configuration, and a small KWin script, loaded
    by the app over D-Bus, tells it where its windows are on which screen
    (on Wayland an app cannot know that itself). As long as no wallpaper
    or no position is known, KWin blurs behind the window as before.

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

#include "rebreezeui_export.h"

#include <KConfigWatcher>
#include <KSharedConfig>

#include <QHash>
#include <QObject>
#include <QPointer>
#include <QRect>
#include <QUrl>
#include <QWindow>

class QFileSystemWatcher;
class WindowGlass;

class REBREEZEUI_EXPORT Glass : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.Glass")
    // see-through surfaces
    Q_PROPERTY(bool transparency READ transparency WRITE setTransparency NOTIFY changed)
    // the desktop behind them blurred (only with transparency)
    Q_PROPERTY(bool blur READ blur WRITE setBlur NOTIFY changed)
    // how strongly it is blurred, 0 … 100 (rebreezerc, [Glass] BlurStrength)
    Q_PROPERTY(int blurStrength READ blurStrength WRITE setBlurStrength NOTIFY changed)
    // the one switch of the settings app: see-through with blur, or solid
    // (writes both settings above, every ReBreeze app follows at once)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    // rounded corners (rebreezerc, [Windows] RoundedCorners): the settings
    // app also tells the window decoration and the Plasma theme
    Q_PROPERTY(bool rounded READ rounded WRITE setRounded NOTIFY changed)
    // for windows that draw their own frame; 0 when not rounded
    Q_PROPERTY(int cornerRadius READ cornerRadius NOTIFY changed)
    // controls (text fields, sliders, lists …) drawn by the application
    // style like in other KDE apps, not in the ReBreeze design
    // (rebreezerc, [Apps] SystemControls); apps read it when they start
    Q_PROPERTY(bool systemControls READ systemControls WRITE setSystemControls NOTIFY changed)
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
    int blurStrength() const;
    void setBlurStrength(int strength);
    bool rounded() const;
    void setRounded(bool on);
    int cornerRadius() const;
    bool systemControls() const;
    void setSystemControls(bool on);
    // picks the Qt Quick Controls style; before the first QML is loaded
    static void applyControlStyle();
    bool enabled() const { return transparency() && blur(); }
    void setEnabled(bool on);
    bool available() const;
    bool active() const { return m_used && transparency(); }
    bool blurActive() const { return active() && blur(); }

    void use();

    // ---- Mica ----
    // the wallpaper picture of Plasma's screen number (KWin's order) in
    // that activity, empty when it is no plain picture
    QUrl wallpaper(int screen, const QString &activity) const;
    void addWindow(WindowGlass *window);
    void removeWindow(WindowGlass *window);

public Q_SLOTS:
    // from the KWin script: one line per window of this app,
    // "x y width height screen ox oy owidth oheight activity" (client
    // area and screen in KWin's logical coordinates)
    Q_SCRIPTABLE void place(const QString &windows);

Q_SIGNALS:
    void changed();
    void wallpapersChanged();

private:
    explicit Glass(QObject *parent = nullptr);
    void readWallpapers();
    void startScript();
    void stopScript();

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    bool m_used = false;
    // "screen|activity" -> picture
    QHash<QString, QUrl> m_wallpapers;
    QFileSystemWatcher *m_fileWatcher = nullptr;
    QList<QPointer<WindowGlass>> m_windows;
    QString m_scriptName;
    // loadScript has been sent and has not answered yet
    bool m_starting = false;
    QString m_lastPlace;
};

class REBREEZEUI_EXPORT WindowGlass : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    // off for a window that should stay solid (dialogs)
    Q_PROPERTY(bool enabled MEMBER m_enabled WRITE setEnabled NOTIFY enabledChanged)
    // Mica: the wallpaper is drawn by the window (see above)
    Q_PROPERTY(bool mica READ mica NOTIFY placeChanged)
    Q_PROPERTY(QUrl wallpaper READ wallpaper NOTIFY placeChanged)
    // the screen's size and where the window's content is on it
    Q_PROPERTY(QSize screenSize READ screenSize NOTIFY placeChanged)
    Q_PROPERTY(QPoint offset READ offset NOTIFY placeChanged)
    // the corners of a window with its own frame: nothing is blurred outside
    Q_PROPERTY(int radius MEMBER m_radius WRITE setRadius NOTIFY radiusChanged)

public:
    explicit WindowGlass(QObject *parent = nullptr);
    ~WindowGlass() override;

    QWindow *window() const { return m_window; }
    void setWindow(QWindow *window);
    void setEnabled(bool on);
    void setRadius(int radius);
    bool mica() const;
    QUrl wallpaper() const { return m_wallpaper; }
    QSize screenSize() const { return m_screen.size(); }
    QPoint offset() const { return m_client.topLeft() - m_screen.topLeft(); }
    // from Glass: where KWin has the window
    void setPlace(const QRect &client, const QRect &screen, const QUrl &wallpaper);

Q_SIGNALS:
    void windowChanged();
    void enabledChanged();
    void radiusChanged();
    void placeChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void apply();

    QPointer<QWindow> m_window;
    bool m_enabled = true;
    int m_radius = 0;
    QRect m_client;
    QRect m_screen;
    QUrl m_wallpaper;
};
