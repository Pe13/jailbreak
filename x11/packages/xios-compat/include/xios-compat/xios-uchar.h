/* xios-uchar.h: C11 <uchar.h> for iOS, whose SDKs (16.5 and 27.2) have no <uchar.h> and whose
 * libSystem exports none of mbrtoc16, c16rtomb, mbrtoc32, c32rtomb (iOS 16.6).
 *
 * Part of xios-compat. The functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h). Use it as
 * `#include <xios-compat/xios-uchar.h>`, or put .../include/xios-compat/std on the include path
 * so that an unpatched `#include <uchar.h>` lands here. Same naming scheme and switches as
 * xios-threads.h: xios_<name> plus a macro; off on non-Apple targets and with
 * XIOS_COMPAT_NATIVE_UCHAR.
 *
 * The conversions follow the current LC_CTYPE locale, as C11 says, by going through
 * mbrtowc()/wcrtomb(); wchar_t is 32-bit UTF-32 on Darwin. On iOS that means: in the "C"
 * locale bytes above 0x7f are not decoded as UTF-8, so a program that wants UTF-8 must call
 * setlocale(LC_CTYPE, "UTF-8") (the device has no other locale data; "en_US.UTF-8" fails).
 *
 * UTF-16 state: mbrtoc16 returns a supplementary character as two calls (high surrogate, then
 * (size_t)-3 with the low one), and c16rtomb takes a high surrogate and writes nothing until the
 * low one arrives. That pending half is kept in the last 8 bytes of Darwin's 128-byte mbstate_t,
 * which its multibyte decoders do not use (UTF-8 uses the first 12). mbsinit() does not see it.
 * With a NULL state each function uses its own static state, as C11 allows. */
#ifndef XIOS_COMPAT_UCHAR_H
#define XIOS_COMPAT_UCHAR_H

#if !defined(__APPLE__) || defined(XIOS_COMPAT_NATIVE_UCHAR)
#  include <uchar.h>
#else

#if defined(__has_include)
#  if __has_include(<uchar.h>)
#    include <uchar.h>
#  endif
#endif

#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <errno.h>
#include <limits.h>
#include <wchar.h>

#ifdef __cplusplus
extern "C" {
#else
/* In C, char16_t and char32_t are typedefs from <uchar.h> (C++ has them as keywords). A repeated
 * identical typedef is valid C11, so this coexists with a real <uchar.h>. */
typedef uint_least16_t char16_t;
typedef uint_least32_t char32_t;
#endif

struct xios_uchar_pending { uint32_t tag; uint32_t unit; };
#define XIOS_UCHAR_TAG 0x78753136u /* "xu16": marks a pending half in the state */

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

static inline struct xios_uchar_pending *xios_uchar_slot(mbstate_t *ps)
{
    return (struct xios_uchar_pending *)((char *)ps + sizeof(mbstate_t) -
                                         sizeof(struct xios_uchar_pending));
}

XIOS_COMPAT_API size_t xios_mbrtoc32(char32_t *pc32, const char *s, size_t n, mbstate_t *ps)
{
    static mbstate_t internal;
    wchar_t wc;
    if (ps == NULL)
        ps = &internal;
    if (s == NULL) {
        s = "";
        n = 1;
        pc32 = NULL;
    }
    size_t r = mbrtowc(&wc, s, n, ps);
    if (r <= n && pc32 != NULL)
        *pc32 = (char32_t)wc;
    return r;
}

XIOS_COMPAT_API size_t xios_c32rtomb(char *s, char32_t c32, mbstate_t *ps)
{
    static mbstate_t internal;
    char buf[MB_LEN_MAX];
    if (ps == NULL)
        ps = &internal;
    if (s == NULL) {
        s = buf;
        c32 = 0;
    }
    /* Surrogates and values past U+10FFFF are not characters. */
    if ((c32 >= 0xd800 && c32 <= 0xdfff) || c32 > 0x10ffff) {
        errno = EILSEQ;
        return (size_t)-1;
    }
    return wcrtomb(s, (wchar_t)c32, ps);
}

XIOS_COMPAT_API size_t xios_mbrtoc16(char16_t *pc16, const char *s, size_t n, mbstate_t *ps)
{
    static mbstate_t internal;
    if (ps == NULL)
        ps = &internal;
    if (s == NULL) {
        s = "";
        n = 1;
        pc16 = NULL;
    }

    struct xios_uchar_pending *p = xios_uchar_slot(ps);
    if (p->tag == XIOS_UCHAR_TAG) {
        if (pc16 != NULL)
            *pc16 = (char16_t)p->unit;
        p->tag = 0;
        p->unit = 0;
        return (size_t)-3;
    }

    wchar_t wc;
    size_t r = mbrtowc(&wc, s, n, ps);
    if (r <= n) {
        uint32_t c = (uint32_t)wc;
        if (c >= 0x10000) {
            if (c > 0x10ffff) {
                errno = EILSEQ;
                return (size_t)-1;
            }
            p->tag = XIOS_UCHAR_TAG;
            p->unit = 0xdc00 + (c & 0x3ff);
            c = 0xd800 + ((c - 0x10000) >> 10);
        }
        if (pc16 != NULL)
            *pc16 = (char16_t)c;
    }
    return r;
}

XIOS_COMPAT_API size_t xios_c16rtomb(char *s, char16_t c16, mbstate_t *ps)
{
    static mbstate_t internal;
    char buf[MB_LEN_MAX];
    if (ps == NULL)
        ps = &internal;
    if (s == NULL) {
        s = buf;
        c16 = 0;
    }

    struct xios_uchar_pending *p = xios_uchar_slot(ps);
    uint32_t c = (uint32_t)c16;
    if (p->tag == XIOS_UCHAR_TAG) {
        uint32_t high = p->unit;
        p->tag = 0;
        p->unit = 0;
        if (c < 0xdc00 || c > 0xdfff) {
            errno = EILSEQ;
            return (size_t)-1;
        }
        c = 0x10000 + ((high - 0xd800) << 10) + (c - 0xdc00);
    } else if (c >= 0xd800 && c <= 0xdbff) {
        p->tag = XIOS_UCHAR_TAG;
        p->unit = c;
        return 0;
    } else if (c >= 0xdc00 && c <= 0xdfff) {
        errno = EILSEQ;
        return (size_t)-1;
    }
    return wcrtomb(s, (wchar_t)c, ps);
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API size_t xios_mbrtoc32(char32_t *pc32, const char *s, size_t n, mbstate_t *ps);
XIOS_COMPAT_API size_t xios_c32rtomb(char *s, char32_t c32, mbstate_t *ps);
XIOS_COMPAT_API size_t xios_mbrtoc16(char16_t *pc16, const char *s, size_t n, mbstate_t *ps);
XIOS_COMPAT_API size_t xios_c16rtomb(char *s, char16_t c16, mbstate_t *ps);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#ifdef __cplusplus
}
#endif

#define mbrtoc16 xios_mbrtoc16
#define c16rtomb xios_c16rtomb
#define mbrtoc32 xios_mbrtoc32
#define c32rtomb xios_c32rtomb

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_UCHAR */
#endif /* XIOS_COMPAT_UCHAR_H */
