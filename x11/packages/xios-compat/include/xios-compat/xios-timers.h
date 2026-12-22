/* xios-timers.h: POSIX interval-timer types and timer_create() for iOS.
 *
 * Part of xios-compat. The functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h).
 *
 * What iOS lacks: <time.h> has no struct itimerspec, no timer_t and no TIMER_ABSTIME, and
 * libSystem has no timer_create/timer_settime/timer_gettime/timer_delete/timer_getoverrun
 * (iOS 16.6; the 27.2 SDK has none of them either). Most ports only need the struct, because
 * epoll-shim's <sys/timerfd.h> declares timerfd_settime() with a forward-declared
 * struct itimerspec; the layout here is the POSIX one epoll-shim uses.
 *
 * The struct is defined unless __itimerspec_defined is set (glibc's guard, also set by the
 * older per-port copies) or XIOS_COMPAT_HAVE_ITIMERSPEC is defined. Define it before including
 * this header if a newer SDK provides the struct.
 *
 * The timer_* functions are emulated with one pthread per timer that sleeps on a condition
 * variable. Supported notifications: SIGEV_THREAD (the function is called on the timer's
 * thread; sigev_notify_attributes is ignored), SIGEV_SIGNAL (kill(getpid(), signo), so the
 * signal goes to the process, as POSIX says; si_value is not delivered) and SIGEV_NONE.
 * Clocks: CLOCK_REALTIME and CLOCK_MONOTONIC. Relative times are measured on CLOCK_MONOTONIC
 * whichever clock was asked for, so a wall-clock step does not move a relative timer;
 * TIMER_ABSTIME deadlines are taken on the clock given. Overruns are not counted
 * (timer_getoverrun returns 0). timer_delete() from inside the timer's own SIGEV_THREAD
 * function is allowed (the thread detaches and frees the timer when the callback returns).
 * Off on non-Apple targets and with XIOS_COMPAT_NATIVE_TIMERS. */
#ifndef XIOS_COMPAT_TIMERS_H
#define XIOS_COMPAT_TIMERS_H

#include <time.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_HAVE_ITIMERSPEC) && !defined(__itimerspec_defined)
#define __itimerspec_defined 1
struct itimerspec {
    struct timespec it_interval;
    struct timespec it_value;
};
#endif

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_TIMERS)

#include <pthread.h>
#include <signal.h>
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>

#ifndef TIMER_ABSTIME
#define TIMER_ABSTIME 1
#endif

#ifdef __cplusplus
extern "C" {
#endif

struct xios_timer {
    pthread_mutex_t lock;
    pthread_cond_t wake;
    pthread_t thread;
    clockid_t clock;
    int notify;                     /* SIGEV_NONE, SIGEV_SIGNAL or SIGEV_THREAD */
    int signo;
    void (*func)(union sigval);
    union sigval value;
    struct timespec interval;
    uint64_t due;                   /* CLOCK_MONOTONIC ns; 0 = disarmed */
    int stop;
    int in_callback;
    int delete_in_callback;
};
typedef struct xios_timer *xios_timer_t;

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

static inline uint64_t xios_timer_ts_ns(const struct timespec *ts)
{
    return (uint64_t)ts->tv_sec * 1000000000ull + (uint64_t)ts->tv_nsec;
}

static inline uint64_t xios_timer_now(clockid_t clock)
{
    struct timespec ts;
    clock_gettime(clock, &ts);
    return xios_timer_ts_ns(&ts);
}

static inline void xios_timer_ns_ts(uint64_t ns, struct timespec *ts)
{
    ts->tv_sec = (time_t)(ns / 1000000000ull);
    ts->tv_nsec = (long)(ns % 1000000000ull);
}

static inline void xios_timer_free(struct xios_timer *t)
{
    pthread_mutex_destroy(&t->lock);
    pthread_cond_destroy(&t->wake);
    free(t);
}

static inline void *xios_timer_thread(void *arg)
{
    struct xios_timer *t = (struct xios_timer *)arg;
    pthread_mutex_lock(&t->lock);
    while (!t->stop) {
        if (t->due == 0) {
            pthread_cond_wait(&t->wake, &t->lock);
            continue;
        }
        uint64_t now = xios_timer_now(CLOCK_MONOTONIC);
        if (now < t->due) {
            struct timespec rel;
            xios_timer_ns_ts(t->due - now, &rel);
            /* Relative wait: immune to wall-clock steps. */
            pthread_cond_timedwait_relative_np(&t->wake, &t->lock, &rel);
            continue;
        }

        /* Expired: re-arm or disarm before notifying. */
        uint64_t iv = xios_timer_ts_ns(&t->interval);
        if (iv != 0) {
            uint64_t next = t->due + iv;
            if (next <= now)                    /* missed periods are skipped, not queued */
                next = now + iv - (now - t->due) % iv;
            t->due = next;
        } else {
            t->due = 0;
        }

        int notify = t->notify, signo = t->signo;
        void (*func)(union sigval) = t->func;
        union sigval value = t->value;
        t->in_callback = 1;
        pthread_mutex_unlock(&t->lock);
        if (notify == SIGEV_THREAD && func != NULL)
            func(value);
        else if (notify == SIGEV_SIGNAL)
            kill(getpid(), signo);
        pthread_mutex_lock(&t->lock);
        t->in_callback = 0;
        if (t->delete_in_callback) {
            pthread_mutex_unlock(&t->lock);
            xios_timer_free(t);
            return NULL;
        }
    }
    pthread_mutex_unlock(&t->lock);
    return NULL;
}

XIOS_COMPAT_API int xios_timer_create(clockid_t clock, struct sigevent *ev, xios_timer_t *out)
{
    if (clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC) {
        errno = EINVAL;
        return -1;
    }
    int notify = ev != NULL ? ev->sigev_notify : SIGEV_SIGNAL;
    if (notify != SIGEV_NONE && notify != SIGEV_SIGNAL && notify != SIGEV_THREAD) {
        errno = EINVAL;
        return -1;
    }
    if (notify == SIGEV_SIGNAL && ev != NULL && (ev->sigev_signo <= 0 || ev->sigev_signo >= NSIG)) {
        errno = EINVAL;
        return -1;
    }

    struct xios_timer *t = (struct xios_timer *)calloc(1, sizeof(*t));
    if (t == NULL) {
        errno = EAGAIN;
        return -1;
    }
    t->clock = clock;
    t->notify = notify;
    t->signo = ev != NULL ? ev->sigev_signo : SIGALRM;
    if (ev != NULL) {
        t->func = ev->sigev_notify_function;
        t->value = ev->sigev_value;
    } else {
        t->value.sival_ptr = t;
    }
    if (pthread_mutex_init(&t->lock, NULL) != 0) {
        free(t);
        errno = EAGAIN;
        return -1;
    }
    if (pthread_cond_init(&t->wake, NULL) != 0) {
        pthread_mutex_destroy(&t->lock);
        free(t);
        errno = EAGAIN;
        return -1;
    }
    int e = pthread_create(&t->thread, NULL, xios_timer_thread, t);
    if (e != 0) {
        xios_timer_free(t);
        errno = EAGAIN;
        return -1;
    }
    *out = t;
    return 0;
}

static inline void xios_timer_remaining(const struct xios_timer *t, struct itimerspec *cur)
{
    cur->it_interval = t->interval;
    if (t->due == 0) {
        cur->it_value.tv_sec = 0;
        cur->it_value.tv_nsec = 0;
    } else {
        uint64_t now = xios_timer_now(CLOCK_MONOTONIC);
        uint64_t left = t->due > now ? t->due - now : 1;  /* armed: never report 0 */
        xios_timer_ns_ts(left, &cur->it_value);
    }
}

static inline int xios_timer_valid_ts(const struct timespec *ts)
{
    return ts->tv_sec >= 0 && ts->tv_nsec >= 0 && ts->tv_nsec < 1000000000L;
}

XIOS_COMPAT_API int xios_timer_settime(xios_timer_t t, int flags, const struct itimerspec *nv,
                                     struct itimerspec *ov)
{
    if (t == NULL || nv == NULL || !xios_timer_valid_ts(&nv->it_value) ||
        !xios_timer_valid_ts(&nv->it_interval)) {
        errno = EINVAL;
        return -1;
    }
    pthread_mutex_lock(&t->lock);
    if (ov != NULL)
        xios_timer_remaining(t, ov);
    uint64_t value = xios_timer_ts_ns(&nv->it_value);
    uint64_t now = xios_timer_now(CLOCK_MONOTONIC);
    if (value == 0) {
        t->due = 0;
    } else if (flags & TIMER_ABSTIME) {
        uint64_t clock_now = xios_timer_now(t->clock);
        t->due = value > clock_now ? now + (value - clock_now) : now;
        if (t->due == 0)
            t->due = 1;
    } else {
        t->due = now + value;
    }
    t->interval = nv->it_interval;
    if (t->due == 0)
        t->interval.tv_sec = 0, t->interval.tv_nsec = 0;
    pthread_cond_signal(&t->wake);
    pthread_mutex_unlock(&t->lock);
    return 0;
}

XIOS_COMPAT_API int xios_timer_gettime(xios_timer_t t, struct itimerspec *cur)
{
    if (t == NULL || cur == NULL) {
        errno = EINVAL;
        return -1;
    }
    pthread_mutex_lock(&t->lock);
    xios_timer_remaining(t, cur);
    pthread_mutex_unlock(&t->lock);
    return 0;
}

XIOS_COMPAT_API int xios_timer_getoverrun(xios_timer_t t)
{
    if (t == NULL) {
        errno = EINVAL;
        return -1;
    }
    return 0;
}

XIOS_COMPAT_API int xios_timer_delete(xios_timer_t t)
{
    if (t == NULL) {
        errno = EINVAL;
        return -1;
    }
    pthread_mutex_lock(&t->lock);
    t->stop = 1;
    t->due = 0;
    if (t->in_callback && pthread_equal(pthread_self(), t->thread)) {
        /* Called from the timer's own callback: the thread frees it on return. */
        t->delete_in_callback = 1;
        pthread_detach(t->thread);
        pthread_mutex_unlock(&t->lock);
        return 0;
    }
    pthread_cond_signal(&t->wake);
    pthread_mutex_unlock(&t->lock);
    pthread_join(t->thread, NULL);
    xios_timer_free(t);
    return 0;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_timer_create(clockid_t clock, struct sigevent *ev, xios_timer_t *out);
XIOS_COMPAT_API int xios_timer_settime(xios_timer_t t, int flags, const struct itimerspec *nv,
                                     struct itimerspec *ov);
XIOS_COMPAT_API int xios_timer_gettime(xios_timer_t t, struct itimerspec *cur);
XIOS_COMPAT_API int xios_timer_getoverrun(xios_timer_t t);
XIOS_COMPAT_API int xios_timer_delete(xios_timer_t t);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#ifdef __cplusplus
}
#endif

#define timer_t           xios_timer_t
#define timer_create      xios_timer_create
#define timer_settime     xios_timer_settime
#define timer_gettime     xios_timer_gettime
#define timer_getoverrun  xios_timer_getoverrun
#define timer_delete      xios_timer_delete

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_TIMERS */
#endif /* XIOS_COMPAT_TIMERS_H */
