/* xios-stdlib.h: reallocarray() for iOS, whose libSystem has none (checked with dlsym on
 * iOS 16.6; neither the 16.5 nor the 27.2 SDK declares it).
 *
 * Part of xios-compat. The functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h). Off on non-Apple targets and when
 * XIOS_COMPAT_NATIVE_REALLOCARRAY is defined.
 *
 * Not here on purpose: mkostemp() and mkostemps() exist on iOS (since iOS 10, O_CLOEXEC
 * honoured), so a port needs no wrapper for them. */
#ifndef XIOS_COMPAT_STDLIB_H
#define XIOS_COMPAT_STDLIB_H

#include <stdlib.h>
#include <stdint.h>
#include <errno.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_REALLOCARRAY)

/* realloc(ptr, nmemb * size) that fails with ENOMEM instead of overflowing, as in OpenBSD and
 * glibc. A zero total is passed to realloc unchanged, like the originals. */
#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

XIOS_COMPAT_API void *xios_reallocarray(void *ptr, size_t nmemb, size_t size)
{
    if (size != 0 && nmemb > SIZE_MAX / size) {
        errno = ENOMEM;
        return NULL;
    }
    return realloc(ptr, nmemb * size);
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API void *xios_reallocarray(void *ptr, size_t nmemb, size_t size);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#undef reallocarray
#define reallocarray xios_reallocarray

#endif
#endif /* XIOS_COMPAT_STDLIB_H */
