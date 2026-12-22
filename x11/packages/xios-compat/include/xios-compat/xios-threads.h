/* xios-threads.h: C11 <threads.h> for iOS, whose SDKs (16.5 and 27.2) have no <threads.h> and
 * whose libSystem exports none of thrd_*, mtx_*, cnd_*, call_once or tss_* (iOS 16.6).
 *
 * Part of xios-compat. Over pthreads; the functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h).
 * Use it as `#include <xios-compat/xios-threads.h>`, or put .../include/xios-compat/std on the
 * include path so that an unpatched `#include <threads.h>` lands here.
 *
 * Names: everything is defined as xios_<name> and the standard name is a macro for it. If a
 * future SDK ships <threads.h>, it is included first, so its declarations are parsed before the
 * macros exist and do not clash; calls still go to these functions, which is what an iOS 16
 * target needs, since the SDK would only declare them available on a later iOS.
 *
 * Off (the real header is used) on non-Apple targets and when XIOS_COMPAT_NATIVE_THREADS is
 * defined, for a deployment target whose libSystem has the functions.
 *
 * Differences from a native implementation:
 *  - mtx_timedlock polls (trylock, then sleeps up to 1 ms) because iOS has no
 *    pthread_mutex_timedlock. Fine for the rare use it gets; not a fair lock.
 *  - thrd_create allocates a small block to carry the start routine; thrd_nomem if that fails.
 *  - timeouts are TIME_UTC (CLOCK_REALTIME) absolute times, as C11 says. */
#ifndef XIOS_COMPAT_THREADS_H
#define XIOS_COMPAT_THREADS_H

#if !defined(__APPLE__) || defined(XIOS_COMPAT_NATIVE_THREADS)
#  include <threads.h>
#else

#if defined(__has_include)
#  if __has_include(<threads.h>)
#    include <threads.h>
#  endif
#endif

#include <pthread.h>
#include <sched.h>
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    xios_thrd_success  = 0,
    xios_thrd_busy     = 1,
    xios_thrd_error    = 2,
    xios_thrd_nomem    = 3,
    xios_thrd_timedout = 4
};
enum {
    xios_mtx_plain     = 0,
    xios_mtx_recursive = 1,
    xios_mtx_timed     = 2
};

typedef pthread_t xios_thrd_t;
typedef int (*xios_thrd_start_t)(void *);
typedef pthread_mutex_t xios_mtx_t;
typedef pthread_cond_t xios_cnd_t;
typedef pthread_key_t xios_tss_t;
typedef void (*xios_tss_dtor_t)(void *);
typedef pthread_once_t xios_once_flag;

#define XIOS_ONCE_FLAG_INIT PTHREAD_ONCE_INIT
#define XIOS_TSS_DTOR_ITERATIONS PTHREAD_DESTRUCTOR_ITERATIONS

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

static inline int xios_threads_err(int e)
{
    switch (e) {
    case 0: return xios_thrd_success;
    case ENOMEM: case EAGAIN: return xios_thrd_nomem;
    case EBUSY: return xios_thrd_busy;
    case ETIMEDOUT: return xios_thrd_timedout;
    default: return xios_thrd_error;
    }
}

/* ---- threads ---- */

struct xios_thrd_start_box { xios_thrd_start_t func; void *arg; };

/* The C11 start routine returns int and pthreads wants void *(*)(void *): calling one through a
 * pointer of the other type is undefined behaviour (the old per-port copies did that), so a
 * trampoline carries the routine and turns its int into the thread's exit value. */
static inline void *xios_thrd_trampoline(void *p)
{
    struct xios_thrd_start_box box = *(struct xios_thrd_start_box *)p;
    free(p);
    return (void *)(intptr_t)box.func(box.arg);
}

XIOS_COMPAT_API int xios_thrd_create(xios_thrd_t *thr, xios_thrd_start_t func, void *arg)
{
    struct xios_thrd_start_box *box =
        (struct xios_thrd_start_box *)malloc(sizeof(struct xios_thrd_start_box));
    if (box == NULL)
        return xios_thrd_nomem;
    box->func = func;
    box->arg = arg;
    int e = pthread_create(thr, NULL, xios_thrd_trampoline, box);
    if (e != 0) {
        free(box);
        return e == EAGAIN || e == ENOMEM ? xios_thrd_nomem : xios_thrd_error;
    }
    return xios_thrd_success;
}

XIOS_COMPAT_API xios_thrd_t xios_thrd_current(void) { return pthread_self(); }
XIOS_COMPAT_API int xios_thrd_equal(xios_thrd_t a, xios_thrd_t b) { return pthread_equal(a, b); }
XIOS_COMPAT_API int xios_thrd_detach(xios_thrd_t t)
{
    return pthread_detach(t) == 0 ? xios_thrd_success : xios_thrd_error;
}

XIOS_COMPAT_API int xios_thrd_join(xios_thrd_t t, int *res)
{
    void *ret = NULL;
    if (pthread_join(t, &ret) != 0)
        return xios_thrd_error;
    if (res)
        *res = (int)(intptr_t)ret;
    return xios_thrd_success;
}

#if defined(__cplusplus) && __cplusplus >= 201103L
[[noreturn]]
#elif defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Noreturn
#endif
XIOS_COMPAT_API void xios_thrd_exit(int res)
{
    pthread_exit((void *)(intptr_t)res);
}

/* 0 when the time elapsed, -1 when a signal interrupted it (remaining filled in), another
 * negative value on error: C11 7.26.5.7. */
XIOS_COMPAT_API int xios_thrd_sleep(const struct timespec *duration, struct timespec *remaining)
{
    if (nanosleep(duration, remaining) == 0)
        return 0;
    return errno == EINTR ? -1 : -2;
}

XIOS_COMPAT_API void xios_thrd_yield(void) { sched_yield(); }

/* ---- mutexes ---- */

XIOS_COMPAT_API int xios_mtx_init(xios_mtx_t *m, int type)
{
    int kind = type & ~xios_mtx_recursive;
    if (kind != xios_mtx_plain && kind != xios_mtx_timed)
        return xios_thrd_error;
    if (!(type & xios_mtx_recursive))
        return pthread_mutex_init(m, NULL) == 0 ? xios_thrd_success : xios_thrd_error;

    pthread_mutexattr_t a;
    if (pthread_mutexattr_init(&a) != 0)
        return xios_thrd_error;
    int e = pthread_mutexattr_settype(&a, PTHREAD_MUTEX_RECURSIVE);
    if (e == 0)
        e = pthread_mutex_init(m, &a);
    pthread_mutexattr_destroy(&a);
    return e == 0 ? xios_thrd_success : xios_thrd_error;
}

XIOS_COMPAT_API void xios_mtx_destroy(xios_mtx_t *m) { pthread_mutex_destroy(m); }
XIOS_COMPAT_API int xios_mtx_lock(xios_mtx_t *m)
{
    return pthread_mutex_lock(m) == 0 ? xios_thrd_success : xios_thrd_error;
}
XIOS_COMPAT_API int xios_mtx_unlock(xios_mtx_t *m)
{
    return pthread_mutex_unlock(m) == 0 ? xios_thrd_success : xios_thrd_error;
}
/* thrd_busy only when the mutex is held; any other failure is thrd_error. */
XIOS_COMPAT_API int xios_mtx_trylock(xios_mtx_t *m)
{
    int e = pthread_mutex_trylock(m);
    return e == 0 ? xios_thrd_success : e == EBUSY ? xios_thrd_busy : xios_thrd_error;
}

XIOS_COMPAT_API int xios_mtx_timedlock(xios_mtx_t *m, const struct timespec *deadline)
{
    for (;;) {
        int e = pthread_mutex_trylock(m);
        if (e == 0)
            return xios_thrd_success;
        if (e != EBUSY)
            return xios_thrd_error;

        struct timespec now;
        if (clock_gettime(CLOCK_REALTIME, &now) != 0)
            return xios_thrd_error;
        if (now.tv_sec > deadline->tv_sec ||
            (now.tv_sec == deadline->tv_sec && now.tv_nsec >= deadline->tv_nsec))
            return xios_thrd_timedout;

        long long left = (long long)(deadline->tv_sec - now.tv_sec) * 1000000000LL +
                         (deadline->tv_nsec - now.tv_nsec);
        struct timespec nap = { 0, left < 1000000LL ? (long)left : 1000000L };
        nanosleep(&nap, NULL);
    }
}

/* ---- condition variables ---- */

XIOS_COMPAT_API int xios_cnd_init(xios_cnd_t *c)
{
    int e = pthread_cond_init(c, NULL);
    return e == 0 ? xios_thrd_success : e == ENOMEM ? xios_thrd_nomem : xios_thrd_error;
}
XIOS_COMPAT_API void xios_cnd_destroy(xios_cnd_t *c) { pthread_cond_destroy(c); }
XIOS_COMPAT_API int xios_cnd_signal(xios_cnd_t *c)
{
    return pthread_cond_signal(c) == 0 ? xios_thrd_success : xios_thrd_error;
}
XIOS_COMPAT_API int xios_cnd_broadcast(xios_cnd_t *c)
{
    return pthread_cond_broadcast(c) == 0 ? xios_thrd_success : xios_thrd_error;
}
XIOS_COMPAT_API int xios_cnd_wait(xios_cnd_t *c, xios_mtx_t *m)
{
    return pthread_cond_wait(c, m) == 0 ? xios_thrd_success : xios_thrd_error;
}
/* Darwin's pthread_cond_timedwait takes a CLOCK_REALTIME deadline, which is TIME_UTC. */
XIOS_COMPAT_API int xios_cnd_timedwait(xios_cnd_t *c, xios_mtx_t *m, const struct timespec *deadline)
{
    int e = pthread_cond_timedwait(c, m, deadline);
    return e == 0 ? xios_thrd_success : e == ETIMEDOUT ? xios_thrd_timedout : xios_thrd_error;
}

/* ---- call_once and thread-specific storage ---- */

XIOS_COMPAT_API void xios_call_once(xios_once_flag *flag, void (*func)(void))
{
    pthread_once(flag, func);
}

XIOS_COMPAT_API int xios_tss_create(xios_tss_t *key, xios_tss_dtor_t dtor)
{
    return pthread_key_create(key, dtor) == 0 ? xios_thrd_success : xios_thrd_error;
}
XIOS_COMPAT_API void *xios_tss_get(xios_tss_t key) { return pthread_getspecific(key); }
XIOS_COMPAT_API int xios_tss_set(xios_tss_t key, void *val)
{
    return pthread_setspecific(key, val) == 0 ? xios_thrd_success : xios_thrd_error;
}
XIOS_COMPAT_API void xios_tss_delete(xios_tss_t key) { pthread_key_delete(key); }

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_thrd_create(xios_thrd_t *thr, xios_thrd_start_t func, void *arg);
XIOS_COMPAT_API xios_thrd_t xios_thrd_current(void);
XIOS_COMPAT_API int xios_thrd_equal(xios_thrd_t a, xios_thrd_t b);
XIOS_COMPAT_API int xios_thrd_detach(xios_thrd_t t);
XIOS_COMPAT_API int xios_thrd_join(xios_thrd_t t, int *res);
#if defined(__cplusplus) && __cplusplus >= 201103L
[[noreturn]]
#elif defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Noreturn
#endif
XIOS_COMPAT_API void xios_thrd_exit(int res);
XIOS_COMPAT_API int xios_thrd_sleep(const struct timespec *duration, struct timespec *remaining);
XIOS_COMPAT_API void xios_thrd_yield(void);
XIOS_COMPAT_API int xios_mtx_init(xios_mtx_t *m, int type);
XIOS_COMPAT_API void xios_mtx_destroy(xios_mtx_t *m);
XIOS_COMPAT_API int xios_mtx_lock(xios_mtx_t *m);
XIOS_COMPAT_API int xios_mtx_unlock(xios_mtx_t *m);
XIOS_COMPAT_API int xios_mtx_trylock(xios_mtx_t *m);
XIOS_COMPAT_API int xios_mtx_timedlock(xios_mtx_t *m, const struct timespec *deadline);
XIOS_COMPAT_API int xios_cnd_init(xios_cnd_t *c);
XIOS_COMPAT_API void xios_cnd_destroy(xios_cnd_t *c);
XIOS_COMPAT_API int xios_cnd_signal(xios_cnd_t *c);
XIOS_COMPAT_API int xios_cnd_broadcast(xios_cnd_t *c);
XIOS_COMPAT_API int xios_cnd_wait(xios_cnd_t *c, xios_mtx_t *m);
XIOS_COMPAT_API int xios_cnd_timedwait(xios_cnd_t *c, xios_mtx_t *m, const struct timespec *deadline);
XIOS_COMPAT_API void xios_call_once(xios_once_flag *flag, void (*func)(void));
XIOS_COMPAT_API int xios_tss_create(xios_tss_t *key, xios_tss_dtor_t dtor);
XIOS_COMPAT_API void *xios_tss_get(xios_tss_t key);
XIOS_COMPAT_API int xios_tss_set(xios_tss_t key, void *val);
XIOS_COMPAT_API void xios_tss_delete(xios_tss_t key);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#ifdef __cplusplus
}
#endif

/* ---- the standard names ---- */
#define thrd_success  xios_thrd_success
#define thrd_busy     xios_thrd_busy
#define thrd_error    xios_thrd_error
#define thrd_nomem    xios_thrd_nomem
#define thrd_timedout xios_thrd_timedout
#define mtx_plain     xios_mtx_plain
#define mtx_recursive xios_mtx_recursive
#define mtx_timed     xios_mtx_timed

#define thrd_t        xios_thrd_t
#define thrd_start_t  xios_thrd_start_t
#define mtx_t         xios_mtx_t
#define cnd_t         xios_cnd_t
#define tss_t         xios_tss_t
#define tss_dtor_t    xios_tss_dtor_t
#define once_flag     xios_once_flag
#undef ONCE_FLAG_INIT
#define ONCE_FLAG_INIT XIOS_ONCE_FLAG_INIT
#undef TSS_DTOR_ITERATIONS
#define TSS_DTOR_ITERATIONS XIOS_TSS_DTOR_ITERATIONS

#define thrd_create   xios_thrd_create
#define thrd_current  xios_thrd_current
#define thrd_equal    xios_thrd_equal
#define thrd_detach   xios_thrd_detach
#define thrd_join     xios_thrd_join
#define thrd_exit     xios_thrd_exit
#define thrd_sleep    xios_thrd_sleep
#define thrd_yield    xios_thrd_yield
#define mtx_init      xios_mtx_init
#define mtx_destroy   xios_mtx_destroy
#define mtx_lock      xios_mtx_lock
#define mtx_trylock   xios_mtx_trylock
#define mtx_timedlock xios_mtx_timedlock
#define mtx_unlock    xios_mtx_unlock
#define cnd_init      xios_cnd_init
#define cnd_destroy   xios_cnd_destroy
#define cnd_signal    xios_cnd_signal
#define cnd_broadcast xios_cnd_broadcast
#define cnd_wait      xios_cnd_wait
#define cnd_timedwait xios_cnd_timedwait
#define call_once     xios_call_once
#define tss_create    xios_tss_create
#define tss_get       xios_tss_get
#define tss_set       xios_tss_set
#define tss_delete    xios_tss_delete

/* C11 <threads.h> defines thread_local; C23 and C++ have it as a keyword. */
#if !defined(__cplusplus) && !defined(thread_local) && \
    (!defined(__STDC_VERSION__) || __STDC_VERSION__ < 202311L)
#  define thread_local _Thread_local
#endif

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_THREADS */
#endif /* XIOS_COMPAT_THREADS_H */
