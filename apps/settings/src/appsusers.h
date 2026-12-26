/*
    User accounts as KDE's "Users" module handles them: through
    AccountsService on the system bus (org.freedesktop.Accounts) for the
    list of users, names, picture, account type, password (hashed here
    with crypt(), SHA-512, like the KDE module), adding and deleting, and
    fprintd (net.reactivated.Fprint) for the fingerprints of the user who
    is logged in. Changes may ask for a password (polkit); they run
    without blocking and `revision` bumps when they are done.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class AppsUsers : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    // the last error of a change, "" when it worked
    Q_PROPERTY(QString error READ error NOTIFY changed)
    // fingerprint reader: "" when there is none
    Q_PROPERTY(QString fingerprintDevice READ fingerprintDevice CONSTANT)
    // enrolling: the steps done and needed, the last message
    Q_PROPERTY(bool enrolling READ enrolling NOTIFY enrollChanged)
    Q_PROPERTY(int enrollStage READ enrollStage NOTIFY enrollChanged)
    Q_PROPERTY(int enrollStages READ enrollStages NOTIFY enrollChanged)
    Q_PROPERTY(QString enrollStatus READ enrollStatus NOTIFY enrollChanged)
public:
    explicit AppsUsers(QObject *parent = nullptr);

    int revision() const { return m_revision; }
    QString error() const { return m_error; }

    // [{path, uid, name, realName, email, icon, admin, current, loggedIn,
    //   locked, automaticLogin}], the current user first
    Q_INVOKABLE QVariantList users() const;
    Q_INVOKABLE void setRealName(const QString &path, const QString &name);
    Q_INVOKABLE void setUserName(const QString &path, const QString &name);
    Q_INVOKABLE void setEmail(const QString &path, const QString &email);
    Q_INVOKABLE void setAdmin(const QString &path, bool admin);
    Q_INVOKABLE void setIcon(const QString &path, const QString &file);
    Q_INVOKABLE void setPassword(const QString &path, const QString &password);
    // a new user; the password is set when the account exists
    Q_INVOKABLE void createUser(const QString &name, const QString &realName, bool admin, const QString &password);
    Q_INVOKABLE void deleteUser(qlonglong uid, bool removeFiles);
    // a user name from a real name ("Jane Doe" → "janedoe") and whether a
    // user name is valid and free
    Q_INVOKABLE QString suggestName(const QString &realName) const;
    Q_INVOKABLE bool nameValid(const QString &name) const;

    // pictures that come with Plasma
    Q_INVOKABLE QStringList avatars() const;
    // a round picture with initials on a colour, as a file to use
    Q_INVOKABLE QString initialsPicture(const QString &name, const QString &color) const;

    QString fingerprintDevice() const { return m_device; }
    // enrolled fingers of a user ("right-index-finger", …)
    Q_INVOKABLE QStringList fingers(const QString &user) const;
    Q_INVOKABLE void enroll(const QString &user, const QString &finger);
    Q_INVOKABLE void stopEnrolling();
    Q_INVOKABLE void deleteFinger(const QString &user, const QString &finger);
    bool enrolling() const { return m_enrolling; }
    int enrollStage() const { return m_stage; }
    int enrollStages() const { return m_stages; }
    QString enrollStatus() const { return m_status; }

Q_SIGNALS:
    void changed();
    // the password of an account was changed (after polkit agreed)
    void passwordSet(const QString &path);
    void enrollChanged();
    // the answer of deleteUser (after polkit and AccountsService): ok, or why not
    void userDeleteFinished(qlonglong uid, bool ok, const QString &error);

private Q_SLOTS:
    void onEnrollStatus(const QString &result, bool done);

private:
    void callUser(const QString &path, const QString &method, const QVariantList &args);
    void finish(const QString &error);
    int m_revision = 0;
    mutable QStringList m_names;   // user names of the last users() call (for nameValid)
    mutable bool m_namesKnown = false;
    QString m_error;
    QString m_device;
    bool m_enrolling = false;
    int m_stage = 0;
    int m_stages = 0;
    QString m_status;
};
