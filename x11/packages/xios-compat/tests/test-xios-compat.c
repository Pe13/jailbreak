/* test-xios-compat.c: unit tests for the xios-compat headers.
 *
 * Built for iOS by build-tests.sh and run on the iPad; also builds on Linux, where every header
 * passes through to glibc, so the expectations are checked against a native implementation.
 * Checks marked XIOS_ONLY describe deliberate differences (no command substitution, etc.).
 * Prints one line per failed check and a summary; exit status 0 when everything passed.
 * `test-xios-compat fdcheck <fd>` is the child half of the O_CLOEXEC test. */
#define _GNU_SOURCE
#include <xios-compat/xios-compat.h>
#include <xios-compat/xios-semaphore.h>
#include <xios-compat/xios-socket.h>
#include <xios-compat/xios-memfd.h>
#include <xios-compat/xios-popen.h>
#ifdef __APPLE__
#include <xios-compat/std/endian.h>
#include <xios-compat/std/byteswap.h>
#else
#include <endian.h>
#include <byteswap.h>
#include <sys/random.h>
#endif
#include <poll.h>

#include <fcntl.h>
#include <limits.h>
#include <pwd.h>
#include <locale.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#define XIOS_ONLY 1
#else
#define XIOS_ONLY 0
#endif

extern char **environ;

static int failures, checks;
#define CHECK(cond, ...) do { \
        checks++; \
        if (!(cond)) { \
            failures++; \
            printf("FAIL %s:%d: %s: ", __func__, __LINE__, #cond); \
            printf(__VA_ARGS__); \
            printf("\n"); \
        } \
    } while (0)

static double now_ms(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1e3 + ts.tv_nsec / 1e6;
}

static struct timespec deadline_in_ms(long ms)
{
    struct timespec ts;
    timespec_get(&ts, TIME_UTC);
    ts.tv_sec += ms / 1000;
    ts.tv_nsec += (ms % 1000) * 1000000L;
    if (ts.tv_nsec >= 1000000000L) { ts.tv_sec++; ts.tv_nsec -= 1000000000L; }
    return ts;
}

/* ------------------------------------------------------------------ pipe2, reallocarray */

static const char *self_path;

static int fd_cloexec(int fd) { return (fcntl(fd, F_GETFD) & FD_CLOEXEC) != 0; }
static int fd_nonblock(int fd) { return (fcntl(fd, F_GETFL) & O_NONBLOCK) != 0; }

/* Spawn ourselves and ask whether fd is open in the child. */
static int child_sees_fd(int fd)
{
    char arg[16];
    snprintf(arg, sizeof arg, "%d", fd);
    char *argv[] = { (char *)self_path, "fdcheck", arg, NULL };
    pid_t pid;
    if (posix_spawn(&pid, self_path, NULL, NULL, argv, environ) != 0)
        return -1;
    int st;
    if (waitpid(pid, &st, 0) != pid || !WIFEXITED(st))
        return -1;
    return WEXITSTATUS(st) == 0 ? 1 : 0;   /* child exits 0 when the fd is open */
}

static void test_pipe2(void)
{
    int fds[2], i;
    for (i = 0; i < 4; i++) {
        int flags = (i & 1 ? O_CLOEXEC : 0) | (i & 2 ? O_NONBLOCK : 0);
        CHECK(pipe2(fds, flags) == 0, "flags %#x errno %d", flags, errno);
        for (int e = 0; e < 2; e++) {
            CHECK(fd_cloexec(fds[e]) == !!(flags & O_CLOEXEC), "flags %#x end %d", flags, e);
            CHECK(fd_nonblock(fds[e]) == !!(flags & O_NONBLOCK), "flags %#x end %d", flags, e);
        }
        char c;
        if (flags & O_NONBLOCK)
            CHECK(read(fds[0], &c, 1) == -1 && errno == EAGAIN, "empty nonblocking read errno %d", errno);
        CHECK(write(fds[1], "x", 1) == 1 && read(fds[0], &c, 1) == 1 && c == 'x', "round trip");
        if (self_path && i < 2) {
            int seen = child_sees_fd(fds[1]);
            CHECK(seen == !(flags & O_CLOEXEC), "child sees fd: %d with flags %#x", seen, flags);
        }
        close(fds[0]);
        close(fds[1]);
    }

    fds[0] = fds[1] = -77;
    errno = 0;
    CHECK(pipe2(fds, O_APPEND) == -1 && errno == EINVAL, "bad flag errno %d", errno);
    CHECK(fds[0] == -77 && fds[1] == -77, "fds written on failure");

    /* errno of the underlying pipe() is passed through. */
    struct rlimit old, low;
    getrlimit(RLIMIT_NOFILE, &old);
    low = old;
    low.rlim_cur = 8;
    if (setrlimit(RLIMIT_NOFILE, &low) == 0) {
        int many[16][2], n = 0, rc;
        while ((rc = pipe2(many[n], O_CLOEXEC)) == 0 && n < 15)
            n++;
        CHECK(rc == -1 && errno == EMFILE, "rc %d errno %d at %d pipes", rc, errno, n);
        for (int k = 0; k < n; k++) { close(many[k][0]); close(many[k][1]); }
        setrlimit(RLIMIT_NOFILE, &old);
    }
}

static void test_reallocarray(void)
{
    int *p = reallocarray(NULL, 10, sizeof(int));
    CHECK(p != NULL, "small alloc");
    p[9] = 7;
    int *q = reallocarray(p, 1000, sizeof(int));
    CHECK(q != NULL && q[9] == 7, "grow keeps data");
    /* volatile: keep the compiler from judging the overflowing call at build time */
    volatile size_t big = SIZE_MAX / 2;
    int *volatile keep = q;
    errno = 0;
    void *r = reallocarray(q, big, 4);
    CHECK(r == NULL && errno == ENOMEM, "overflow errno %d", errno);
    free(keep);                    /* the failed call left the block alone */
}

/* ------------------------------------------------------------------ threads */

static int ret_arg(void *arg) { return (int)(intptr_t)arg; }
static void exit_deep(int v) { thrd_exit(v); }
static int ret_via_exit(void *arg) { exit_deep((int)(intptr_t)arg); return -1; }

static mtx_t counter_lock;
static long counter;
static int add_many(void *arg)
{
    (void)arg;
    for (int i = 0; i < 100000; i++) {
        mtx_lock(&counter_lock);
        counter++;
        mtx_unlock(&counter_lock);
    }
    return 0;
}

static int try_other(void *m) { return mtx_trylock((mtx_t *)m); }
static int timed_other(void *m)
{
    struct timespec d = deadline_in_ms(60);
    int r = mtx_timedlock((mtx_t *)m, &d);
    if (r == thrd_success)
        mtx_unlock((mtx_t *)m);
    return r;
}

static mtx_t q_lock;
static cnd_t q_cond;
static int q_items, q_woken;
static int consumer(void *arg)
{
    (void)arg;
    mtx_lock(&q_lock);
    while (q_items == 0)
        cnd_wait(&q_cond, &q_lock);
    q_items--;
    q_woken++;
    mtx_unlock(&q_lock);
    return 0;
}

static once_flag once = ONCE_FLAG_INIT;
static atomic_int once_runs;
static void once_fn(void) { atomic_fetch_add(&once_runs, 1); }
static int call_once_thread(void *arg) { (void)arg; call_once(&once, once_fn); return 0; }

static tss_t key;
static atomic_int dtor_runs;
static void tss_dtor(void *p) { if (p == (void *)0x1234) atomic_fetch_add(&dtor_runs, 1); }
static int tss_thread(void *arg)
{
    (void)arg;
    tss_set(key, (void *)0x1234);
    return tss_get(key) == (void *)0x1234 ? 0 : 1;
}

static thread_local int tl_value = 5;
static int tl_thread(void *arg) { (void)arg; tl_value = 9; return tl_value; }

static void test_threads(void)
{
    thrd_t t, ts[8];
    int res = 0;

    CHECK(thrd_create(&t, ret_arg, (void *)(intptr_t)42) == thrd_success, "create");
    CHECK(thrd_join(t, &res) == thrd_success && res == 42, "join res %d", res);
    CHECK(thrd_create(&t, ret_arg, (void *)(intptr_t)-7) == thrd_success, "create");
    CHECK(thrd_join(t, &res) == thrd_success && res == -7, "negative res %d", res);
    CHECK(thrd_create(&t, ret_via_exit, (void *)(intptr_t)13) == thrd_success, "create");
    CHECK(thrd_join(t, &res) == thrd_success && res == 13, "thrd_exit res %d", res);
    CHECK(thrd_equal(thrd_current(), thrd_current()), "equal self");
    CHECK(thrd_create(&t, ret_arg, NULL) == thrd_success && thrd_detach(t) == thrd_success, "detach");

    CHECK(mtx_init(&counter_lock, mtx_plain) == thrd_success, "mtx_init");
    for (int i = 0; i < 8; i++)
        CHECK(thrd_create(&ts[i], add_many, NULL) == thrd_success, "create %d", i);
    for (int i = 0; i < 8; i++)
        thrd_join(ts[i], NULL);
    CHECK(counter == 800000, "counter %ld", counter);

    mtx_lock(&counter_lock);
    thrd_create(&t, try_other, &counter_lock);
    thrd_join(t, &res);
    CHECK(res == thrd_busy, "trylock on a held mutex: %d", res);
    mtx_unlock(&counter_lock);
    CHECK(mtx_trylock(&counter_lock) == thrd_success, "trylock free");
    mtx_unlock(&counter_lock);
    mtx_destroy(&counter_lock);

    mtx_t rm;
    CHECK(mtx_init(&rm, mtx_plain | mtx_recursive) == thrd_success, "recursive init");
    CHECK(mtx_lock(&rm) == thrd_success && mtx_lock(&rm) == thrd_success, "recursive lock twice");
    mtx_unlock(&rm);
    mtx_unlock(&rm);
    mtx_destroy(&rm);
#if XIOS_ONLY
    CHECK(mtx_init(&rm, 12345) == thrd_error, "bad type");
#endif

    mtx_t tm;
    CHECK(mtx_init(&tm, mtx_timed) == thrd_success, "timed init");
    mtx_lock(&tm);
    double t0 = now_ms();
    thrd_create(&t, timed_other, &tm);
    thrd_join(t, &res);
    double waited = now_ms() - t0;
    CHECK(res == thrd_timedout, "timedlock on held: %d", res);
    CHECK(waited >= 50 && waited < 1000, "timedlock waited %.1f ms", waited);
    mtx_unlock(&tm);
    thrd_create(&t, timed_other, &tm);
    thrd_join(t, &res);
    CHECK(res == thrd_success, "timedlock on free: %d", res);
    mtx_destroy(&tm);

    mtx_init(&q_lock, mtx_plain);
    CHECK(cnd_init(&q_cond) == thrd_success, "cnd_init");
    for (int i = 0; i < 4; i++)
        thrd_create(&ts[i], consumer, NULL);
    thrd_sleep(&(struct timespec){ 0, 20000000 }, NULL);
    mtx_lock(&q_lock);
    q_items = 1;
    cnd_signal(&q_cond);
    mtx_unlock(&q_lock);
    thrd_sleep(&(struct timespec){ 0, 20000000 }, NULL);
    mtx_lock(&q_lock);
    CHECK(q_woken == 1, "signal woke %d", q_woken);
    q_items = 3;
    cnd_broadcast(&q_cond);
    mtx_unlock(&q_lock);
    for (int i = 0; i < 4; i++)
        thrd_join(ts[i], NULL);
    CHECK(q_woken == 4, "broadcast woke %d total", q_woken);
    mtx_lock(&q_lock);
    struct timespec d = deadline_in_ms(40);
    t0 = now_ms();
    res = cnd_timedwait(&q_cond, &q_lock, &d);
    waited = now_ms() - t0;
    mtx_unlock(&q_lock);
    CHECK(res == thrd_timedout && waited >= 35, "cnd_timedwait %d after %.1f ms", res, waited);
    cnd_destroy(&q_cond);
    mtx_destroy(&q_lock);

    for (int i = 0; i < 8; i++)
        thrd_create(&ts[i], call_once_thread, NULL);
    for (int i = 0; i < 8; i++)
        thrd_join(ts[i], NULL);
    CHECK(once_runs == 1, "call_once ran %d times", (int)once_runs);

    CHECK(tss_create(&key, tss_dtor) == thrd_success, "tss_create");
    CHECK(tss_get(key) == NULL, "tss starts NULL");
    tss_set(key, (void *)0x99);
    for (int i = 0; i < 3; i++) {
        thrd_create(&t, tss_thread, NULL);
        thrd_join(t, &res);
        CHECK(res == 0, "per-thread value");
    }
    CHECK(tss_get(key) == (void *)0x99, "main thread value kept");
    CHECK(dtor_runs == 3, "destructor ran %d times", (int)dtor_runs);
    tss_delete(key);

    thrd_create(&t, tl_thread, NULL);
    thrd_join(t, &res);
    CHECK(res == 9 && tl_value == 5, "thread_local %d %d", res, tl_value);

    t0 = now_ms();
    CHECK(thrd_sleep(&(struct timespec){ 0, 20000000 }, NULL) == 0, "sleep");
    CHECK(now_ms() - t0 >= 19.5, "slept %.1f ms", now_ms() - t0);
    thrd_yield();
}

/* ------------------------------------------------------------------ uchar */

static void test_uchar(void)
{
    /* Informational: what the "C" locale does with UTF-8 on this platform. */
    setlocale(LC_CTYPE, "C");
    mbstate_t st;
    memset(&st, 0, sizeof st);
    char32_t c32 = 0;
    size_t r = mbrtoc32(&c32, "\xc3\xa9", 2, &st);
    printf("info: C locale, mbrtoc32(\"\\xc3\\xa9\") = %zd, c32 = U+%04X\n", (ssize_t)r, (unsigned)c32);

    const char *loc = setlocale(LC_CTYPE, "C.UTF-8");
    if (loc == NULL)
        loc = setlocale(LC_CTYPE, "UTF-8");
    if (loc == NULL)
        loc = setlocale(LC_CTYPE, "en_US.UTF-8");
    CHECK(loc != NULL, "no UTF-8 locale");
    printf("info: UTF-8 locale used: %s\n", loc ? loc : "(none)");
    if (loc == NULL)
        return;

    const char *text = "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z";  /* a é € 😀 z */
    const char16_t want16[] = { 0x61, 0xe9, 0x20ac, 0xd83d, 0xde00, 0x7a };
    const size_t wantr[] = { 1, 2, 3, 4, (size_t)-3, 1 };
    char16_t got16[8];
    size_t n16 = 0, len = strlen(text);
    const char *p = text;
    memset(&st, 0, sizeof st);
    while (n16 < 6) {
        r = mbrtoc16(&got16[n16], p, len - (size_t)(p - text), &st);
        CHECK(r == wantr[n16], "mbrtoc16 step %zu returned %zd", n16, (ssize_t)r);
        CHECK(got16[n16] == want16[n16], "unit %zu = %04x", n16, (unsigned)got16[n16]);
        if (r != (size_t)-3) {
            if (r > 4)
                break;
            p += r;
        }
        n16++;
    }
    CHECK(mbrtoc16(&got16[0], p, 1, &st) == 0 && got16[0] == 0, "NUL gives 0");

    char out[64];
    size_t olen = 0;
    memset(&st, 0, sizeof st);
    for (size_t i = 0; i < 6; i++) {
        r = c16rtomb(out + olen, want16[i], &st);
        CHECK(r != (size_t)-1, "c16rtomb unit %zu", i);
        CHECK(i != 3 || r == 0, "high surrogate writes nothing, got %zd", (ssize_t)r);
        if (r != (size_t)-1)
            olen += r;
    }
    CHECK(olen == len && memcmp(out, text, len) == 0, "UTF-16 round trip (%zu bytes)", olen);

    memset(&st, 0, sizeof st);
    p = text;
    olen = 0;
    while (*p) {
        r = mbrtoc32(&c32, p, len - (size_t)(p - text), &st);
        CHECK(r >= 1 && r <= 4, "mbrtoc32 %zd", (ssize_t)r);
        if (r < 1 || r > 4)
            break;
        p += r;
        size_t w = c32rtomb(out + olen, c32, &st);
        CHECK(w == r, "c32rtomb wrote %zd for %zd", (ssize_t)w, (ssize_t)r);
        olen += w;
    }
    CHECK(olen == len && memcmp(out, text, len) == 0, "UTF-32 round trip");

    /* One byte at a time. */
    memset(&st, 0, sizeof st);
    const char *emoji = "\xf0\x9f\x98\x80";
    char16_t u = 0;
    CHECK(mbrtoc16(&u, emoji, 1, &st) == (size_t)-2, "partial 1");
    CHECK(mbrtoc16(&u, emoji + 1, 1, &st) == (size_t)-2, "partial 2");
    CHECK(mbrtoc16(&u, emoji + 2, 1, &st) == (size_t)-2, "partial 3");
    CHECK(mbrtoc16(&u, emoji + 3, 1, &st) == 1 && u == 0xd83d, "last byte, high %04x", (unsigned)u);
    CHECK(mbrtoc16(&u, "", 0, &st) == (size_t)-3 && u == 0xde00, "low %04x", (unsigned)u);

    /* Errors. */
    memset(&st, 0, sizeof st);
    errno = 0;
    CHECK(mbrtoc16(&u, "\xff", 1, &st) == (size_t)-1 && errno == EILSEQ, "bad byte errno %d", errno);
    memset(&st, 0, sizeof st);
    errno = 0;
    CHECK(c16rtomb(out, 0xdc00, &st) == (size_t)-1 && errno == EILSEQ, "lone low errno %d", errno);
    memset(&st, 0, sizeof st);
    c16rtomb(out, 0xd800, &st);
    errno = 0;
    CHECK(c16rtomb(out, 0x41, &st) == (size_t)-1 && errno == EILSEQ, "high then 'A' errno %d", errno);
    memset(&st, 0, sizeof st);
    errno = 0;
    CHECK(c32rtomb(out, 0xd800, &st) == (size_t)-1 && errno == EILSEQ, "c32 surrogate errno %d", errno);
#if XIOS_ONLY /* glibc encodes it */
    errno = 0;
    CHECK(c32rtomb(out, 0x110000, &st) == (size_t)-1 && errno == EILSEQ, "c32 too big errno %d", errno);
#endif

    /* NULL arguments. */
    CHECK(c16rtomb(NULL, 0x41, NULL) == 1, "c16rtomb(NULL) resets");
    CHECK(mbrtoc16(NULL, NULL, 0, NULL) == 0, "mbrtoc16(NULL) resets");
    CHECK(mbrtoc32(NULL, "\xc3\xa9", 2, NULL) == 2, "mbrtoc32 with NULL out");
    setlocale(LC_CTYPE, "C");
}

/* ------------------------------------------------------------------ wordexp */

static int words_are(const wordexp_t *we, size_t off, const char *const *want, size_t n)
{
    if (we->we_wordc != n)
        return 0;
    for (size_t i = 0; i < n; i++)
        if (strcmp(we->we_wordv[off + i], want[i]) != 0)
            return 0;
    return we->we_wordv[off + n] == NULL;
}

static void dump(const char *in, const wordexp_t *we, size_t off)
{
    printf("  wordexp(%s) gave %zu:", in, we->we_wordc);
    for (size_t i = 0; i < we->we_wordc; i++)
        printf(" [%s]", we->we_wordv[off + i]);
    printf("\n");
}

#define WX(in, flags, ...) do { \
        const char *const want_[] = { __VA_ARGS__ }; \
        size_t n_ = sizeof(want_) / sizeof(want_[0]) - 1; \
        wordexp_t we_; \
        memset(&we_, 0, sizeof we_); \
        int rc_ = wordexp(in, &we_, flags); \
        CHECK(rc_ == 0 && words_are(&we_, 0, want_ + 1, n_), "wordexp(%s) rc %d", in, rc_); \
        if (rc_ == 0 && !words_are(&we_, 0, want_ + 1, n_)) dump(in, &we_, 0); \
        if (rc_ == 0) wordfree(&we_); \
    } while (0)

#define WXERR(in, flags, err) do { \
        wordexp_t we_; \
        memset(&we_, 0, sizeof we_); \
        int rc_ = wordexp(in, &we_, flags); \
        CHECK(rc_ == (err), "wordexp(%s) rc %d, want %d", in, rc_, err); \
        if (rc_ == 0) wordfree(&we_); \
    } while (0)

static void test_wordexp(const char *tmpdir)
{
    char buf[512], buf2[512];
    const char *home = getenv("HOME");
    setenv("XC_A", "one  two", 1);
    setenv("XC_E", "", 1);
    unsetenv("XC_UNSET");

    WX("a b\tc", 0, "", "a", "b", "c");
    WX("  lead trail  ", 0, "", "lead", "trail");
    WX("", 0, "");
    WX("$XC_A", 0, "", "one", "two");
    WX("\"$XC_A\"", 0, "", "one  two");
    WX("x${XC_A}y", 0, "", "xone", "twoy");
    WX("$XC_UNSET", 0, "");
    WX("$XC_E", 0, "");
    WX("\"\"", 0, "", "");
    WX("''", 0, "", "");
    WX("'a b' \"c d\" e\\ f", 0, "", "a b", "c d", "e f");
    WX("'$XC_A'", 0, "", "$XC_A");
    WX("\"\\$XC_A \\\" \\x\"", 0, "", "$XC_A \" \\x");
    WX("a$", 0, "", "a$");
    WX("a\\*", 0, "", "a*");

    snprintf(buf, sizeof buf, "%s/Pictures", home);
    WX("\"$HOME/Pictures\"", WRDE_NOCMD, "", buf);       /* grim's user-dirs.dirs line */
    snprintf(buf2, sizeof buf2, "%s", home);
    WX("~", 0, "", buf2);
    WX("~/Pictures", 0, "", buf);
    WX("a~", 0, "", "a~");
    WX("\"~\"", 0, "", "~");
    struct passwd *pw = getpwnam("root");
    if (pw != NULL) {
        snprintf(buf2, sizeof buf2, "%s/x", pw->pw_dir);
        WX("~root/x", 0, "", buf2);
    }
    WX("~nosuchuser_xc/x", 0, "", "~nosuchuser_xc/x");

    WXERR("$XC_UNSET", WRDE_UNDEF, WRDE_BADVAL);
    WXERR("${XC_UNSET}", WRDE_UNDEF, WRDE_BADVAL);
    WXERR("$(ls)", WRDE_NOCMD, WRDE_CMDSUB);
    WXERR("`ls`", WRDE_NOCMD, WRDE_CMDSUB);
    WXERR("\"`ls`\"", WRDE_NOCMD, WRDE_CMDSUB);
    WXERR("a|b", 0, WRDE_BADCHAR);
    WXERR("a;b", 0, WRDE_BADCHAR);
    WXERR("a\nb", 0, WRDE_BADCHAR);
    WXERR("'open", 0, WRDE_SYNTAX);
    WXERR("\"open", 0, WRDE_SYNTAX);
    WXERR("${XC_A", 0, WRDE_SYNTAX);
#if XIOS_ONLY
    WXERR("$(ls)", 0, WRDE_CMDSUB);      /* glibc would run it */
    WXERR("${XC_A:-x}", 0, WRDE_SYNTAX); /* glibc expands it */
#endif

    /* Pathname expansion. */
    char path[600];
    const char *names[] = { "f1", "f2", "g" };
    for (int i = 0; i < 3; i++) {
        snprintf(path, sizeof path, "%s/%s", tmpdir, names[i]);
        close(open(path, O_CREAT | O_WRONLY, 0600));
    }
    char pat[600], f1[600], f2[600], lit[600], quoted[700];
    snprintf(pat, sizeof pat, "%s/f*", tmpdir);
    snprintf(f1, sizeof f1, "%s/f1", tmpdir);
    snprintf(f2, sizeof f2, "%s/f2", tmpdir);
    WX(pat, 0, "", f1, f2);
    snprintf(lit, sizeof lit, "%s/zz*", tmpdir);
    WX(lit, 0, "", lit);
    snprintf(quoted, sizeof quoted, "'%s'", pat);
    WX(quoted, 0, "", pat);
    setenv("XC_PAT", pat, 1);
#if XIOS_ONLY /* POSIX and sh glob an unquoted expansion; glibc's wordexp does not */
    WX("$XC_PAT", 0, "", f1, f2);
#endif
    WX("\"$XC_PAT\"", 0, "", pat);
    for (int i = 0; i < 3; i++) {
        snprintf(path, sizeof path, "%s/%s", tmpdir, names[i]);
        unlink(path);
    }

    /* Flags. */
    wordexp_t we;
    memset(&we, 0, sizeof we);
    we.we_offs = 2;
    CHECK(wordexp("a b", &we, WRDE_DOOFFS) == 0, "dooffs");
    CHECK(we.we_wordv[0] == NULL && we.we_wordv[1] == NULL, "offset slots NULL");
    static const char *const ab[] = { "a", "b" }, *const abc[] = { "a", "b", "c" };
    CHECK(words_are(&we, 2, ab, 2), "dooffs words");
    CHECK(wordexp("c", &we, WRDE_DOOFFS | WRDE_APPEND) == 0, "append");
    CHECK(words_are(&we, 2, abc, 3) && we.we_wordv[0] == NULL, "append words");
    CHECK(wordexp("x y", &we, WRDE_DOOFFS | WRDE_REUSE) == 0, "reuse");
    static const char *const xy[] = { "x", "y" };
    CHECK(words_are(&we, 2, xy, 2), "reuse words");
    wordfree(&we);
    CHECK(we.we_wordv == NULL, "wordfree clears");
}

/* ------------------------------------------------------------------ timers */

static atomic_int fired, sig_fired;
static void on_fire(union sigval v) { (void)v; atomic_fetch_add(&fired, 1); }
static void on_sig(int s) { (void)s; atomic_fetch_add(&sig_fired, 1); }
static timer_t self_deleting;
static atomic_int self_deleted;
static void delete_self(union sigval v)
{
    (void)v;
    atomic_store(&self_deleted, timer_delete(self_deleting) == 0 ? 1 : -1);
}

static void sleep_ms(long ms)
{
    struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
    while (nanosleep(&ts, &ts) == -1 && errno == EINTR) {}
}

static void test_timers(void)
{
    struct itimerspec its;
    CHECK(sizeof its == 2 * sizeof(struct timespec), "itimerspec size %zu", sizeof its);
    CHECK((char *)&its.it_value - (char *)&its == sizeof(struct timespec), "it_value offset");

    struct sigevent ev;
    memset(&ev, 0, sizeof ev);
    ev.sigev_notify = SIGEV_THREAD;
    ev.sigev_notify_function = on_fire;
    timer_t t;
    CHECK(timer_create(CLOCK_MONOTONIC, &ev, &t) == 0, "create errno %d", errno);

    its = (struct itimerspec){ { 0, 0 }, { 0, 30000000 } };       /* one shot, 30 ms */
    CHECK(timer_settime(t, 0, &its, NULL) == 0, "settime");
    struct itimerspec cur;
    CHECK(timer_gettime(t, &cur) == 0 && cur.it_value.tv_sec == 0 && cur.it_value.tv_nsec > 0 &&
          cur.it_value.tv_nsec <= 30000000, "gettime %ld", cur.it_value.tv_nsec);
    sleep_ms(10);
    CHECK(fired == 0, "fired early");
    sleep_ms(60);
    CHECK(fired == 1, "one shot fired %d", (int)fired);
    CHECK(timer_gettime(t, &cur) == 0 && cur.it_value.tv_sec == 0 && cur.it_value.tv_nsec == 0,
          "disarmed after one shot");

    atomic_store(&fired, 0);
    its = (struct itimerspec){ { 0, 10000000 }, { 0, 10000000 } }; /* every 10 ms */
    timer_settime(t, 0, &its, NULL);
    sleep_ms(105);
    struct itimerspec zero = { { 0, 0 }, { 0, 0 } }, old;
    CHECK(timer_settime(t, 0, &zero, &old) == 0, "disarm");
    CHECK(old.it_interval.tv_nsec == 10000000, "old interval %ld", old.it_interval.tv_nsec);
    int n = fired;
    CHECK(n >= 8 && n <= 11, "periodic fired %d times in 105 ms", n);
    sleep_ms(40);
    CHECK(fired == n, "fired after disarm: %d -> %d", n, (int)fired);
    CHECK(timer_delete(t) == 0, "delete");

    /* Absolute deadline on CLOCK_REALTIME. */
    atomic_store(&fired, 0);
    CHECK(timer_create(CLOCK_REALTIME, &ev, &t) == 0, "create realtime");
    struct timespec now;
    clock_gettime(CLOCK_REALTIME, &now);
    its = (struct itimerspec){ { 0, 0 }, now };
    its.it_value.tv_nsec += 30000000;
    if (its.it_value.tv_nsec >= 1000000000L) { its.it_value.tv_sec++; its.it_value.tv_nsec -= 1000000000L; }
    CHECK(timer_settime(t, TIMER_ABSTIME, &its, NULL) == 0, "abs settime");
    sleep_ms(10);
    CHECK(fired == 0, "abs fired early");
    sleep_ms(60);
    CHECK(fired == 1, "abs fired %d", (int)fired);
    timer_delete(t);

    /* SIGEV_SIGNAL. */
    signal(SIGUSR1, on_sig);
    memset(&ev, 0, sizeof ev);
    ev.sigev_notify = SIGEV_SIGNAL;
    ev.sigev_signo = SIGUSR1;
    CHECK(timer_create(CLOCK_MONOTONIC, &ev, &t) == 0, "create signal");
    its = (struct itimerspec){ { 0, 0 }, { 0, 20000000 } };
    timer_settime(t, 0, &its, NULL);
    sleep_ms(80);
    CHECK(sig_fired == 1, "signal fired %d", (int)sig_fired);
    timer_delete(t);
    signal(SIGUSR1, SIG_DFL);

    /* timer_delete from the timer's own callback. */
    memset(&ev, 0, sizeof ev);
    ev.sigev_notify = SIGEV_THREAD;
    ev.sigev_notify_function = delete_self;
    CHECK(timer_create(CLOCK_MONOTONIC, &ev, &self_deleting) == 0, "create self-deleting");
    its = (struct itimerspec){ { 0, 5000000 }, { 0, 10000000 } };
    timer_settime(self_deleting, 0, &its, NULL);
    sleep_ms(60);
    CHECK(self_deleted == 1, "deleted itself: %d", (int)self_deleted);

    errno = 0;
#if XIOS_ONLY
    CHECK(timer_create((clockid_t)12345, &ev, &t) == -1 && errno == EINVAL, "bad clock errno %d", errno);
#endif
}

/* ------------------------------------------------------------------ semaphore */

static sem_t sem;
static int sem_poster(void *arg) { (void)arg; sleep_ms(20); sem_post(&sem); return 0; }

static void test_semaphore(void)
{
    sem_t s2;
    errno = 0;
#if XIOS_ONLY
    CHECK(sem_init(&s2, 1, 0) == -1 && errno == ENOSYS, "pshared errno %d", errno);
#endif
    CHECK(sem_init(&sem, 0, 0) == 0, "init errno %d", errno);
    errno = 0;
    CHECK(sem_trywait(&sem) == -1 && errno == EAGAIN, "trywait errno %d", errno);
    thrd_t t;
    thrd_create(&t, sem_poster, NULL);
    double t0 = now_ms();
    CHECK(sem_wait(&sem) == 0 && now_ms() - t0 >= 15, "wait blocked %.1f ms", now_ms() - t0);
    thrd_join(t, NULL);
    sem_post(&sem);
    sem_post(&sem);
    int v = -1;
    CHECK(sem_getvalue(&sem, &v) == 0 && v == 2, "value %d", v);
    CHECK(sem_trywait(&sem) == 0 && sem_trywait(&sem) == 0, "trywait twice");
    struct timespec d = deadline_in_ms(30);
    errno = 0;
    CHECK(sem_timedwait(&sem, &d) == -1 && errno == ETIMEDOUT, "timedwait errno %d", errno);
    sem_destroy(&sem);
    (void)s2;
}

/* ------------------------------------------------------------------ sockets, accept4 */

static void test_socket(const char *dir)
{
    int sv[2];
    for (int i = 0; i < 4; i++) {
        int flags = (i & 1 ? SOCK_CLOEXEC : 0) | (i & 2 ? SOCK_NONBLOCK : 0);
        CHECK(socketpair(AF_UNIX, SOCK_STREAM | flags, 0, sv) == 0, "socketpair flags %#x errno %d", flags, errno);
        for (int e = 0; e < 2; e++) {
            CHECK(fd_cloexec(sv[e]) == !!(flags & SOCK_CLOEXEC), "socketpair flags %#x end %d", flags, e);
            CHECK(fd_nonblock(sv[e]) == !!(flags & SOCK_NONBLOCK), "socketpair flags %#x end %d", flags, e);
        }
        if (self_path && i < 2) {
            int seen = child_sees_fd(sv[0]);
            CHECK(seen == !(flags & SOCK_CLOEXEC), "child sees socket: %d with flags %#x", seen, flags);
        }
        close(sv[0]);
        close(sv[1]);

        int fd = socket(AF_UNIX, SOCK_DGRAM | flags, 0);
        CHECK(fd >= 0, "socket flags %#x errno %d", flags, errno);
        if (fd >= 0) {
            CHECK(fd_cloexec(fd) == !!(flags & SOCK_CLOEXEC), "socket flags %#x", flags);
            CHECK(fd_nonblock(fd) == !!(flags & SOCK_NONBLOCK), "socket flags %#x", flags);
            close(fd);
        }

        /* Through a function pointer, as wayland's wl_socket: still the library's socket(). */
        int (*socket_fn)(int, int, int) = socket;
        fd = socket_fn(AF_UNIX, SOCK_STREAM | flags, 0);
        CHECK(fd >= 0, "socket by pointer flags %#x errno %d", flags, errno);
        if (fd >= 0) {
            CHECK(fd_cloexec(fd) == !!(flags & SOCK_CLOEXEC), "socket by pointer flags %#x", flags);
            CHECK(fd_nonblock(fd) == !!(flags & SOCK_NONBLOCK), "socket by pointer flags %#x", flags);
            close(fd);
        }
    }

    /* accept4 on a non-blocking listener: the accepted socket gets exactly the flags asked
     * for (Darwin's accept() would inherit O_NONBLOCK from the listener). */
    struct sockaddr_un sa = { .sun_family = AF_UNIX };
    snprintf(sa.sun_path, sizeof sa.sun_path, "%s/s", dir);
    unlink(sa.sun_path);
    int lfd = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    CHECK(lfd >= 0 && bind(lfd, (struct sockaddr *)&sa, sizeof sa) == 0 && listen(lfd, 4) == 0,
          "listen errno %d", errno);
    errno = 0;
    CHECK(accept4(lfd, NULL, NULL, 0) == -1 && (errno == EAGAIN || errno == EWOULDBLOCK),
          "accept4 with nothing pending errno %d", errno);
    for (int i = 0; i < 4; i++) {
        int flags = (i & 1 ? SOCK_CLOEXEC : 0) | (i & 2 ? SOCK_NONBLOCK : 0);
        int cfd = socket(AF_UNIX, SOCK_STREAM, 0);
        CHECK(connect(cfd, (struct sockaddr *)&sa, sizeof sa) == 0, "connect errno %d", errno);
        int afd = accept4(lfd, NULL, NULL, flags);
        CHECK(afd >= 0, "accept4 flags %#x errno %d", flags, errno);
        if (afd >= 0) {
            CHECK(fd_cloexec(afd) == !!(flags & SOCK_CLOEXEC), "accept4 flags %#x", flags);
            CHECK(fd_nonblock(afd) == !!(flags & SOCK_NONBLOCK), "accept4 flags %#x", flags);
            /* MSG_NOSIGNAL is native in the SDK: a send to a closed peer gives EPIPE, no SIGPIPE. */
            close(cfd);
            cfd = -1;
            errno = 0;
            ssize_t n = send(afd, "x", 1, MSG_NOSIGNAL);
            if (n == 1) /* the first send may still be buffered; the second sees the reset */
                n = send(afd, "x", 1, MSG_NOSIGNAL);
            CHECK(n == -1 && (errno == EPIPE || errno == ECONNRESET), "MSG_NOSIGNAL send %zd errno %d", n, errno);
            close(afd);
        }
        if (cfd >= 0)
            close(cfd);
    }
    errno = 0;
    CHECK(accept4(lfd, NULL, NULL, 0x40) == -1 && errno == EINVAL, "accept4 bad flag errno %d", errno);
    close(lfd);
    unlink(sa.sun_path);
}

/* ------------------------------------------------------------------ memfd_create */

static void test_memfd(void)
{
    const size_t size = 65536;
    int fd = memfd_create("xios-test", MFD_CLOEXEC | MFD_ALLOW_SEALING);
    CHECK(fd >= 0, "memfd_create errno %d", errno);
    if (fd < 0)
        return;
    CHECK(fd_cloexec(fd), "MFD_CLOEXEC");
    CHECK(ftruncate(fd, (off_t)size) == 0, "ftruncate errno %d", errno);
    struct stat st;
    CHECK(fstat(fd, &st) == 0 && st.st_size >= (off_t)size, "size %lld", (long long)st.st_size);
    char *a = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    char *b = mmap(NULL, size, PROT_READ, MAP_SHARED, fd, 0);
    CHECK(a != MAP_FAILED && b != MAP_FAILED, "mmap errno %d", errno);
    if (a != MAP_FAILED && b != MAP_FAILED) {
        strcpy(a + size - 16, "memfd ok");
        CHECK(strcmp(b + size - 16, "memfd ok") == 0, "second mapping sees the data");
        /* Not a check: whether the pages can be wired (owner answer 5, PipeWire MAP_LOCKED). */
        int r = mlock(a, size);
        printf("info: mlock(%zu bytes of a memfd mapping) -> %d errno %d (%s)\n", size, r,
               r ? errno : 0, r ? strerror(errno) : "ok");
        if (r == 0)
            munlock(a, size);
        munmap(a, size);
        munmap(b, size);
    }
    close(fd);

    fd = memfd_create("xios-test", 0);
    CHECK(fd >= 0 && !fd_cloexec(fd), "no MFD_CLOEXEC: fd %d cloexec %d", fd, fd >= 0 ? fd_cloexec(fd) : -1);
    if (fd >= 0 && self_path)
        CHECK(child_sees_fd(fd) == 1, "child sees a memfd without MFD_CLOEXEC");
    if (fd >= 0)
        close(fd);

    errno = 0;
    CHECK(memfd_create("xios-test", 0x100) == -1 && errno == EINVAL, "bad flag errno %d", errno);
}

int popen_other_file_close(FILE *fp); /* test-popen-other.c */
FILE *popen_other_file_open(const char *cmd, const char *mode);

static void test_popen(const char *dir)
{
    char buf[256] = "", path[512], cmd[700];
    FILE *fp, *fp2;
    int st;

    fp = popen("printf 'one two'; exit 3", "r");
    CHECK(fp != NULL, "errno %d", errno);
    if (fp == NULL)
        return;
    CHECK(fgets(buf, sizeof buf, fp) && strcmp(buf, "one two") == 0, "got '%s'", buf);
    st = pclose(fp);
    CHECK(WIFEXITED(st) && WEXITSTATUS(st) == 3, "status %x", st);

    snprintf(path, sizeof path, "%s/out", dir);
    snprintf(cmd, sizeof cmd, "cat > '%s'", path);
    fp = popen(cmd, "w");
    CHECK(fp != NULL && fputs("written", fp) >= 0, "errno %d", errno);
    CHECK(pclose(fp) == 0, "errno %d", errno);
    fp = fopen(path, "r");
    buf[0] = 0;
    CHECK(fp && fgets(buf, sizeof buf, fp) && strcmp(buf, "written") == 0, "got '%s'", buf);
    if (fp)
        fclose(fp);
    unlink(path);

    /* A later command must not hold an earlier one's pipe open: cat would never see EOF. */
    fp = popen("cat >/dev/null", "w");
    fp2 = popen("echo $$; exec sleep 20", "r");
    double t0 = now_ms();
    CHECK(pclose(fp) == 0, "errno %d", errno);
    CHECK(now_ms() - t0 < 5000, "the second command kept the first pipe open");
    /* The child reports its pid (exec keeps it), so this works with any popen. */
    long child = 0;
    CHECK(fp2 && fscanf(fp2, "%ld", &child) == 1 && child > 0, "no pid");
    if (child > 0)
        kill((pid_t)child, SIGTERM);
    st = pclose(fp2);
    CHECK(WIFSIGNALED(st) && WTERMSIG(st) == SIGTERM, "status %x", st);

    fp = popen("no-such-command-xc 2>/dev/null", "r");
    st = pclose(fp);
    CHECK(WIFEXITED(st) && WEXITSTATUS(st) == 127, "status %x", st);

    errno = 0;
    CHECK(popen("true", "x") == NULL && errno == EINVAL, "errno %d", errno);

    /* Opened in one source file, closed in another, both ways. */
    fp = popen("exit 4", "r");
    st = popen_other_file_close(fp);
    CHECK(WIFEXITED(st) && WEXITSTATUS(st) == 4, "status %x", st);
    fp = popen_other_file_open("exit 5", "r");
    st = pclose(fp);
    CHECK(WIFEXITED(st) && WEXITSTATUS(st) == 5, "status %x", st);

    /* stdin and stdout closed: the pipe lands on descriptors 0 and 1. */
    fflush(stdout);
    int in = dup(0), out = dup(1);
    close(0);
    close(1);
    fp = popen("echo low", "r");
    buf[0] = 0;
    int ok = fp && fgets(buf, sizeof buf, fp) != NULL;
    st = fp ? pclose(fp) : -1;
    dup2(in, 0);
    dup2(out, 1);
    close(in);
    close(out);
    CHECK(ok && strcmp(buf, "low\n") == 0 && st == 0, "got '%s' status %x", buf, st);
}

static void test_string(void)
{
    static const char s[] = "a:b:c";
    CHECK(strchrnul(s, ':') == s + 1, "first");
    CHECK(strchrnul(s, 'x') == s + 5, "missing -> NUL");
    CHECK(strchrnul(s, '\0') == s + 5, "NUL");
    CHECK(*strchrnul("", 'a') == '\0', "empty");
    CHECK(memrchr(s, ':', 5) == s + 3, "last");
    CHECK(memrchr(s, ':', 2) == s + 1, "within n");
    CHECK(memrchr(s, 'x', 5) == NULL, "missing");
    CHECK(memrchr(s, 'a', 0) == NULL, "n 0");
    CHECK(memrchr(s, 'a', 5) == s, "at start");
    CHECK(memrchr("\xff\x01", 0xff, 2) != NULL, "high byte");
    char secret[16];
    memset(secret, 'x', sizeof secret);
    explicit_bzero(secret, sizeof secret);
    int zero = 1;
    for (size_t i = 0; i < sizeof secret; i++)
        zero &= secret[i] == 0;
    CHECK(zero, "not cleared");
    explicit_bzero(secret, 0);
}

static void test_random(void)
{
    unsigned char a[64], b[64], big[4096];
    memset(a, 0, sizeof a);
    memset(b, 0, sizeof b);
    CHECK(getrandom(a, sizeof a, 0) == (ssize_t)sizeof a, "full read");
    CHECK(getrandom(b, sizeof b, GRND_NONBLOCK) == (ssize_t)sizeof b, "nonblock");
    CHECK(memcmp(a, b, sizeof a) != 0, "two reads equal");
    CHECK(getrandom(a, 0, 0) == 0, "zero length");
    CHECK(getrandom(big, sizeof big, 0) == (ssize_t)sizeof big, "4096 bytes");
    errno = 0;
    CHECK(getrandom(a, 1, 0x100) == -1 && errno == EINVAL, "bad flag errno %d", errno);
}

static void test_poll(void)
{
    int p[2];
    CHECK(pipe(p) == 0, "pipe");
    struct pollfd f = { .fd = p[0], .events = POLLIN };
    struct timespec ts = { 0, 30 * 1000000L };
    double t0 = now_ms();
    CHECK(ppoll(&f, 1, &ts, NULL) == 0, "timeout");
    CHECK(now_ms() - t0 >= 29, "returned early: %.1f ms", now_ms() - t0);
    CHECK(write(p[1], "x", 1) == 1, "write");
    CHECK(ppoll(&f, 1, NULL, NULL) == 1 && (f.revents & POLLIN), "ready, no timeout");
    struct timespec zero = { 0, 0 };
    sigset_t block, before, after;
    sigemptyset(&block);
    sigaddset(&block, SIGUSR2);
    pthread_sigmask(SIG_SETMASK, NULL, &before);
    CHECK(ppoll(&f, 1, &zero, &block) == 1, "with a mask");
    pthread_sigmask(SIG_SETMASK, NULL, &after);
    CHECK(sigismember(&after, SIGUSR2) == sigismember(&before, SIGUSR2), "mask not restored");
    struct timespec bad = { 0, 1000000000L };
    errno = 0;
    CHECK(ppoll(&f, 1, &bad, NULL) == -1 && errno == EINVAL, "bad timeout errno %d", errno);
    close(p[0]);
    close(p[1]);
}

static void test_endian(void)
{
    CHECK(__BYTE_ORDER == __LITTLE_ENDIAN && BYTE_ORDER == LITTLE_ENDIAN, "byte order");
    CHECK(htobe16(0x1234) == 0x3412 && be16toh(0x3412) == 0x1234, "16 be");
    CHECK(htole32(0x12345678u) == 0x12345678u && le32toh(0x12345678u) == 0x12345678u, "32 le");
    CHECK(htobe64(0x0102030405060708ull) == 0x0807060504030201ull, "64 be");
    CHECK(bswap_16(0xabcd) == 0xcdab && bswap_32(0x11223344u) == 0x44332211u, "bswap 16 32");
    CHECK(bswap_64(0x0102030405060708ull) == 0x0807060504030201ull, "bswap 64");
}

int main(int argc, char **argv)
{
    if (argc == 3 && strcmp(argv[1], "fdcheck") == 0)
        return fcntl(atoi(argv[2]), F_GETFD) == -1 ? 1 : 0;

    static char exe[PATH_MAX];
#ifdef __APPLE__
    uint32_t sz = sizeof exe;
    if (_NSGetExecutablePath(exe, &sz) == 0)
        self_path = exe;
#else
    ssize_t l = readlink("/proc/self/exe", exe, sizeof exe - 1);
    if (l > 0) { exe[l] = 0; self_path = exe; }
#endif
    char tmpdir[256];
    snprintf(tmpdir, sizeof tmpdir, "%s", argc > 1 ? argv[1] : "/tmp");
    snprintf(tmpdir + strlen(tmpdir), sizeof tmpdir - strlen(tmpdir), "/xc-glob-%d", (int)getpid());
    mkdir(tmpdir, 0700);
    if (getenv("HOME") == NULL)
        setenv("HOME", "/var/mobile", 1);

    test_pipe2();
    test_reallocarray();
    test_threads();
    test_uchar();
    test_wordexp(tmpdir);
    test_timers();
    test_semaphore();
    test_socket(tmpdir);
    test_memfd();
    test_popen(tmpdir);
    test_string();
    test_random();
    test_poll();
    test_endian();
    rmdir(tmpdir);

    printf("%s: %d checks, %d failed (%s)\n", argv[0], checks, failures,
           XIOS_ONLY ? "xios-compat" : "native libc");
    return failures != 0;
}
