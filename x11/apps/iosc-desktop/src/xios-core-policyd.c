/*
 * xios-core-policyd: puts processes named "background" in the core policy file
 * ($PREFIX/etc/xios/core-policy) into Darwin background, however they were started:
 * from a desktop's menu, by D-Bus activation, over SSH. Scans every 5 seconds; a process
 * already handled is remembered (pid and start time) and skipped. Runs as root
 * (com.max.xios.core-policyd.plist).
 *
 * "efficient" entries are not handled here: the kernel accepts a utility clamp only when a
 * program starts, so ioscd applies those to what it starts. See xios-core-policy.h.
 */
#include "xios-core-policy.h"

#include <stdlib.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

/* libproc, which the iOS SDK exports but has no header for. */
int proc_listallpids(void *buffer, int buffersize);
int proc_pidpath(int pid, void *buffer, uint32_t buffersize);
int proc_name(int pid, void *buffer, uint32_t buffersize);
#define PROC_PIDPATHINFO_MAXSIZE (4 * MAXPATHLEN)

#include "xios-root-path.h"

#define POLICY_FILE ROOT_PATH("/etc/xios/core-policy")
#define MAX_NAMES 256

static char *g_names[MAX_NAMES + 1];
static size_t g_count;

static int add_background(const char *match, int cls, void *ctx)
{
    (void)ctx;
    if (cls == XIOS_CORE_BACKGROUND && g_count < MAX_NAMES && strncmp(match, "session:", 8))
        g_names[g_count++] = strdup(match);
    return 0;
}

static void reload(void)
{
    for (size_t i = 0; i < g_count; i++)
        free(g_names[i]);
    g_count = 0;
    xios_core_policy_each(POLICY_FILE, add_background, NULL);
    g_names[g_count] = NULL;
    fprintf(stderr, "xios-core-policyd: %zu background entries\n", g_count);
}

/* Processes already put in background, by pid and start time (a pid can be reused).
 * getpriority(PRIO_DARWIN_PROCESS) doesn't report another process's state, so this is how
 * a scan knows. Rebuilt on every scan from the processes still running. */
struct done { pid_t pid; struct timeval start; };
static struct done g_done[1024], g_next[1024];
static size_t g_ndone;

static int start_time(pid_t pid, struct timeval *tv)
{
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_PID, pid };
    struct kinfo_proc kp;
    size_t len = sizeof kp;
    if (sysctl(mib, 4, &kp, &len, NULL, 0) != 0 || len == 0)
        return -1;
    *tv = kp.kp_proc.p_starttime;
    return 0;
}

static int was_done(pid_t pid, const struct timeval *tv)
{
    for (size_t i = 0; i < g_ndone; i++)
        if (g_done[i].pid == pid && g_done[i].start.tv_sec == tv->tv_sec && g_done[i].start.tv_usec == tv->tv_usec)
            return 1;
    return 0;
}

static void scan(void)
{
    size_t nnext = 0;
    static pid_t pids[8192];
    int n = proc_listallpids(pids, sizeof pids);
    if (n <= 0)
        return;
    pid_t self = getpid();
    for (int i = 0; i < n; i++) {
        pid_t pid = pids[i];
        if (pid <= 1 || pid == self)
            continue;
        struct timeval tv;
        if (start_time(pid, &tv) != 0)
            continue; /* gone */
        if (was_done(pid, &tv)) {
            if (nnext < sizeof g_next / sizeof g_next[0])
                g_next[nnext++] = (struct done){ pid, tv };
            continue;
        }
        char path[PROC_PIDPATHINFO_MAXSIZE], name[2 * MAXCOMLEN + 1] = "";
        if (proc_pidpath(pid, path, sizeof path) <= 0)
            path[0] = 0;
        proc_name(pid, name, sizeof name);
        const char *keys[] = { xios_core_basename(path), name, NULL };
        for (size_t k = 0; k < g_count; k++)
            if (!strcmp(g_names[k], keys[0]) || !strcmp(g_names[k], keys[1])) {
                if (setpriority(PRIO_DARWIN_PROCESS, pid, PRIO_DARWIN_BG) == 0)
                    fprintf(stderr, "xios-core-policyd: %d %s -> background\n", pid, keys[0]);
                if (nnext < sizeof g_next / sizeof g_next[0])
                    g_next[nnext++] = (struct done){ pid, tv };
                break;
            }
    }
    memcpy(g_done, g_next, nnext * sizeof g_next[0]);
    g_ndone = nnext;
}

int main(void)
{
    struct timespec seen = { 0, 0 };
    int loaded = 0;
    for (;;) {
        struct stat st;
        struct timespec now = stat(POLICY_FILE, &st) == 0 ? st.st_mtimespec : (struct timespec){ 0, 0 };
        if (!loaded || now.tv_sec != seen.tv_sec || now.tv_nsec != seen.tv_nsec) {
            reload(); /* changed, created or removed */
            seen = now;
            loaded = 1;
        }
        if (g_count)
            scan();
        sleep(5);
    }
}
