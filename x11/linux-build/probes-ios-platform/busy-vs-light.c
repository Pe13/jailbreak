/* busy-vs-light.c: which kind of core a busy thread and a light thread get, alone and together.
 *
 * Samples the CPU a thread runs on (pthread_cpu_number_np) and maps it to a kind of core with
 * the sysctls hw.perflevel<N>.logicalcpu (perflevel0 = performance, listed first; on the M1
 * CPUs 0-3 are efficiency, 4-7 performance; checked by "calibrate", which runs the busy loop
 * under a background clamp you give it with taskpolicy -c background).
 *   busy-vs-light <tag> light   one thread: every 16 ms, about 1 ms of work (a 60 Hz chore)
 *   busy-vs-light <tag> busy    one thread spinning for 4 s
 *   busy-vs-light <tag> mixed   both at once, in one process
 * Prints, per thread: samples on efficiency and performance cores, and for the busy thread the
 * time until it was first seen on a performance core.
 * Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -O2
 *   busy-vs-light.c -o busy-vs-light && ldid -S busy-vs-light */
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/sysctl.h>
#include <time.h>
#include <unistd.h>

/* performance CPUs have the numbers >= g_first_p */
static int g_first_p;
static const char *g_tag;

static uint64_t now_us(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000; }
static int is_p(void) { size_t c = 0; pthread_cpu_number_np(&c); return (int)c >= g_first_p; }

struct res { const char *name; long e, p; long first_p_ms; };

static void *light(void *arg)
{
    struct res *r = arg;
    uint64_t end = now_us() + 4000000;
    volatile uint64_t x = 1;
    while (now_us() < end) {
        uint64_t stop = now_us() + 1000;
        while (now_us() < stop) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; }
        if (is_p()) r->p++; else r->e++;
        usleep(15000);
    }
    return NULL;
}

static void *busy(void *arg)
{
    struct res *r = arg;
    uint64_t start = now_us(), end = start + 4000000, next = start;
    volatile uint64_t x = 1;
    r->first_p_ms = -1;
    while (now_us() < end) {
        for (int i = 0; i < 20000; i++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; }
        uint64_t t = now_us();
        if (t >= next) {
            int p = is_p();
            if (p) r->p++; else r->e++;
            if (p && r->first_p_ms < 0) r->first_p_ms = (long)((t - start) / 1000);
            next = t + 1000;
        }
    }
    return NULL;
}

static void report(struct res *r)
{
    long n = r->e + r->p;
    printf("%-14s %-6s efficiency %5.1f%%  performance %5.1f%%  (%ld samples)", g_tag, r->name,
           n ? 100.0 * r->e / n : 0, n ? 100.0 * r->p / n : 0, n);
    if (!strcmp(r->name, "busy")) printf("  first on a performance core after %ld ms", r->first_p_ms);
    printf("\n");
}

int main(int argc, char **argv)
{
    if (argc < 3) { fprintf(stderr, "usage: busy-vs-light <tag> light|busy|mixed\n"); return 2; }
    g_tag = argv[1];
    int np = 0, total = 0; size_t len = sizeof np;
    sysctlbyname("hw.perflevel0.logicalcpu", &np, &len, NULL, 0);
    len = sizeof total; sysctlbyname("hw.logicalcpu", &total, &len, NULL, 0);
    g_first_p = total - np;
    struct res rl = { "light", 0, 0, 0 }, rb = { "busy", 0, 0, 0 };
    pthread_t tl, tb;
    int want_l = strcmp(argv[2], "busy") != 0, want_b = strcmp(argv[2], "light") != 0;
    if (want_l) pthread_create(&tl, NULL, light, &rl);
    if (want_b) pthread_create(&tb, NULL, busy, &rb);
    if (want_l) { pthread_join(tl, NULL); report(&rl); }
    if (want_b) { pthread_join(tb, NULL); report(&rb); }
    return 0;
}
