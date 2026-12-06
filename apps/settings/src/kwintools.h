/*
    Helpers for the window manager pages (window behaviour, screen edges,
    multitasking, window rules, window scripts): facts about installed KWin
    packages (task switcher layouts, scripts, effects with screen edges),
    the options of a script from its config/main.xml with the labels of its
    config.ui, installing and removing scripts, the window rules file as a
    whole and asking KWin for the properties of a window the user clicks.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariant>

class KWinTools : public QObject
{
    Q_OBJECT
public:
    explicit KWinTools(QObject *parent = nullptr);

    // task switcher layouts: [{value: id, text: name, path}]
    Q_INVOKABLE QVariantList tabboxLayouts() const;
    // effects that animate switching desktops: [{id, name, byDefault}]
    Q_INVOKABLE QVariantList desktopAnimations() const;
    // scripts and script effects that can react to a screen edge:
    // [{id, name, kind ("script" or "effect"), byDefault}]
    Q_INVOKABLE QVariantList edgePackages() const;
    // installed KWin scripts: [{id, name, description, icon, byDefault,
    //   user (installed by the user, can be removed), hasConfig, version,
    //   authors, website, license}]
    Q_INVOKABLE QVariantList scripts() const;
    // the options of a script: [{key, type ("Bool", "Int", "UInt", "Double",
    //   "String", "StringList", "Color", "Enum"), def, min, max, label,
    //   hint, choices: [{value, text}]}]
    Q_INVOKABLE QVariantList scriptOptions(const QString &id) const;
    // the same for an effect written as script package (kwin/effects/<id>)
    Q_INVOKABLE QVariantList effectOptions(const QString &id) const;
    // installs a .kwinscript file (a path or file:// URL); "" when it
    // worked, otherwise the error
    Q_INVOKABLE QString installScript(const QString &file);
    // removes a script the user installed; "" or the error
    Q_INVOKABLE QString removeScript(const QString &id);

    // the rules of kwinrulesrc: {order: [ids], rules: {id: {key: text}}}
    Q_INVOKABLE QVariantMap readRules() const;
    // writes all rules in one go (KWin re-reads the file when it changes,
    // so it must never see half a change): order of ids and their keys
    Q_INVOKABLE void writeRules(const QStringList &order, const QVariantMap &rules);
    // rules of an exported file (KDE's format, any group is a rule):
    // [{key: text}]
    Q_INVOKABLE QVariantList readRulesFile(const QString &file) const;
    // exports rules to a file in KDE's format; false on failure
    Q_INVOKABLE bool writeRulesFile(const QString &file, const QVariantList &rules) const;

    // asks KWin to let the user click a window and answers with
    // windowInfo(properties) or windowError(message)
    Q_INVOKABLE void queryWindow();

private:
    QVariantList packageOptions(const QString &dir) const;

Q_SIGNALS:
    void windowInfo(const QVariantMap &info);
    void windowError(const QString &message);
};
