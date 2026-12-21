/*
 * xios-core-policy.h: which programs run on which kind of CPU core, from the policy file
 * $PREFIX/etc/xios/core-policy (format in that file). Shared by ioscd, which applies a class
 * when it starts a program or session, and xios-core-policyd, which applies "background" to
 * matching processes however they were started.
 *
 * The two classes, measured on the M1 (docs/ios-wiki/cpu-cores.md):
 *   efficient   a utility QoS clamp: efficiency cores at their full 2.06 GHz instead of the
 *               performance cores' 3.2 GHz. Only settable when a program starts (the kernel
 *               refuses it on a running process), and inherited by everything it starts.
 *   background  Darwin background: efficiency cores at about 0.62 GHz, disk and network
 *               throttled. Settable on a running process (setpriority), inherited by the
 *               children it starts afterwards.
 * Everything else keeps what it would have had (performance cores for desktop sessions,
 * since ioscd is a submitted job with an interactive energy mode).
 */
#ifndef XIOS_CORE_POLICY_H
#define XIOS_CORE_POLICY_H

#include <ctype.h>
#include <errno.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>

enum { XIOS_CORE_DEFAULT = 0, XIOS_CORE_EFFICIENT = 1, XIOS_CORE_BACKGROUND = 2 };

/* Exported by libsystem_kernel, declared only in Apple's private spawn headers. */
extern int posix_spawnattr_set_qos_clamp_np(posix_spawnattr_t *attr, uint64_t qos_clamp);
#define XIOS_SPAWN_PROC_CLAMP_UTILITY 1
#ifndef PRIO_DARWIN_PROCESS
#define PRIO_DARWIN_PROCESS 4
#endif
#ifndef PRIO_DARWIN_BG
#define PRIO_DARWIN_BG 0x1000
#endif

/* Calls fn(match, class, ctx) for each entry of the policy file, in file order, until fn
 * returns nonzero. Returns 0, or -1 when the file can't be read (no file: no policy). */
static __attribute__((unused)) int xios_core_policy_each(const char *file, int (*fn)(const char *match, int cls, void *ctx), void *ctx)
{
    FILE *f = fopen(file, "r");
    if (!f)
        return -1;
    char line[512];
    while (fgets(line, sizeof line, f)) {
        char *hash = strchr(line, '#');
        if (hash)
            *hash = 0;
        char match[256], cls[32];
        if (sscanf(line, "%255s %31s", match, cls) != 2)
            continue;
        int c = !strcmp(cls, "efficient") ? XIOS_CORE_EFFICIENT
              : !strcmp(cls, "background") ? XIOS_CORE_BACKGROUND : -1;
        if (c < 0)
            continue;
        if (fn(match, c, ctx))
            break;
    }
    fclose(f);
    return 0;
}

struct xios_core_lookup {
    const char *const *keys;
    int found;
};

static __attribute__((unused)) int xios_core_lookup_one(const char *match, int cls, void *ctx)
{
    struct xios_core_lookup *l = ctx;
    for (size_t i = 0; l->keys[i]; i++)
        if (*l->keys[i] && !strcmp(match, l->keys[i])) {
            l->found = cls;
            return 1;
        }
    return 0;
}

/* The class of the first entry naming any of keys (a NULL-terminated list). */
static __attribute__((unused)) int xios_core_policy_class(const char *file, const char *const keys[])
{
    struct xios_core_lookup l = { keys, XIOS_CORE_DEFAULT };
    xios_core_policy_each(file, xios_core_lookup_one, &l);
    return l.found;
}

/* The file name part of a path. */
static __attribute__((unused)) const char *xios_core_basename(const char *path)
{
    const char *s = path ? strrchr(path, '/') : NULL;
    return s ? s + 1 : (path ? path : "");
}

/* In a forked child, just before it execs: puts the child itself in background. */
static __attribute__((unused)) void xios_core_background_self(void)
{
    if (setpriority(PRIO_DARWIN_PROCESS, 0, PRIO_DARWIN_BG) != 0)
        fprintf(stderr, "xios-core-policy: background: %s\n", strerror(errno));
}

/* In a forked child, instead of its exec: replaces the process with exe (a Mach-O, not a
 * script) under a utility QoS clamp. Returns only when that fails; the caller then execs
 * unclamped, so a policy can never stop a program from starting. */
static __attribute__((unused)) void xios_core_exec_efficient(const char *exe, char *const argv[], char *const envp[])
{
    posix_spawnattr_t attr;
    if (posix_spawnattr_init(&attr) != 0)
        return;
    int r = posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETEXEC);
    if (!r)
        r = posix_spawnattr_set_qos_clamp_np(&attr, XIOS_SPAWN_PROC_CLAMP_UTILITY);
    if (!r)
        r = posix_spawn(NULL, exe, NULL, &attr, argv, envp);
    posix_spawnattr_destroy(&attr);
    fprintf(stderr, "xios-core-policy: efficient exec of %s failed: %s\n", exe, strerror(r));
}

#endif
