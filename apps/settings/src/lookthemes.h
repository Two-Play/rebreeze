/*
    Helper of the "Themes" and "Background" pages: everything the KDE
    modules for colours, icons, pointers, global themes, Plasma styles,
    application styles and window frames do beyond reading and writing a
    config key: listing themes with the facts the pages show, installing
    themes from a file, removing them, editing colour schemes, applying
    parts of a global theme and the desktop wallpaper per screen.

    With dryRun on, calls that change the system or a running program
    are only recorded in lastCall (tests).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class LookThemes : public QObject
{
    Q_OBJECT
    // goes up after a theme was installed or removed
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    Q_PROPERTY(bool dryRun MEMBER m_dryRun NOTIFY changed)
    // the last call that would have changed something (dry run)
    Q_PROPERTY(QString lastCall READ lastCall NOTIFY changed)

public:
    explicit LookThemes(QObject *parent = nullptr);
    int revision() const { return m_revision; }
    QString lastCall() const { return m_lastCall; }

    // ---- Colour schemes ----------------------------------------------
    // [{id, name, path, removable, dark, window, windowText, view, text,
    //   button, buttonText, header, highlight, highlightText, link,
    //   titleActive, titleActiveText, titleInactive, accentTitle, tint}]
    Q_INVOKABLE QVariantList schemes() const;
    // every colour and option of a scheme: {"Colors:View/BackgroundNormal":
    // "#rrggbb", "WM/activeBackground": …, "General/TintFactor": 0.1, …}
    Q_INVOKABLE QVariantMap schemeValues(const QString &id) const;
    // the colour roles of a scheme the editor shows: [{set, key}]
    Q_INVOKABLE QVariantList schemeRoles() const;
    // writes a new scheme (the user's folder) from a base scheme with the
    // given values changed; returns its id ("" on error)
    Q_INVOKABLE QString saveScheme(const QString &name, const QString &baseId, const QVariantMap &values);
    // copies a .colors file to the user's schemes; returns the id or ""
    Q_INVOKABLE QString installScheme(const QString &url);
    // moves a scheme of the user to the trash
    Q_INVOKABLE bool removeScheme(const QString &id);
    // applies a scheme; accent "#rrggbb" or "" (the scheme's own)
    Q_INVOKABLE void applyScheme(const QString &id, const QString &accent);
    // takes the accent colour from the wallpaper now (Plasma does it on
    // every wallpaper change while kdeglobals accentColorFromWallpaper is set)
    Q_INVOKABLE void accentFromWallpaper();

    // ---- Icons and pointers ------------------------------------------
    // [{id, name, removable, comment}]
    Q_INVOKABLE QVariantList iconThemes() const;
    // [{id, name, removable, sizes: [24, 32 …], previews: [png files]}]
    Q_INVOKABLE QVariantList cursorThemes() const;
    // a theme archive (tar.gz/bz2/xz) unpacked into the user's folder of
    // a kind: "icons", "cursors", "gtk", "aurorae", "union"; "" or an error
    Q_INVOKABLE QString installArchive(const QString &url, const QString &kind);
    // in a thread; archiveInstalled(kind, error) follows ("" = installed)
    Q_INVOKABLE void installArchiveAsync(const QString &url, const QString &kind);
    // moves a theme folder of the user to the trash
    Q_INVOKABLE bool removeFolderTheme(const QString &kind, const QString &id);

    // ---- Plasma styles, global themes, application styles -------------
    // [{id, name, description, removable, followsColors, dark, path}]
    Q_INVOKABLE QVariantList plasmaStyles() const;
    // [{id, name, description, preview, removable, parts: [...], hasLayout}]
    Q_INVOKABLE QVariantList globalThemes() const;
    // a KPackage (Plasma/Theme, Plasma/LookAndFeel …) from an archive,
    // installed or updated with kpackagetool6; "" or the error
    Q_INVOKABLE QString installPackage(const QString &url, const QString &type);
    Q_INVOKABLE QString removePackage(const QString &id, const QString &type);
    // applies the chosen parts of a global theme ("colors", "widgetStyle",
    // "decoration", "borderSize", "titlebarLayout", "icons", "plasmaTheme",
    // "cursors", "fonts", "windowSwitcher", "splash", "layout")
    Q_INVOKABLE void applyGlobalTheme(const QString &id, const QStringList &parts);
    // saves the current look as a new global theme of the user; "" or the error
    Q_INVOKABLE QString saveCurrentTheme(const QString &name, const QString &previewUrl);
    // Union styles (the new style engine): [{id, name, removable}]
    Q_INVOKABLE QVariantList unionStyles() const;
    // GTK themes of the user that can be removed
    Q_INVOKABLE QStringList userGtkThemes() const;

    // ---- Options of a theme, from its kcfg file -------------------------
    // [{group, key, type, default, choices, min, max, label}] with entries
    // that have parameters ($(…)) unfolded into their real keys
    Q_INVOKABLE QVariantList kcfgEntries(const QString &kcfgName) const;

    // ---- Wallpaper -----------------------------------------------------
    // Plasma's screens: [{id: number, name: connector}]
    Q_INVOKABLE QVariantList wallpaperScreens() const;
    // {plugin, General: {key: value}} of a screen's desktop
    Q_INVOKABLE QVariantMap wallpaperOf(int screen) const;
    // sets the plugin and changed keys of a screen's desktop (through
    // Plasma, like the KDE module)
    Q_INVOKABLE void setWallpaper(const QString &plugin, const QVariantMap &values, int screen);

    // ---- Get new … --------------------------------------------------------
    // opens KDE's download window (the app knewstuff-dialog6) for a
    // .knsrc file like "icons.knsrc"; getNewFinished(knsrc) and a new
    // revision follow when it is closed
    Q_INVOKABLE void getNew(const QString &knsrc);
    Q_INVOKABLE bool canGetNew() const;

Q_SIGNALS:
    void changed();
    void getNewFinished(const QString &knsrc);
    void archiveInstalled(const QString &kind, const QString &error);

private:
    bool record(const QString &call);
    void bump();

    int m_revision = 0;
    bool m_dryRun = false;
    QString m_lastCall;
};
