/*
    For tests/run.sh only: the passwd entry of the user running the app is
    replaced by a test user ("test", home $HOME, login shell
    $REBREEZE_TEST_LOGIN_SHELL, empty if unset), so the default shell can be
    tried without touching or showing the real user. Loaded with LD_PRELOAD.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pwd.h>
#include <stdlib.h>
#include <unistd.h>

static void fake(struct passwd *p)
{
    const char *home = getenv("HOME");
    const char *shell = getenv("REBREEZE_TEST_LOGIN_SHELL");
    p->pw_name = (char *)"test";
    p->pw_gecos = (char *)"Test";
    if (home) p->pw_dir = (char *)home;
    p->pw_shell = (char *)(shell ? shell : "");
}

struct passwd *getpwuid(uid_t uid)
{
    static struct passwd *(*real)(uid_t);
    static struct passwd copy;
    if (!real) real = (struct passwd * (*)(uid_t)) dlsym(RTLD_NEXT, "getpwuid");
    struct passwd *p = real(uid);
    if (!p || uid != getuid()) return p;
    copy = *p;
    fake(&copy);
    return &copy;
}

int getpwuid_r(uid_t uid, struct passwd *pwd, char *buf, size_t len, struct passwd **result)
{
    static int (*real)(uid_t, struct passwd *, char *, size_t, struct passwd **);
    if (!real) real = (int (*)(uid_t, struct passwd *, char *, size_t, struct passwd **))dlsym(RTLD_NEXT, "getpwuid_r");
    const int r = real(uid, pwd, buf, len, result);
    if (r == 0 && *result && uid == getuid()) fake(pwd);
    return r;
}
