/* xios-string.h: strchrnul(), memrchr() and explicit_bzero() for iOS.
 *
 * Part of xios-compat (x11/packages/xios-compat). The functions are in libxios-compat.1.dylib,
 * which the header links by itself (xios-compat-lib.h).
 *  - strchrnul: libSystem has it from iOS 18.4 (macOS 15.4); before that it is ours. Native when
 *    the deployment target is iOS 18.4 / macOS 15.4 or later, or XIOS_COMPAT_NATIVE_STRCHRNUL.
 *  - memrchr: not in libSystem (glibc, musl and the BSDs have it).
 *  - explicit_bzero: not in libSystem; memset_s(), which the compiler may not remove, does it.
 * Each is off on non-Apple targets. */
#ifndef XIOS_COMPAT_STRING_H
#define XIOS_COMPAT_STRING_H

#include <string.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_STRCHRNUL)
#  if (defined(__IPHONE_OS_VERSION_MIN_REQUIRED) && __IPHONE_OS_VERSION_MIN_REQUIRED >= 180400) || \
      (defined(__MAC_OS_X_VERSION_MIN_REQUIRED) && __MAC_OS_X_VERSION_MIN_REQUIRED >= 150400)
#    define XIOS_COMPAT_NATIVE_STRCHRNUL 1
#  endif
#endif

#if defined(__APPLE__)

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

/* A pointer to the first c in s, or to its terminating NUL: never NULL. */
XIOS_COMPAT_API char *xios_strchrnul(const char *s, int c)
{
    while (*s && *s != (char)c)
        s++;
    return (char *)s;
}

/* The last byte c in the n bytes at s, or NULL. */
XIOS_COMPAT_API void *xios_memrchr(const void *s, int c, size_t n)
{
    const unsigned char *p = (const unsigned char *)s + n;
    while (n--)
        if (*--p == (unsigned char)c)
            return (void *)p;
    return NULL;
}

XIOS_COMPAT_API void xios_explicit_bzero(void *s, size_t n)
{
    if (n)
        memset_s(s, n, 0, n);
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API char *xios_strchrnul(const char *s, int c);
XIOS_COMPAT_API void *xios_memrchr(const void *s, int c, size_t n);
XIOS_COMPAT_API void xios_explicit_bzero(void *s, size_t n);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#ifndef XIOS_COMPAT_NATIVE_STRCHRNUL
#undef strchrnul
#define strchrnul xios_strchrnul
#endif
#undef memrchr
#define memrchr xios_memrchr
#undef explicit_bzero
#define explicit_bzero xios_explicit_bzero

#endif /* __APPLE__ */
#endif /* XIOS_COMPAT_STRING_H */
