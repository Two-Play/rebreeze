/*
    The password of an encrypted backup, kept in the Secret Service
    (org.freedesktop.secrets: KWallet in Plasma, GNOME Keyring elsewhere)
    under service=rebreeze-backup, repository=<id>. Read and written with
    secret-tool (libsecret); restic reads it itself through
    --password-command, so the password never lands in a file or in the
    app's settings.

    The tests put a fake secret-tool first in PATH (a folder of files in
    the test's scratch folder).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>

namespace Secrets
{
bool available();
bool store(const QString &id, const QString &password, QString *error = nullptr);
bool has(const QString &id);
bool clear(const QString &id);
// the command restic runs to read the password
QString lookupCommand(const QString &id);
}
