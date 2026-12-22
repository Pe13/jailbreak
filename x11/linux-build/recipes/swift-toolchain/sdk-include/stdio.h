/*
 * Xios (swift-toolchain, share/xios/include): the SDK's <stdio.h>, with popen() and pclose()
 * that run the jailbreak's shell. libSystem's run /bin/sh, which iOS lacks, and return an empty
 * stream; libiosexec has no popen. xios-compat's xios-popen.h maps the names to
 * libxios-compat.1.dylib and links it by itself (xios-compat-dev; xios-compat/ here links to
 * the prefix's headers, and the ld wrapper searches the prefix's lib, patch 0017). Procursus
 * builds get the same through build_base's <stdio.h>. The clang wrapper adds this directory
 * unless XIOS_NO_IOSEXEC=1.
 */
#include_next <stdio.h>
#if !defined(XIOS_COMPAT_BUILDING) && __has_include(<xios-compat/xios-popen.h>)
#include <xios-compat/xios-popen.h>
#endif
