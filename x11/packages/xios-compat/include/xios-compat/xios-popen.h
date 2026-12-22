/* xios-popen.h: popen() and pclose() that run the jailbreak's shell.
 *
 * Part of xios-compat (x11/packages/xios-compat). libSystem's popen() spawns /bin/sh by path,
 * which rootless and roothide jailbreaks don't have: it returns a stream that is at EOF, so the
 * program sees a command without output and no error. libiosexec wraps system() but not popen().
 *
 * The functions are in libxios-compat.1.dylib, which the header links by itself
 * (xios-compat-lib.h), with the library's shell (XIOS_SHELL_PATH, xios-shell.h, fixed when the
 * library is built). Procursus builds (build_base's <stdio.h>) and clang-21 on the device (its
 * SDK header wrappers) include it from <stdio.h>, so no package includes it itself any more;
 * doing so is harmless. One list of open streams for the whole process: a stream may be opened
 * and closed in different libraries. pclose() of a stream not from here goes to libSystem's.
 * Not in the umbrella xios-compat.h.
 *
 * Passes through to libc off iOS, and with XIOS_COMPAT_NATIVE_POPEN.
 *
 * Differences from libSystem's: if the shell can't be started popen() returns NULL with errno
 * set; the caller's end is close-on-exec; "e" is accepted in the mode, "r+" is not (EINVAL). */
#ifndef XIOS_COMPAT_POPEN_H
#define XIOS_COMPAT_POPEN_H

#include <stdio.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_POPEN)
#include <TargetConditionals.h>
#endif
#if defined(__APPLE__) && TARGET_OS_IPHONE && !defined(XIOS_COMPAT_NATIVE_POPEN)

#include "xios-compat-lib.h"

/* Only in src/popen.c: <stdio.h> includes this header in the library's other sources too. */
#if defined(XIOS_COMPAT_BUILDING) && defined(XIOS_COMPAT_BUILDING_POPEN)
/* ---- the library (libxios-compat.dylib) ---- */

#include "xios-shell.h"
#include <crt_externs.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

struct xios_popen_entry {
    struct xios_popen_entry *next;
    FILE *fp;
    pid_t pid;
};

static struct xios_popen_entry *xios_popen_list = NULL;
static pthread_mutex_t xios_popen_lock = PTHREAD_MUTEX_INITIALIZER;

XIOS_COMPAT_API FILE *xios_popen(const char *command, const char *mode)
{
    posix_spawn_file_actions_t actions;
    struct xios_popen_entry *entry;
    const char *argv[4];
    const char *shell = XIOS_SHELL_PATH;
    const char *m;
    int fds[2], reading, mine, theirs, target, err;

    if (command == NULL || mode == NULL || (*mode != 'r' && *mode != 'w')) {
        errno = EINVAL;
        return NULL;
    }
    for (m = mode + 1; *m; m++)
        if (*m != 'e') {
            errno = EINVAL;
            return NULL;
        }
    reading = *mode == 'r';
    target = reading ? STDOUT_FILENO : STDIN_FILENO;

    entry = (struct xios_popen_entry *)malloc(sizeof *entry);
    if (entry == NULL)
        return NULL;
    if (pipe(fds) == -1) {
        err = errno;
        free(entry);
        errno = err;
        return NULL;
    }
    mine = reading ? fds[0] : fds[1];
    theirs = reading ? fds[1] : fds[0];
    /* Also keeps it out of commands started later, as POSIX asks of popen(). */
    entry->fp = fcntl(mine, F_SETFD, FD_CLOEXEC) == -1 ? NULL : fdopen(mine, reading ? "r" : "w");
    if (entry->fp == NULL) {
        err = errno;
        close(mine);
        goto fail;
    }

    err = posix_spawn_file_actions_init(&actions);
    if (err == 0) {
        /* If the program runs with stdin or stdout closed, pipe() may hand out those numbers:
         * close our end first, then move theirs unless it is already in place. */
        err = posix_spawn_file_actions_addclose(&actions, mine);
        if (err == 0 && theirs != target) {
            err = posix_spawn_file_actions_adddup2(&actions, theirs, target);
            if (err == 0)
                err = posix_spawn_file_actions_addclose(&actions, theirs);
        }
        if (err == 0) {
            argv[0] = "sh";
            argv[1] = "-c";
            argv[2] = command;
            argv[3] = NULL;
            err = posix_spawn(&entry->pid, shell, &actions, NULL, (char *const *)argv,
                              *_NSGetEnviron());
        }
        posix_spawn_file_actions_destroy(&actions);
    }
    if (err != 0) {
        fclose(entry->fp);
        goto fail;
    }
    close(theirs);

    pthread_mutex_lock(&xios_popen_lock);
    entry->next = xios_popen_list;
    xios_popen_list = entry;
    pthread_mutex_unlock(&xios_popen_lock);
    return entry->fp;

fail:
    close(theirs);
    free(entry);
    errno = err;
    return NULL;
}

XIOS_COMPAT_API int xios_pclose(FILE *fp)
{
    struct xios_popen_entry **link, *entry;
    pid_t pid, r;
    int status;

    pthread_mutex_lock(&xios_popen_lock);
    for (link = &xios_popen_list; *link != NULL && (*link)->fp != fp; link = &(*link)->next)
        ;
    entry = *link;
    if (entry != NULL)
        *link = entry->next;
    pthread_mutex_unlock(&xios_popen_lock);
    if (entry == NULL)          /* not ours: libSystem's popen(), or no popen() stream (-1) */
        return pclose(fp);
    pid = entry->pid;
    free(entry);
    fclose(fp);
    do
        r = waitpid(pid, &status, 0);
    while (r == -1 && errno == EINTR);
    return r == -1 ? -1 : status;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API FILE *xios_popen(const char *command, const char *mode);
XIOS_COMPAT_API int xios_pclose(FILE *fp);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING_POPEN */

#undef popen
#undef pclose
#define popen xios_popen
#define pclose xios_pclose

#endif /* __APPLE__ && iOS */
#endif /* XIOS_COMPAT_POPEN_H */
