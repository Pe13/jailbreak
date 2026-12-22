/* xios-poll.h: ppoll() for iOS, whose libSystem has none.
 *
 * Part of xios-compat (x11/packages/xios-compat). The function is in libxios-compat.1.dylib,
 * which the header links by itself (xios-compat-lib.h).
 *
 * poll() with the timeout rounded up to whole milliseconds (so it never returns early) and
 * clamped to INT_MAX ms (about 24 days; a longer wait returns 0 early, as a timeout); NULL waits
 * for ever. With a signal mask, the mask is set with pthread_sigmask around poll() and restored:
 * a signal that arrives between setting it and poll() starting is handled before poll() instead
 * of interrupting it, which the real (atomic) ppoll() avoids. A negative or out-of-range timeout
 * fails with EINVAL. Off on non-Apple targets and with XIOS_COMPAT_NATIVE_PPOLL. */
#ifndef XIOS_COMPAT_POLL_H
#define XIOS_COMPAT_POLL_H

#include <poll.h>
#include <signal.h>
#include <time.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_PPOLL)

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

#include <errno.h>
#include <limits.h>
#include <pthread.h>

XIOS_COMPAT_API int xios_ppoll(struct pollfd *fds, nfds_t nfds, const struct timespec *timeout,
                               const sigset_t *sigmask)
{
    int ms = -1;
    if (timeout) {
        if (timeout->tv_sec < 0 || timeout->tv_nsec < 0 || timeout->tv_nsec >= 1000000000L) {
            errno = EINVAL;
            return -1;
        }
        long long total = (long long)timeout->tv_sec * 1000 + (timeout->tv_nsec + 999999) / 1000000;
        ms = timeout->tv_sec > INT_MAX / 1000 || total > INT_MAX ? INT_MAX : (int)total;
    }
    sigset_t old;
    if (sigmask && pthread_sigmask(SIG_SETMASK, sigmask, &old) != 0) {
        errno = EINVAL;
        return -1;
    }
    int r = poll(fds, nfds, ms);
    if (sigmask) {
        int saved = errno;
        pthread_sigmask(SIG_SETMASK, &old, NULL);
        errno = saved;
    }
    return r;
}

#else /* the declarations a program sees; the function is in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_ppoll(struct pollfd *fds, nfds_t nfds, const struct timespec *timeout,
                               const sigset_t *sigmask);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#undef ppoll
#define ppoll xios_ppoll

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_PPOLL */
#endif /* XIOS_COMPAT_POLL_H */
