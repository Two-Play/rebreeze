/*
    The editor's settings (rebreeze-editorrc): font, tabs and indentation,
    wrapping, what is shown, the session, the title bar and the side panel.
    Also the list of recent files and the fixed-width fonts to choose from.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KSharedConfig>

#include <QObject>
#include <QTimer>
#include <QVariant>

class QWindow;

class Config : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY changed)
    Q_PROPERTY(QVariantList fonts READ fonts CONSTANT)
    Q_PROPERTY(qreal fontSize READ fontSize WRITE setFontSize NOTIFY changed)
    // percent, for all tabs (Ctrl+wheel, Ctrl+Plus/Minus)
    Q_PROPERTY(int zoom READ zoom WRITE setZoom NOTIFY changed)
    Q_PROPERTY(int tabWidth READ tabWidth WRITE setTabWidth NOTIFY changed)
    Q_PROPERTY(bool insertSpaces READ insertSpaces WRITE setInsertSpaces NOTIFY changed)
    Q_PROPERTY(bool autoIndent READ autoIndent WRITE setAutoIndent NOTIFY changed)
    Q_PROPERTY(bool wordWrap READ wordWrap WRITE setWordWrap NOTIFY changed)
    Q_PROPERTY(bool showWhitespace READ showWhitespace WRITE setShowWhitespace NOTIFY changed)
    Q_PROPERTY(bool showLineEndings READ showLineEndings WRITE setShowLineEndings NOTIFY changed)
    Q_PROPERTY(bool showLineNumbers READ showLineNumbers WRITE setShowLineNumbers NOTIFY changed)
    Q_PROPERTY(bool highlightCurrentLine READ highlightCurrentLine WRITE setHighlightCurrentLine NOTIFY changed)
    Q_PROPERTY(bool folding READ folding WRITE setFolding NOTIFY changed)
    // open the tabs of last time again, unsaved ones included
    Q_PROPERTY(bool restoreSession READ restoreSession WRITE setRestoreSession NOTIFY changed)
    // the app draws its own title bar (tabs in it), like Files and Terminal
    Q_PROPERTY(bool ownTitleBar READ ownTitleBar WRITE setOwnTitleBar NOTIFY changed)
    Q_PROPERTY(bool sidePanel READ sidePanel WRITE setSidePanel NOTIFY changed)
    Q_PROPERTY(int sidePanelWidth READ sidePanelWidth WRITE setSidePanelWidth NOTIFY changed)
    // the folder shown as workspace in the side panel
    Q_PROPERTY(QString workspace READ workspace WRITE setWorkspace NOTIFY changed)
    // files larger than this (MB) are shown without highlighting
    Q_PROPERTY(int highlightLimit READ highlightLimit WRITE setHighlightLimit NOTIFY changed)
    // the encoding of new documents
    Q_PROPERTY(QString newEncoding READ newEncoding WRITE setNewEncoding NOTIFY changed)
    Q_PROPERTY(QString newLineEnding READ newLineEnding WRITE setNewLineEnding NOTIFY changed)
    Q_PROPERTY(QStringList recentFiles READ recentFiles NOTIFY recentChanged)

public:
    explicit Config(QObject *parent = nullptr);
    ~Config() override;

    QString fontFamily() const;
    void setFontFamily(const QString &v);
    QVariantList fonts() const;
    qreal fontSize() const;
    void setFontSize(qreal v);
    int zoom() const;
    void setZoom(int v);
    int tabWidth() const;
    void setTabWidth(int v);
    bool insertSpaces() const;
    void setInsertSpaces(bool v);
    bool autoIndent() const;
    void setAutoIndent(bool v);
    bool wordWrap() const;
    void setWordWrap(bool v);
    bool showWhitespace() const;
    void setShowWhitespace(bool v);
    bool showLineEndings() const;
    void setShowLineEndings(bool v);
    bool showLineNumbers() const;
    void setShowLineNumbers(bool v);
    bool highlightCurrentLine() const;
    void setHighlightCurrentLine(bool v);
    bool folding() const;
    void setFolding(bool v);
    bool restoreSession() const;
    void setRestoreSession(bool v);
    bool ownTitleBar() const;
    void setOwnTitleBar(bool v);
    bool sidePanel() const;
    void setSidePanel(bool v);
    int sidePanelWidth() const;
    void setSidePanelWidth(int v);
    QString workspace() const;
    void setWorkspace(const QString &v);
    int highlightLimit() const;
    void setHighlightLimit(int v);
    QString newEncoding() const;
    void setNewEncoding(const QString &v);
    QString newLineEnding() const;
    void setNewLineEnding(const QString &v);
    QStringList recentFiles() const;

    Q_INVOKABLE void addRecentFile(const QString &path);
    Q_INVOKABLE void clearRecentFiles();
    Q_INVOKABLE void resetFontSize();
    // drops the platform window, so it is made anew with the other frame
    Q_INVOKABLE void releaseWindow(QWindow *window);

Q_SIGNALS:
    void changed();
    void recentChanged();

private:
    template<typename T>
    T read(const char *key, const T &def) const;
    template<typename T>
    void write(const char *key, const T &value);

    KSharedConfigPtr m_config;
    mutable QVariantList m_fonts;
    // writing to the disk waits until the settings stand still (a slider moves them often)
    QTimer m_syncTimer;
};
