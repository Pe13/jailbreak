/*
 * Xios (swift-toolchain, share/xios/include): the SDK's <unistd.h> as Procursus packages see it,
 * with libiosexec.h first, so exec*, posix_spawn, getpwnam and friends are libiosexec's
 * (Procursus's build puts the same line at the top of its copy). The clang wrapper adds this
 * directory unless XIOS_NO_IOSEXEC=1.
 */
#include <libiosexec.h>
#include_next <unistd.h>
