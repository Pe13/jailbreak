/* xios-cache-cleaner: the cache policy iOS gives app containers, for the jailbreak prefix.
 *
 * iOS's CacheDelete (deleted and its plugins) only knows app containers and its own paths under
 * /private/var. The rootless prefix is on the Preboot volume, so nothing purges our caches,
 * although both volumes share the same free space. Run hourly by launchd, this does two things:
 *
 *  1. Free space below the limit (--below-mb, default 5120): empty .cache and Library/Caches of
 *     mobile and root, and apt's downloaded packages. A cache that looks in use is skipped.
 *  2. Always: remove the cache of an app that was installed and has been gone for a week. An app
 *     is "installed" when a program or .desktop file has the cache's name. A cache that never
 *     matched one (clang, pip, fontconfig) is not touched by this rule.
 *
 * Nothing is removed by age: the volume is mounted noatime, so a cache file read every day looks
 * as old as the day it was written.
 *
 * --dry-run prints what would go. --root DIR works on another prefix (tests). */
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <limits.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/mount.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#ifndef PREFIX
#error "PREFIX must be the jailbreak prefix"
#endif

#define RECENT_SECS (10 * 60)

static const char *g_root = PREFIX;
static bool g_dry;
static long long g_grace = 7 * 24 * 3600;
static time_t g_now;

static void say(const char *fmt, ...) {
    char ts[32];
    strftime(ts, sizeof ts, "%Y-%m-%d %H:%M:%S", localtime(&g_now));
    printf("%s %s", ts, g_dry ? "[dry run] " : "");
    va_list ap;
    va_start(ap, fmt);
    vprintf(fmt, ap);
    va_end(ap);
    putchar('\n');
}

/* ---- string lists ---- */
struct list { char **v; size_t n, cap; };

static void add(struct list *l, const char *s) {
    if (l->n == l->cap) {
        l->cap = l->cap ? l->cap * 2 : 256;
        l->v = realloc(l->v, l->cap * sizeof *l->v);
        if (!l->v) abort();
    }
    if (!(l->v[l->n++] = strdup(s))) abort();
}

static bool has(const struct list *l, const char *s) {
    for (size_t i = 0; i < l->n; i++)
        if (!strcasecmp(l->v[i], s)) return true;
    return false;
}

/* "org.kde.konsole" is also "konsole". */
static bool has_app(const struct list *l, const char *name) {
    const char *dot = strrchr(name, '.');
    return has(l, name) || (dot && dot[1] && has(l, dot + 1));
}

/* ---- running processes ---- */
static struct list g_procs, g_open;

static void scan_processes(void) {
    int cap = proc_listallpids(NULL, 0) + 64;
    pid_t *pids = calloc((size_t)cap, sizeof *pids);
    if (!pids) abort();
    int n = proc_listallpids(pids, cap * (int)sizeof *pids);
    for (int i = 0; i < n; i++) {
        char path[PROC_PIDPATHINFO_MAXSIZE];
        if (pids[i] <= 0 || pids[i] == getpid()) continue;
        if (proc_pidpath(pids[i], path, sizeof path) > 0) {
            const char *b = strrchr(path, '/');
            add(&g_procs, b ? b + 1 : path);
        }
        int sz = proc_pidinfo(pids[i], PROC_PIDLISTFDS, 0, NULL, 0);
        if (sz <= 0) continue;
        sz += 32 * (int)sizeof(struct proc_fdinfo);
        struct proc_fdinfo *fds = malloc((size_t)sz);
        if (!fds) abort();
        sz = proc_pidinfo(pids[i], PROC_PIDLISTFDS, 0, fds, sz);
        for (int k = 0; k < sz / (int)sizeof *fds; k++) {
            struct vnode_fdinfowithpath vi;
            if (fds[k].proc_fdtype != PROX_FDTYPE_VNODE) continue;
            if (proc_pidfdinfo(pids[i], fds[k].proc_fd, PROC_PIDFDVNODEPATHINFO, &vi, sizeof vi) == (int)sizeof vi &&
                vi.pvip.vip_path[0])
                add(&g_open, vi.pvip.vip_path);
        }
        free(fds);
    }
    free(pids);
}

static bool has_open_file(const char *path) {
    char real[PATH_MAX];
    if (!realpath(path, real)) return false;
    size_t len = strlen(real);
    for (size_t i = 0; i < g_open.n; i++)
        if (!strncmp(g_open.v[i], real, len) && (g_open.v[i][len] == '/' || !g_open.v[i][len])) return true;
    return false;
}

/* ---- trees. Everything is opened relative to its parent without following links, and never
 * leaves the volume. ---- */
static int open_dir(int at, const char *name) {
    return openat(at, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
}

static bool dots(const char *n) { return !strcmp(n, ".") || !strcmp(n, ".."); }

static void newest(int at, const char *name, time_t *max) {
    struct stat st;
    if (fstatat(at, name, &st, AT_SYMLINK_NOFOLLOW)) return;
    if (st.st_mtime > *max) *max = st.st_mtime;
    if (!S_ISDIR(st.st_mode)) return;
    int fd = open_dir(at, name);
    DIR *d = fd < 0 ? NULL : fdopendir(fd);
    if (!d) { if (fd >= 0) close(fd); return; }
    for (struct dirent *e; (e = readdir(d));)
        if (!dots(e->d_name)) newest(fd, e->d_name, max);
    closedir(d);
}

/* Bytes removed (or that would be). Failures are counted, not fatal. */
static long long remove_tree(int at, const char *name, dev_t dev, int *failed) {
    struct stat st;
    long long bytes = 0;
    if (fstatat(at, name, &st, AT_SYMLINK_NOFOLLOW)) return 0;
    if (st.st_dev != dev) { ++*failed; return 0; }
    if (S_ISDIR(st.st_mode)) {
        int fd = open_dir(at, name);
        DIR *d = fd < 0 ? NULL : fdopendir(fd);
        if (!d) { if (fd >= 0) close(fd); ++*failed; return 0; }
        /* Names first: removing entries while reading a directory can skip some. */
        struct list names = {0};
        for (struct dirent *e; (e = readdir(d));)
            if (!dots(e->d_name)) add(&names, e->d_name);
        for (size_t i = 0; i < names.n; i++) {
            bytes += remove_tree(fd, names.v[i], dev, failed);
            free(names.v[i]);
        }
        free(names.v);
        closedir(d);
        if (!g_dry && unlinkat(at, name, AT_REMOVEDIR)) ++*failed;
        return bytes;
    }
    if (st.st_nlink == 1) bytes = (long long)st.st_blocks * 512;
    if (!g_dry && unlinkat(at, name, 0)) { ++*failed; return 0; }
    return bytes;
}

/* ---- the caches ---- */
struct unit { char dir[PATH_MAX]; char name[NAME_MAX + 1]; };
static struct unit *g_units;
static size_t g_nunits;

static void add_units(const char *dir) {
    int fd = open_dir(AT_FDCWD, dir);
    DIR *d = fd < 0 ? NULL : fdopendir(fd);
    if (!d) { if (fd >= 0) close(fd); return; }
    for (struct dirent *e; (e = readdir(d));) {
        if (dots(e->d_name)) continue;
        if (!strcmp(e->d_name, "mozilla")) { /* a vendor folder: one cache per program in it */
            char sub[PATH_MAX];
            snprintf(sub, sizeof sub, "%s/%s", dir, e->d_name);
            add_units(sub);
            continue;
        }
        g_units = realloc(g_units, (g_nunits + 1) * sizeof *g_units);
        if (!g_units) abort();
        struct unit *u = &g_units[g_nunits++];
        snprintf(u->dir, sizeof u->dir, "%s", dir);
        snprintf(u->name, sizeof u->name, "%s", e->d_name);
    }
    closedir(d);
}

static const char *in_use(const struct unit *u) {
    char path[PATH_MAX];
    snprintf(path, sizeof path, "%s/%s", u->dir, u->name);
    if (has_app(&g_procs, u->name)) return "its program is running";
    if (has_open_file(path)) return "a program has it open";
    time_t t = 0;
    newest(AT_FDCWD, path, &t);
    if (g_now - t < RECENT_SECS) return "written in the last 10 minutes";
    return NULL;
}

static long long remove_unit(const struct unit *u, const char *why) {
    const char *busy = in_use(u);
    if (busy) {
        say("kept %s/%s: %s", u->dir, u->name, busy);
        return 0;
    }
    int at = open_dir(AT_FDCWD, u->dir);
    struct stat st;
    if (at < 0 || fstat(at, &st)) { if (at >= 0) close(at); return 0; }
    /* The folder's owner can rename things under us, so remove with its rights, not root's. */
    bool drop = geteuid() == 0 && st.st_uid != 0;
    if (drop && (setegid(st.st_gid) || seteuid(st.st_uid))) {
        say("kept %s/%s: cannot become uid %d: %s", u->dir, u->name, (int)st.st_uid, strerror(errno));
        close(at);
        if (seteuid(0) || setegid(0)) exit(1);
        return 0;
    }
    int failed = 0;
    long long bytes = remove_tree(at, u->name, st.st_dev, &failed);
    if (drop && (seteuid(0) || setegid(0))) exit(1);
    close(at);
    say("removed %s/%s: %.1f MB, %s", u->dir, u->name, bytes / 1048576.0, why);
    if (failed) say("  %d items in it could not be removed", failed);
    return bytes;
}

static bool package_manager_running(void) {
    return has(&g_procs, "dpkg") || has(&g_procs, "apt") || has(&g_procs, "apt-get") || has(&g_procs, "aptitude");
}

static long long clean_apt(void) {
    char dir[PATH_MAX], lock[PATH_MAX];
    snprintf(dir, sizeof dir, "%s/var/cache/apt/archives", g_root);
    snprintf(lock, sizeof lock, "%s/lock", dir);
    if (package_manager_running()) { say("kept %s: apt or dpkg is running", dir); return 0; }
    int at = open_dir(AT_FDCWD, dir);
    if (at < 0) return 0;
    /* apt's own lock: held while it downloads (Sileo uses libapt too). Ours ends at exit. */
    int lfd = open(lock, O_RDWR | O_CLOEXEC | O_NOFOLLOW);
    struct flock fl = { .l_type = F_WRLCK, .l_whence = SEEK_SET };
    if (lfd >= 0 && fcntl(lfd, F_SETLK, &fl)) {
        say("kept %s: locked by a package manager", dir);
        close(lfd);
        close(at);
        return 0;
    }
    struct stat st;
    struct list names = {0};
    int failed = 0;
    long long bytes = 0;
    DIR *d = fstat(at, &st) ? NULL : fdopendir(dup(at));
    if (d) {
        for (struct dirent *e; (e = readdir(d));) {
            size_t l = strlen(e->d_name);
            if (l > 4 && !strcmp(e->d_name + l - 4, ".deb")) add(&names, e->d_name);
        }
        closedir(d);
    }
    for (size_t i = 0; i < names.n; i++) bytes += remove_tree(at, names.v[i], st.st_dev, &failed);
    if (names.n) say("removed %zu downloaded packages in %s: %.1f MB", names.n, dir, bytes / 1048576.0);
    if (lfd >= 0) close(lfd);
    close(at);
    return bytes;
}

/* ---- caches of uninstalled apps ---- */
static struct list g_installed;

static void scan_installed(void) {
    static const char *const dirs[] = { "usr/bin", "usr/sbin", "usr/games", "usr/libexec", "usr/local/bin",
        "usr/local/libexec", "libexec", "bin", "Applications", "usr/share/applications" };
    for (size_t i = 0; i < sizeof dirs / sizeof *dirs; i++) {
        char p[PATH_MAX];
        snprintf(p, sizeof p, "%s/%s", g_root, dirs[i]);
        DIR *d = opendir(p);
        if (!d) continue;
        for (struct dirent *e; (e = readdir(d));) {
            char n[NAME_MAX + 1];
            if (dots(e->d_name)) continue;
            snprintf(n, sizeof n, "%s", e->d_name);
            char *ext = strrchr(n, '.');
            if (ext && (!strcmp(ext, ".desktop") || !strcmp(ext, ".app"))) *ext = 0;
            add(&g_installed, n);
            /* org.gnome.Epiphany.desktop also owns a cache called epiphany. */
            ext = strrchr(n, '.');
            if (ext && ext[1]) add(&g_installed, ext + 1);
        }
        closedir(d);
    }
}

/* State: "<missing since, 0 if installed>\t<path>", only for caches once seen with their app. */
static long long clean_uninstalled(void) {
    char state[PATH_MAX], tmp[PATH_MAX], dir[PATH_MAX];
    snprintf(dir, sizeof dir, "%s/var/lib/xios-cache-cleaner", g_root);
    snprintf(state, sizeof state, "%s/apps", dir);
    snprintf(tmp, sizeof tmp, "%s/apps.new", dir);
    if (package_manager_running()) return 0; /* an upgrade removes files for a moment */
    scan_installed();
    if (!g_installed.n) return 0;

    struct list paths = {0};
    long long *since = NULL;
    FILE *f = fopen(state, "r");
    if (f) {
        char line[PATH_MAX + 32];
        while (fgets(line, sizeof line, f)) {
            char *tab = strchr(line, '\t');
            if (!tab) continue;
            tab[strcspn(tab, "\n")] = 0;
            since = realloc(since, (paths.n + 1) * sizeof *since);
            if (!since) abort();
            since[paths.n] = atoll(line);
            add(&paths, tab + 1);
        }
        fclose(f);
    }

    FILE *out = NULL;
    if (!g_dry) {
        mkdir(dir, 0755);
        if (!(out = fopen(tmp, "w"))) { say("cannot write %s: %s", tmp, strerror(errno)); return 0; }
    }
    long long bytes = 0;
    for (size_t i = 0; i < g_nunits; i++) {
        const struct unit *u = &g_units[i];
        char path[PATH_MAX];
        if (strchr(u->name, '\n') || !strncmp(u->name, "com.apple.", 10)) continue;
        if (snprintf(path, sizeof path, "%s/%s", u->dir, u->name) >= (int)sizeof path) continue;
        bool known = false;
        long long gone = 0;
        for (size_t k = 0; k < paths.n; k++)
            if (!strcmp(paths.v[k], path)) { known = true; gone = since[k]; break; }
        if (has_app(&g_installed, u->name)) gone = 0;
        else if (!known) continue;
        else if (!gone) gone = g_now;
        else if (g_now - gone >= g_grace) {
            bytes += remove_unit(u, "its app was uninstalled");
            struct stat st;
            if (lstat(path, &st)) continue;
        }
        if (out) fprintf(out, "%lld\t%s\n", gone, path);
    }
    if (out) {
        bool bad = ferror(out);
        if (fclose(out) || bad || rename(tmp, state)) say("cannot save %s: %s", state, strerror(errno));
    }
    return bytes;
}

static long long free_bytes(void) {
    struct statfs fs;
    if (statfs(g_root, &fs)) { fprintf(stderr, "statfs %s: %s\n", g_root, strerror(errno)); exit(1); }
    return (long long)fs.f_bavail * fs.f_bsize;
}

int main(int argc, char **argv) {
    long long below_mb = 5120;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--dry-run")) g_dry = true;
        else if (!strcmp(argv[i], "--below-mb") && i + 1 < argc) below_mb = atoll(argv[++i]);
        else if (!strcmp(argv[i], "--grace-secs") && i + 1 < argc) g_grace = atoll(argv[++i]);
        else if (!strcmp(argv[i], "--root") && i + 1 < argc) g_root = argv[++i];
        else {
            fprintf(stderr, "usage: %s [--dry-run] [--below-mb N] [--grace-secs N] [--root DIR]\n"
                "Empties the caches under %s when less than N MB are free (default 5120), and removes\n"
                "those of apps uninstalled for a week. --dry-run only prints.\n", argv[0], PREFIX);
            return 2;
        }
    }
    g_now = time(NULL);
    setvbuf(stdout, NULL, _IOLBF, 0);
    scan_processes();

    static const char *const roots[] = { "var/mobile/.cache", "var/mobile/Library/Caches",
        "var/root/.cache", "var/root/Library/Caches" };
    for (size_t i = 0; i < sizeof roots / sizeof *roots; i++) {
        char p[PATH_MAX];
        snprintf(p, sizeof p, "%s/%s", g_root, roots[i]);
        add_units(p);
    }

    clean_uninstalled();

    long long avail = free_bytes();
    if (avail >= below_mb * 1048576LL) {
        if (g_dry) say("%.1f GB free, limit %.1f GB: caches stay", avail / 1073741824.0, below_mb / 1024.0);
        return 0;
    }
    say("%.1f GB free, limit %.1f GB: emptying the caches", avail / 1073741824.0, below_mb / 1024.0);
    long long freed = clean_apt();
    for (size_t i = 0; i < g_nunits; i++) {
        char p[PATH_MAX + NAME_MAX + 2];
        struct stat st;
        snprintf(p, sizeof p, "%s/%s", g_units[i].dir, g_units[i].name);
        if (!lstat(p, &st)) freed += remove_unit(&g_units[i], "space is low");
    }
    say("%s %.1f MB", g_dry ? "would free" : "freed", freed / 1048576.0);
    return 0;
}
