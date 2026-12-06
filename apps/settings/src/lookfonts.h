/*
    Helper of the pages "Fonts" and "Font management".

    Fonts: reads and builds the font strings of kdeglobals (family, size,
    style) and keeps the rendering part of ~/.config/fontconfig/fonts.conf
    the way KDE's font module writes it (KXftConfig: anti-aliasing,
    sub-pixel order, hinting, a size range without anti-aliasing), leaving
    every other rule in that file alone.

    Font management: talks to KDE's font installer service
    (org.kde.fontinst on the session bus, the same one the KDE module
    uses). It lists the personal and system fonts, installs, removes,
    moves, enables and disables them; for the system folder it asks for
    the administrator password itself (KAuth). Font groups are kept in
    kfontinst's fontgroups.xml.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class QDBusMessage;

class LookFonts : public QObject
{
    Q_OBJECT
    // [{name, system, styles: [{value, name, weight, italic, scalable,
    // enabled, files, foundry}], enabled: 0 none / 1 some / 2 all}]
    Q_PROPERTY(QVariantList fonts READ fonts NOTIFY fontsChanged)
    // waiting for the font list
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    // number of changes sent and not answered yet
    Q_PROPERTY(int pending READ pending NOTIFY pendingChanged)
    // tests: record the changes in lastCall instead of sending them
    Q_PROPERTY(bool dryRun MEMBER m_dryRun NOTIFY dryRunChanged)
    Q_PROPERTY(QVariantList lastCall READ lastCall NOTIFY pendingChanged)

public:
    explicit LookFonts(QObject *parent = nullptr);

    // ---- font strings of kdeglobals -----------------------------------
    // {family, size, style, weight, italic}
    Q_INVOKABLE QVariantMap fontInfo(const QString &text) const;
    // the font string for a family, point size and style name
    Q_INVOKABLE QString fontString(const QString &family, double size, const QString &style) const;
    // the style names of a family ("Regular", "Bold Italic" …)
    Q_INVOKABLE QStringList styles(const QString &family) const;

    // ---- rendering (fonts.conf) ---------------------------------------
    // {antialias: "" / "true" / "false", subPixel: "" / "none" / "rgb" …,
    //  hintStyle: "" / "hintnone" …, exclude: bool, excludeFrom, excludeTo}
    // ("" = not set, the system's default)
    Q_INVOKABLE QVariantMap rendering() const;
    // changes the given keys (same names as rendering())
    Q_INVOKABLE void setRendering(const QVariantMap &changes);
    Q_INVOKABLE QString fontsConfPath() const;

    // ---- installed fonts (org.kde.fontinst) ---------------------------
    QVariantList fonts() const { return m_fonts; }
    bool loading() const { return m_loading; }
    int pending() const { return m_pending; }
    QVariantList lastCall() const { return m_lastCall; }

    Q_INVOKABLE void reload();
    // font files into the personal folder or (password) the system's
    Q_INVOKABLE void install(const QStringList &files, bool system);
    // one style of a family; style -1 = every style of it
    Q_INVOKABLE void remove(const QString &family, int style, bool system);
    Q_INVOKABLE void setEnabled(const QString &family, int style, bool system, bool on);
    Q_INVOKABLE void move(const QString &family, int style, bool toSystem);
    // a font file loaded into this program only, so a font that is not
    // installed or disabled can be previewed: its family name, or ""
    Q_INVOKABLE QString previewFamily(const QString &file);

    // ---- forced font DPI (Xft.dpi of X11 apps) --------------------------
    // the Xft.dpi the X server hands out now (xrdb -query), 0 = none/unknown
    Q_INVOKABLE int xftDpi() const;
    // dpi > 0: "Xft.dpi: dpi" is merged into the X resources (xrdb
    // -quiet -merge -nocpp); 0: Xft.dpi is removed (xrdb -remove) and
    // Plasma's own value (from kwinrc [Xwayland] Scale) is set again by
    // plasma-setup-xwayland, as KDE's font module runs it after saving
    // Also writes (dpi > 0) or removes the hidden autostart entry that
    // merges the value again at every sign-in (dpiAutostartPath).
    Q_INVOKABLE void applyXftDpi(int dpi);
    Q_INVOKABLE QString dpiAutostartPath() const;

    // ---- duplicates, export, sample sheet ------------------------------
    // fonts (family + style) that come in more than one file (fc-list):
    // [{family, style, files: [{path, personal}]}]
    Q_INVOKABLE QVariantList duplicates() const;
    // a personal font file to the trash (never one outside the home)
    Q_INVOKABLE bool trashFontFile(const QString &path);
    // packs font files into a .tar.gz; "" or the error
    Q_INVOKABLE QString exportFonts(const QStringList &files, const QString &target);
    // a PDF with a sample of each family (to print): [{family, styles:
    // [{name, weight, italic}]}]; "" or the error
    Q_INVOKABLE QString sampleSheet(const QVariantList &families, const QString &text, const QString &target);
    // the same sheet straight to a printer (the print dialog first);
    // "" printed, "cancelled", or the error
    Q_INVOKABLE QString printSamples(const QVariantList &families, const QString &text);

    // ---- groups (fontgroups.xml of kfontinst) -------------------------
    // [{name, families: [..]}]
    Q_INVOKABLE QVariantList groups() const;
    Q_INVOKABLE void saveGroups(const QVariantList &groups);
    Q_INVOKABLE QString groupsPath() const;

Q_SIGNALS:
    void fontsChanged();
    void loadingChanged();
    void pendingChanged();
    void dryRunChanged();
    // a change is done: status 0 = fine, message for the user otherwise
    void finished(int status, const QString &message);

private Q_SLOTS:
    void onFontList(const QDBusMessage &msg);
    void onStatus(const QDBusMessage &msg);
    void onChanged();

private:
    void send(const QString &method, const QVariantList &args);
    QVariantMap styleOf(const QString &family, int style, bool system) const;

    QVariantList m_fonts;
    bool m_loading = false;
    int m_pending = 0;
    bool m_dryRun = false;
    QVariantList m_lastCall;
    QHash<QString, QString> m_previews;   // file → family loaded for previews
};
