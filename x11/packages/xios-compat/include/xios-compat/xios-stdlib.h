/* xios-stdlib.h: reallocarray() for iOS, whose libSystem has none (checked with dlsym on
 * iOS 16.6; neither the 16.5 nor the 27.2 SDK declares it).
 *
 * Part of xios-compat. Header only (static inline). Off on non-Apple targets and when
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
static inline void *xios_reallocarray(void *ptr, size_t nmemb, size_t size)
{
    if (size != 0 && nmemb > SIZE_MAX / size) {
        errno = ENOMEM;
        return NULL;
    }
    return realloc(ptr, nmemb * size);
}

#undef reallocarray
#define reallocarray xios_reallocarray

#endif
#endif /* XIOS_COMPAT_STDLIB_H */
