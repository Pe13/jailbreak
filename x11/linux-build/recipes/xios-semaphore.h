/* Unnamed POSIX semaphores for iOS, where sem_init() exists but fails with ENOSYS.
 * Force-include it (foot, fuzzel): the real <semaphore.h> is read first, then its names are
 * replaced. Process-private only, and only the calls those programs use. */
#pragma once

#include <semaphore.h>
#include <pthread.h>
#include <errno.h>

typedef struct {
    pthread_mutex_t lock;
    pthread_cond_t nonzero;
    unsigned int value;
} xios_sem_t;

static inline int xios_sem_init(xios_sem_t *s, int pshared, unsigned int value)
{
    if (pshared) { errno = ENOSYS; return -1; }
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

static inline int xios_sem_destroy(xios_sem_t *s)
{
    pthread_cond_destroy(&s->nonzero);
    pthread_mutex_destroy(&s->lock);
    return 0;
}

static inline int xios_sem_post(xios_sem_t *s)
{
    pthread_mutex_lock(&s->lock);
    s->value++;
    /* Signal with the lock held: a waiter may destroy the semaphore once it has it. */
    pthread_cond_signal(&s->nonzero);
    pthread_mutex_unlock(&s->lock);
    return 0;
}

static inline int xios_sem_wait(xios_sem_t *s)
{
    pthread_mutex_lock(&s->lock);
    while (s->value == 0)
        pthread_cond_wait(&s->nonzero, &s->lock);
    s->value--;
    pthread_mutex_unlock(&s->lock);
    return 0;
}

#define sem_t xios_sem_t
#define sem_init xios_sem_init
#define sem_destroy xios_sem_destroy
#define sem_post xios_sem_post
#define sem_wait xios_sem_wait
