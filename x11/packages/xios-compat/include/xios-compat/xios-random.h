/* xios-random.h: getrandom() and its GRND_* flags for iOS, whose libSystem has none.
 *
 * Part of xios-compat (x11/packages/xios-compat). The function is in libxios-compat.1.dylib,
 * which the header links by itself (xios-compat-lib.h). It fills the buffer from arc4random_buf
 * (the kernel's CSPRNG; it never blocks and never fails), so it always returns buflen.
 * GRND_NONBLOCK, GRND_RANDOM and GRND_INSECURE are accepted and change nothing; other flags fail
 * with EINVAL, as on Linux. Off on non-Apple targets and with XIOS_COMPAT_NATIVE_GETRANDOM. */
#ifndef XIOS_COMPAT_RANDOM_H
#define XIOS_COMPAT_RANDOM_H

#include <sys/types.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_GETRANDOM)

#include "xios-compat-lib.h"

#ifndef GRND_NONBLOCK
#define GRND_NONBLOCK 0x0001
#endif
#ifndef GRND_RANDOM
#define GRND_RANDOM   0x0002
#endif
#ifndef GRND_INSECURE
#define GRND_INSECURE 0x0004
#endif

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

#include <errno.h>
#include <limits.h>
#include <stdlib.h>

XIOS_COMPAT_API ssize_t xios_getrandom(void *buf, size_t buflen, unsigned int flags)
{
    if (flags & ~(unsigned int)(GRND_NONBLOCK | GRND_RANDOM | GRND_INSECURE)) {
        errno = EINVAL;
        return -1;
    }
    if (buflen > SSIZE_MAX)
        buflen = SSIZE_MAX;
    arc4random_buf(buf, buflen);
    return (ssize_t)buflen;
}

#else /* the declarations a program sees; the function is in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API ssize_t xios_getrandom(void *buf, size_t buflen, unsigned int flags);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#undef getrandom
#define getrandom xios_getrandom

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_GETRANDOM */
#endif /* XIOS_COMPAT_RANDOM_H */
