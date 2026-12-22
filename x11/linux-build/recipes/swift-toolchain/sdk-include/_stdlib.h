/*
 * Xios (swift-toolchain, share/xios/include): the SDK's <_stdlib.h> as Procursus packages see it.
 * system() is declared __IOS_PROHIBITED: it exists, but libSystem's returns 127, as iOS has no
 * /bin/sh. With libiosexec.h first it is libiosexec's ie_system, which works, so the
 * prohibition is dropped here as Procursus's build drops it from its copy (newer SDKs declare
 * it in _stdlib.h, older ones in stdlib.h). The clang wrapper adds this directory unless
 * XIOS_NO_IOSEXEC=1.
 */
#include <libiosexec.h>
#include <Availability.h>
#pragma push_macro("__IOS_PROHIBITED")
#undef __IOS_PROHIBITED
#define __IOS_PROHIBITED
#include_next <_stdlib.h>
#pragma pop_macro("__IOS_PROHIBITED")
