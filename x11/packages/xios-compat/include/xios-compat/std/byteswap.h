/* <byteswap.h> for iOS, which has none (xios-compat, x11/packages/xios-compat): glibc's
 * bswap_16, bswap_32 and bswap_64, over __builtin_bswap*; nothing is linked. Found with
 * -I<prefix>/include/xios-compat/std. A macro a program defined first is kept. */
#ifndef XIOS_COMPAT_STD_BYTESWAP_H
#define XIOS_COMPAT_STD_BYTESWAP_H

#include <stdint.h>

#ifndef bswap_16
#define bswap_16(x) ((uint16_t)__builtin_bswap16((uint16_t)(x)))
#endif
#ifndef bswap_32
#define bswap_32(x) ((uint32_t)__builtin_bswap32((uint32_t)(x)))
#endif
#ifndef bswap_64
#define bswap_64(x) ((uint64_t)__builtin_bswap64((uint64_t)(x)))
#endif

#endif /* XIOS_COMPAT_STD_BYTESWAP_H */
