/* rlimit-data: which RLIMIT_DATA (and, for comparison, RLIMIT_AS, RLIMIT_STACK, RLIMIT_RSS)
 * values iOS accepts from setrlimit. Written for Luciole's thumbnail helpers (niri-noctalia.md
 * Session 8, question 30): Linux code caps a helper's memory with RLIMIT_DATA before exec, and
 * on the iPad the helper died in that step. Run once as mobile and once as root; each case
 * runs in a forked child, so a lowered limit never sticks.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 rlimit-data.c -o rlimit-data && ldid -S rlimit-data
 * Output: one line per (resource, soft, hard): the result and errno. */
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>
#include <mach/mach.h>

static const char *fmt(rlim_t v, char *b, size_t n)
{
    if (v == RLIM_INFINITY) snprintf(b, n, "inf");
    else if (v % (1 << 20) == 0) snprintf(b, n, "%llu MiB", (unsigned long long)(v >> 20));
    else snprintf(b, n, "%llu KiB", (unsigned long long)(v >> 10));
    return b;
}

static void try(const char *name, int res, rlim_t soft, rlim_t hard)
{
    pid_t p = fork();
    if (p == 0) {
        struct rlimit r = {soft, hard};
        int rc = setrlimit(res, &r);
        int e = errno;
        struct rlimit now;
        getrlimit(res, &now);
        char a[32], b[32], c[32], d[32];
        printf("%-12s set soft=%-10s hard=%-10s -> %s%s%s  (now soft=%s hard=%s)\n", name,
               fmt(soft, a, sizeof a), fmt(hard, b, sizeof b), rc == 0 ? "ok" : "fails ",
               rc == 0 ? "" : strerror(e), "", fmt(now.rlim_cur, c, sizeof c), fmt(now.rlim_max, d, sizeof d));
        fflush(stdout);
        _exit(0);
    }
    int st;
    waitpid(p, &st, 0);
}

int main(void)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    printf("uid=%d\n", getuid());
    /* XNU rejects a data/size limit below the map's current size (vm_map_set_data_limit /
     * vm_map_set_size_limit): print that size. */
    mach_task_basic_info_data_t ti;
    mach_msg_type_number_t cnt = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&ti, &cnt) == KERN_SUCCESS)
        printf("task virtual_size=%llu MiB resident_size=%llu MiB\n",
               (unsigned long long)ti.virtual_size >> 20, (unsigned long long)ti.resident_size >> 20);
    const struct { const char *name; int res; } rs[] = {
        {"RLIMIT_DATA", RLIMIT_DATA}, {"RLIMIT_AS", RLIMIT_AS}, {"RLIMIT_RSS", RLIMIT_RSS},
        {"RLIMIT_STACK", RLIMIT_STACK},
    };
    for (unsigned i = 0; i < sizeof rs / sizeof rs[0]; i++) {
        struct rlimit cur;
        getrlimit(rs[i].res, &cur);
        char a[32], b[32];
        printf("%-12s current soft=%s hard=%s\n", rs[i].name, fmt(cur.rlim_cur, a, sizeof a), fmt(cur.rlim_max, b, sizeof b));
        /* unchanged values (a no-op set), then finite caps as Luciole and others use */
        try(rs[i].name, rs[i].res, cur.rlim_cur, cur.rlim_max);
        try(rs[i].name, rs[i].res, (rlim_t)768 << 20, cur.rlim_max);
        try(rs[i].name, rs[i].res, (rlim_t)8 << 30, cur.rlim_max);
        try(rs[i].name, rs[i].res, (rlim_t)768 << 20, (rlim_t)768 << 20);
        try(rs[i].name, rs[i].res, (rlim_t)1 << 40, cur.rlim_max);   /* 1 TiB */
        try(rs[i].name, rs[i].res, (rlim_t)64 << 40, cur.rlim_max);  /* 64 TiB */
        try(rs[i].name, rs[i].res, RLIM_INFINITY, RLIM_INFINITY);
    }
    return 0;
}
