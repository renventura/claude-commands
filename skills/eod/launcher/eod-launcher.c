/*
 * eod-launcher: start ~/.local/bin/claude with this program's arguments,
 * wait for it, and exit with its status.
 *
 * Why it exists: macOS attributes a launchd job's folder access (Desktop,
 * Documents) to the program the job starts. If that is claude, every Claude
 * Code update (a new binary at a new path) is a new app to macOS, so the
 * scheduled /eod raises an access dialog after each update. This launcher
 * lives at a fixed path and only changes when rebuilt, so one grant lasts.
 * It must spawn and wait, not exec: exec would hand the process to claude.
 *
 * Usage (launchd ProgramArguments): eod-launcher -p /eod
 */
#include <errno.h>
#include <limits.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>

extern char **environ;

int main(int argc, char *argv[]) {
    const char *home = getenv("HOME");
    if (home == NULL || home[0] == '\0') {
        fprintf(stderr, "eod-launcher: HOME is not set\n");
        return 1;
    }

    char claude[PATH_MAX];
    if (snprintf(claude, sizeof claude, "%s/.local/bin/claude", home) >= (int)sizeof claude) {
        fprintf(stderr, "eod-launcher: HOME is too long\n");
        return 1;
    }

    /* claude's argv: its own path, then every argument given to the launcher. */
    (void)argc;
    argv[0] = claude;

    pid_t pid;
    int err = posix_spawn(&pid, claude, NULL, NULL, argv, environ);
    if (err != 0) {
        fprintf(stderr, "eod-launcher: cannot start %s: %s\n", claude, strerror(err));
        return 127;
    }

    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            perror("eod-launcher: waitpid");
            return 1;
        }
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    return 128 + WTERMSIG(status);
}
