/*
    Test switches, only in a test build.

    The window tests drive the apps through environment variables
    (REBREEZE_<APP>_TEST loads a test QML file and offers TestTools,
    REBREEZE_TASKMANAGER_ELEVATE replaces the elevation helper, …). An
    installed program must not honour them: anyone who can set a variable
    could make it load any QML or redirect a privileged helper. So they
    exist only in a build configured with -DREBREEZE_TEST_HOOKS=ON
    (tools/build.sh: rebreeze_test_build_dir, ~/.cache/rebreeze/<app>-test-build),
    which defines REBREEZE_TEST_HOOKS for the compiler.

      TEST_ENV("REBREEZE_X_TEST")   the variable in a test build; an empty
                                    QString otherwise. A macro, so the name
                                    is not even in a normal binary.
      TestHooks::enabled            true in a test build
      TestHooks::answer(argc, argv) "<program> --has-test-hooks" exits 0 in
                                    a test build and 1 otherwise; tests/run.sh
                                    asks before it starts a test.

    Larger test-only code (TestTools, made-up services) goes inside
    #ifdef REBREEZE_TEST_HOOKS.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>
#include <QtGlobal>

#include <cstring>

#ifdef REBREEZE_TEST_HOOKS
#define TEST_ENV(name) qEnvironmentVariable(name)
#else
#define TEST_ENV(name) QString()
#endif

namespace TestHooks
{
#ifdef REBREEZE_TEST_HOOKS
inline constexpr bool enabled = true;
#else
inline constexpr bool enabled = false;
#endif

// call first thing in main(): if (const int r = TestHooks::answer(argc, argv); r >= 0) return r;
inline int answer(int argc, char **argv)
{
    if (argc == 2 && std::strcmp(argv[1], "--has-test-hooks") == 0) return enabled ? 0 : 1;
    return -1;
}
}
