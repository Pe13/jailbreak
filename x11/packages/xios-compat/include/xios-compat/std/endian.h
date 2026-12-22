/* <endian.h> for iOS, which has none (xios-compat, x11/packages/xios-compat): glibc's
 * __BYTE_ORDER/__LITTLE_ENDIAN/__BIG_ENDIAN and the BSD/glibc conversions htobe16 ... le64toh.
 * Macros over Darwin's <machine/endian.h> and __builtin_bswap*; nothing is linked. Found with
 * -I<prefix>/include/xios-compat/std; on other platforms that directory isn't used. A macro a
 * program defined first is kept. */
#ifndef XIOS_COMPAT_STD_ENDIAN_H
#define XIOS_COMPAT_STD_ENDIAN_H

#include <machine/endian.h>   /* BYTE_ORDER, LITTLE_ENDIAN, BIG_ENDIAN (with _DARWIN_C_SOURCE) */
#include <stdint.h>

#ifndef __LITTLE_ENDIAN
#define __LITTLE_ENDIAN 1234
#endif
#ifndef __BIG_ENDIAN
#define __BIG_ENDIAN 4321
#endif
#ifndef __PDP_ENDIAN
#define __PDP_ENDIAN 3412
#endif
#ifndef __BYTE_ORDER
#  if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
#    define __BYTE_ORDER __BIG_ENDIAN
#  else
#    define __BYTE_ORDER __LITTLE_ENDIAN
#  endif
#endif
#ifndef LITTLE_ENDIAN
#define LITTLE_ENDIAN __LITTLE_ENDIAN
#endif
#ifndef BIG_ENDIAN
#define BIG_ENDIAN __BIG_ENDIAN
#endif
#ifndef BYTE_ORDER
#define BYTE_ORDER __BYTE_ORDER
#endif

#if __BYTE_ORDER == __LITTLE_ENDIAN
#  define XIOS_ENDIAN_LE(b, x) ((uint##b##_t)(x))
#  define XIOS_ENDIAN_BE(b, x) ((uint##b##_t)__builtin_bswap##b((uint##b##_t)(x)))
#else
#  define XIOS_ENDIAN_LE(b, x) ((uint##b##_t)__builtin_bswap##b((uint##b##_t)(x)))
#  define XIOS_ENDIAN_BE(b, x) ((uint##b##_t)(x))
#endif

#ifndef htobe16
#define htobe16(x) XIOS_ENDIAN_BE(16, x)
#endif
#ifndef htole16
#define htole16(x) XIOS_ENDIAN_LE(16, x)
#endif
#ifndef be16toh
#define be16toh(x) XIOS_ENDIAN_BE(16, x)
#endif
#ifndef le16toh
#define le16toh(x) XIOS_ENDIAN_LE(16, x)
#endif
#ifndef htobe32
#define htobe32(x) XIOS_ENDIAN_BE(32, x)
#endif
#ifndef htole32
#define htole32(x) XIOS_ENDIAN_LE(32, x)
#endif
#ifndef be32toh
#define be32toh(x) XIOS_ENDIAN_BE(32, x)
#endif
#ifndef le32toh
#define le32toh(x) XIOS_ENDIAN_LE(32, x)
#endif
#ifndef htobe64
#define htobe64(x) XIOS_ENDIAN_BE(64, x)
#endif
#ifndef htole64
#define htole64(x) XIOS_ENDIAN_LE(64, x)
#endif
#ifndef be64toh
#define be64toh(x) XIOS_ENDIAN_BE(64, x)
#endif
#ifndef le64toh
#define le64toh(x) XIOS_ENDIAN_LE(64, x)
#endif

#endif /* XIOS_COMPAT_STD_ENDIAN_H */
