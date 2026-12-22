/* xios-semaphore.h: unnamed POSIX semaphores for iOS, where sem_init() exists but fails with
 * ENOSYS for pshared 0 and 1 (iOS 16.6). Named semaphores (sem_open) work and are not touched
 * by this header, but see the warning below.
 *
 * Part of xios-compat; the shared successor of x11/linux-build/recipes/xios-semaphore.h
 * (foot, fuzzel). Over a pthread mutex and condition variable;
 * the functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h).
 * The real <semaphore.h> is read first, then sem_t and the sem_* calls below become macros for
 * the xios_ versions. Process-private only: pshared != 0 fails with ENOSYS.
 *
 * Warning: because sem_t is renamed, a file that uses this header cannot also use sem_open()
 * (which returns the real sem_t). That is why the umbrella xios-compat.h does not include it:
 * include it only where unnamed semaphores are wanted. Off on non-Apple targets and with
 * XIOS_COMPAT_NATIVE_SEMAPHORE. */
#ifndef XIOS_COMPAT_SEMAPHORE_H
#define XIOS_COMPAT_SEMAPHORE_H

#include <semaphore.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_SEMAPHORE)

#include <pthread.h>
#include <errno.h>
#include <limits.h>
#include <time.h>

#ifndef SEM_VALUE_MAX
#define SEM_VALUE_MAX INT_MAX
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    pthread_mutex_t lock;
    pthread_cond_t nonzero;
    unsigned int value;
} xios_sem_t;

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

XIOS_COMPAT_API int xios_sem_init(xios_sem_t *s, int pshared, unsigned int value)
{
    if (pshared) { errno = ENOSYS; return -1; }
    if (value > (unsigned int)SEM_VALUE_MAX) { errno = EINVAL; return -1; }
    int err = pthread_mutex_init(&s->lock, NULL);
    if (err != 0) { errno = err; return -1; }
    if ((err = pthread_cond_init(&s->nonzero, NULL)) != 0) {
        pthread_mutex_destroy(&s->lock);
        errno = err;
        return -1;
    }
    s->value = value;
    return 0;
}

XIOS_COMPAT_API int xios_sem_destroy(xios_sem_t *s)
{
    pthread_cond_destroy(&s->nonzero);
    pthread_mutex_destroy(&s->lock);
    return 0;
}

XIOS_COMPAT_API int xios_sem_post(xios_sem_t *s)
{
    pthread_mutex_lock(&s->lock);
    if (s->value >= (unsigned int)SEM_VALUE_MAX) {
        pthread_mutex_unlock(&s->lock);
        errno = EOVERFLOW;
        return -1;
    }
    s->value++;
    /* Signal with the lock held: a waiter may destroy the semaphore once it has it. */
    pthread_cond_signal(&s->nonzero);
    pthread_mutex_unlock(&s->lock);
    return 0;
}

XIOS_COMPAT_API int xios_sem_wait(xios_sem_t *s)
{
    pthread_mutex_lock(&s->lock);
    while (s->value == 0)
        pthread_cond_wait(&s->nonzero, &s->lock);
    s->value--;
    pthread_mutex_unlock(&s->lock);
    return 0;
}

XIOS_COMPAT_API int xios_sem_trywait(xios_sem_t *s)
{
    pthread_mutex_lock(&s->lock);
    if (s->value == 0) {
        pthread_mutex_unlock(&s->lock);
        errno = EAGAIN;
        return -1;
    }
    s->value--;
    pthread_mutex_unlock(&s->lock);
    return 0;
}

/* Deadline on CLOCK_REALTIME, as POSIX says. iOS has no sem_timedwait at all. */
XIOS_COMPAT_API int xios_sem_timedwait(xios_sem_t *s, const struct timespec *deadline)
{
    if (deadline->tv_nsec < 0 || deadline->tv_nsec >= 1000000000L) { errno = EINVAL; return -1; }
    pthread_mutex_lock(&s->lock);
    while (s->value == 0) {
        int e = pthread_cond_timedwait(&s->nonzero, &s->lock, deadline);
        if (e == ETIMEDOUT && s->value == 0) {
            pthread_mutex_unlock(&s->lock);
            errno = ETIMEDOUT;
            return -1;
        }
    }
    s->value--;
    pthread_mutex_unlock(&s->lock);
    return 0;
}

XIOS_COMPAT_API int xios_sem_getvalue(xios_sem_t *s, int *out)
{
    pthread_mutex_lock(&s->lock);
    *out = (int)s->value;
    pthread_mutex_unlock(&s->lock);
    return 0;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_sem_init(xios_sem_t *s, int pshared, unsigned int value);
XIOS_COMPAT_API int xios_sem_destroy(xios_sem_t *s);
XIOS_COMPAT_API int xios_sem_post(xios_sem_t *s);
XIOS_COMPAT_API int xios_sem_wait(xios_sem_t *s);
XIOS_COMPAT_API int xios_sem_trywait(xios_sem_t *s);
XIOS_COMPAT_API int xios_sem_timedwait(xios_sem_t *s, const struct timespec *deadline);
XIOS_COMPAT_API int xios_sem_getvalue(xios_sem_t *s, int *out);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#ifdef __cplusplus
}
#endif

#define sem_t xios_sem_t
#define sem_init xios_sem_init
#define sem_destroy xios_sem_destroy
#define sem_post xios_sem_post
#define sem_wait xios_sem_wait
#define sem_trywait xios_sem_trywait
#define sem_timedwait xios_sem_timedwait
#define sem_getvalue xios_sem_getvalue

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_SEMAPHORE */
#endif /* XIOS_COMPAT_SEMAPHORE_H */
