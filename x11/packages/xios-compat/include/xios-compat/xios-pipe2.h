/* xios-pipe2.h: pipe2() for iOS, whose libSystem has no pipe2 before iOS 27.
 *
 * Part of xios-compat (x11/packages/xios-compat). Declarations only:
 * the functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h). Include it, or force-include it with -include, after nothing in
 * particular: it includes <unistd.h> and <fcntl.h> itself, before it defines its macro.
 *
 * Turns itself off (uses the real pipe2) when:
 *  - the target is not Apple (glibc, musl and the BSDs have pipe2), or
 *  - the deployment target is iOS/macOS 27 or later (the 27.2 SDK declares pipe2 with
 *    __API_AVAILABLE(ios(27.0), macos(27.0))), or
 *  - XIOS_COMPAT_NATIVE_PIPE2 is defined.
 *
 * Emulation: pipe() then fcntl() on both ends. Accepts O_CLOEXEC and O_NONBLOCK; any other
 * flag fails with EINVAL as on Linux. If setting a flag fails, both descriptors are closed and
 * errno is that of the failing fcntl. The one difference from the real call: O_CLOEXEC is not
 * atomic, so a fork()+exec() in another thread between pipe() and fcntl() can leak the pair
 * into the child. Nothing in user space can close that window. */
#ifndef XIOS_COMPAT_PIPE2_H
#define XIOS_COMPAT_PIPE2_H

#include <unistd.h>
#include <fcntl.h>
#include <errno.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_PIPE2)
#  include <TargetConditionals.h>
#  if (defined(__IPHONE_OS_VERSION_MIN_REQUIRED) && __IPHONE_OS_VERSION_MIN_REQUIRED >= 270000) || \
      (defined(__MAC_OS_X_VERSION_MIN_REQUIRED) && __MAC_OS_X_VERSION_MIN_REQUIRED >= 270000)
#    define XIOS_COMPAT_NATIVE_PIPE2 1
#  endif
#endif

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_PIPE2)

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

static inline int xios_compat_fd_add_flags(int fd, int cloexec, int nonblock)
{
    if (cloexec) {
        int fdflags = fcntl(fd, F_GETFD);
        if (fdflags == -1 || fcntl(fd, F_SETFD, fdflags | FD_CLOEXEC) == -1)
            return -1;
    }
    if (nonblock) {
        int flflags = fcntl(fd, F_GETFL);
        if (flflags == -1 || fcntl(fd, F_SETFL, flflags | O_NONBLOCK) == -1)
            return -1;
    }
    return 0;
}

XIOS_COMPAT_API int xios_pipe2(int fds[2], int flags)
{
    int pair[2];
    if ((flags & ~(O_CLOEXEC | O_NONBLOCK)) != 0) {
        errno = EINVAL;
        return -1;
    }
    if (pipe(pair) == -1)
        return -1;
    if (xios_compat_fd_add_flags(pair[0], flags & O_CLOEXEC, flags & O_NONBLOCK) == -1 ||
        xios_compat_fd_add_flags(pair[1], flags & O_CLOEXEC, flags & O_NONBLOCK) == -1) {
        int saved = errno;
        close(pair[0]);
        close(pair[1]);
        errno = saved;
        return -1;
    }
    /* fds is written only on success, as the real call does. */
    fds[0] = pair[0];
    fds[1] = pair[1];
    return 0;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_pipe2(int fds[2], int flags);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#undef pipe2
#define pipe2 xios_pipe2

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_PIPE2 */
#endif /* XIOS_COMPAT_PIPE2_H */
