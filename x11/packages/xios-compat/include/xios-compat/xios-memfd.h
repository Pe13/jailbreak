/* xios-memfd.h: memfd_create() for iOS, on POSIX shared memory.
 *
 * Part of xios-compat (x11/packages/xios-compat). Declarations only:
 * the functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h). It includes <sys/mman.h>, <fcntl.h> and <unistd.h> itself, before it
 * defines its macros.
 *
 * iOS's libSystem has no memfd_create (owner answer 5, niri-noctalia.md). The emulation creates
 * a shm object with a short random name (Darwin allows 31 bytes), opened O_RDWR|O_CREAT|O_EXCL
 * with mode 0600, and unlinks the name at once, so only the returned descriptor (and copies
 * passed over SCM_RIGHTS) reach the memory. The caller's name is not used: shm names are a
 * global namespace and too short for it.
 *
 * Turns itself off when the target is not Apple, or when XIOS_COMPAT_NATIVE_MEMFD is defined.
 *
 * Darwin shm objects differ from a Linux memfd, and callers have to live with it
 * (probes eventfd-xproc and shm-map-private, 2026-12-08):
 *  - ftruncate works once: size the object once, before mapping it. A second ftruncate fails
 *    with EINVAL, so a memfd cannot grow.
 *  - read()/write() on the descriptor fail (write gives ENXIO): use mmap(MAP_SHARED).
 *  - mmap(MAP_PRIVATE) fails with EINVAL.
 *  - No seals: MFD_ALLOW_SEALING is accepted and ignored, and F_ADD_SEALS does not exist, so
 *    callers must already treat sealing as optional (PipeWire, Smithay and wlroots do on BSD).
 * Flags: MFD_CLOEXEC keeps FD_CLOEXEC, without it the flag is cleared (shm_open always sets
 * it); MFD_ALLOW_SEALING is ignored; anything else fails with EINVAL. */
#ifndef XIOS_COMPAT_MEMFD_H
#define XIOS_COMPAT_MEMFD_H

#include <sys/mman.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_MEMFD)

#ifndef MFD_CLOEXEC
#  define MFD_CLOEXEC       0x0001U
#endif
#ifndef MFD_ALLOW_SEALING
#  define MFD_ALLOW_SEALING 0x0002U
#endif

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

XIOS_COMPAT_API int xios_memfd_create(const char *name, unsigned int flags)
{
    (void)name;
    if ((flags & ~(MFD_CLOEXEC | MFD_ALLOW_SEALING)) != 0) {
        errno = EINVAL;
        return -1;
    }
    for (int attempt = 0; attempt < 16; attempt++) {
        char shm_name[24];
        snprintf(shm_name, sizeof shm_name, "/xmfd-%08x%04x",
                 arc4random(), (unsigned)getpid() & 0xffffu);
        int fd = shm_open(shm_name, O_RDWR | O_CREAT | O_EXCL, 0600);
        if (fd == -1) {
            if (errno == EEXIST)
                continue;
            return -1;
        }
        shm_unlink(shm_name);
        /* POSIX has shm_open set FD_CLOEXEC; memfd_create sets it only with MFD_CLOEXEC. */
        int fdflags = fcntl(fd, F_GETFD);
        int want = (flags & MFD_CLOEXEC) ? (fdflags | FD_CLOEXEC) : (fdflags & ~FD_CLOEXEC);
        if (fdflags == -1 || (want != fdflags && fcntl(fd, F_SETFD, want) == -1)) {
            int saved = errno;
            close(fd);
            errno = saved;
            return -1;
        }
        return fd;
    }
    errno = EEXIST;
    return -1;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_memfd_create(const char *name, unsigned int flags);
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#undef memfd_create
#define memfd_create xios_memfd_create

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_MEMFD */
#endif /* XIOS_COMPAT_MEMFD_H */
