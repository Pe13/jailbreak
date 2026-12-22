/* xios-compat-lib.h: what every xios-compat header shares about libxios-compat.dylib.
 *
 * Part of xios-compat (x11/packages/xios-compat). The functions live in libxios-compat.1.dylib
 * (package libxios-compat1); the headers declare them and map the standard names to them.
 *
 * XIOS_COMPAT_API marks them: exported when the library itself is built (src/, with
 * -DXIOS_COMPAT_BUILDING and -fvisibility=hidden), plain declarations otherwise.
 *
 * A program needs no -lxios-compat: this header asks the linker for it (a Mach-O LC_LINKER_OPTION,
 * as clang modules do for frameworks). ld64 and lld link it only into binaries that use one of its
 * functions, and ignore the request if the library isn't found and nothing needs it, so including
 * a header costs nothing. The library must be on the link's search path: build_base's lib (Procursus
 * LDFLAGS) or <prefix>/usr/lib on the device. Define XIOS_COMPAT_NO_AUTOLINK to link it yourself. */
#ifndef XIOS_COMPAT_LIB_H
#define XIOS_COMPAT_LIB_H

#ifdef XIOS_COMPAT_BUILDING
#  define XIOS_COMPAT_API __attribute__((visibility("default")))
#else
#  define XIOS_COMPAT_API
#  if defined(__MACH__) && !defined(XIOS_COMPAT_NO_AUTOLINK)
__asm__(".linker_option \"-lxios-compat\"");
#  endif
#endif

#endif /* XIOS_COMPAT_LIB_H */
