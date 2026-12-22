/* xios-socket.h: Linux socket flags for iOS: SOCK_CLOEXEC and SOCK_NONBLOCK in the type of
 * socket()/socketpair(), and accept4().
 *
 * Part of xios-compat (x11/packages/xios-compat). Declarations only:
 * the functions are in libxios-compat.1.dylib, which the header links by itself (xios-compat-lib.h). It includes <sys/socket.h>, <unistd.h> and <fcntl.h> itself, before it
 * declares socket() and accept4() under the library's names and defines its socketpair() macro.
 *
 * iOS's libSystem has no accept4, and socket()/socketpair() reject the two type flags with
 * EPROTONOSUPPORT (probe sysapis/sys-ipc, ios-wiki processes-and-ipc.md, "Sockets"). This header
 * defines SOCK_CLOEXEC and SOCK_NONBLOCK with Linux's values when the SDK has none, and wraps
 * socket(), socketpair() and accept4() so the flags are stripped from the type and applied with
 * fcntl afterwards. Any other unknown type bit is passed through to the kernel unchanged.
 *
 * Turns itself off when:
 *  - the target is not Apple (glibc, musl and the BSDs have all of this), or
 *  - the SDK already defines SOCK_CLOEXEC (then nothing here is needed), or
 *  - XIOS_COMPAT_NATIVE_SOCKET is defined.
 *
 * Differences from Linux: SOCK_CLOEXEC is not atomic (see xios-pipe2.h: a fork()+exec() in
 * another thread between the call and fcntl() can leak the descriptor). accept4 with flags
 * other than SOCK_CLOEXEC|SOCK_NONBLOCK fails with EINVAL, as on Linux. If setting a flag fails,
 * the new descriptor(s) are closed and errno is that of the failing fcntl.
 *
 * MSG_NOSIGNAL needs no shim: the SDK defines it when _DARWIN_C_SOURCE is visible
 * (__DARWIN_C_LEVEL >= 200809L). Build with -D_DARWIN_C_SOURCE. */
#ifndef XIOS_COMPAT_SOCKET_H
#define XIOS_COMPAT_SOCKET_H

#include <sys/types.h>
#include <sys/socket.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_SOCKET) && defined(SOCK_CLOEXEC)
#  define XIOS_COMPAT_NATIVE_SOCKET 1
#endif

#if defined(__APPLE__) && !defined(XIOS_COMPAT_NATIVE_SOCKET)

#define SOCK_CLOEXEC  0x80000   /* Linux's values: not real Darwin type bits */
#define SOCK_NONBLOCK 0x800

#include "xios-compat-lib.h"

#ifdef XIOS_COMPAT_BUILDING
/* ---- the library (libxios-compat.dylib) ---- */

static inline int xios_compat_socket_set_flags(int fd, int flags)
{
    if (flags & SOCK_CLOEXEC) {
        int fdflags = fcntl(fd, F_GETFD);
        if (fdflags == -1 || fcntl(fd, F_SETFD, fdflags | FD_CLOEXEC) == -1)
            return -1;
    }
    if (flags & SOCK_NONBLOCK) {
        int flflags = fcntl(fd, F_GETFL);
        if (flflags == -1 || fcntl(fd, F_SETFL, flflags | O_NONBLOCK) == -1)
            return -1;
    }
    return 0;
}

static inline void xios_compat_socket_close_keep_errno(int fd)
{
    int saved = errno;
    close(fd);
    errno = saved;
}

XIOS_COMPAT_API int xios_socket(int domain, int type, int protocol)
{
    int flags = type & (SOCK_CLOEXEC | SOCK_NONBLOCK);
    int fd = socket(domain, type & ~(SOCK_CLOEXEC | SOCK_NONBLOCK), protocol);
    if (fd == -1)
        return -1;
    if (xios_compat_socket_set_flags(fd, flags) == -1) {
        xios_compat_socket_close_keep_errno(fd);
        return -1;
    }
    return fd;
}

XIOS_COMPAT_API int xios_socketpair(int domain, int type, int protocol, int sv[2])
{
    int flags = type & (SOCK_CLOEXEC | SOCK_NONBLOCK);
    int pair[2];
    if (socketpair(domain, type & ~(SOCK_CLOEXEC | SOCK_NONBLOCK), protocol, pair) == -1)
        return -1;
    if (xios_compat_socket_set_flags(pair[0], flags) == -1 ||
        xios_compat_socket_set_flags(pair[1], flags) == -1) {
        int saved = errno;
        close(pair[0]);
        close(pair[1]);
        errno = saved;
        return -1;
    }
    /* sv is written only on success, as the real call does. */
    sv[0] = pair[0];
    sv[1] = pair[1];
    return 0;
}

XIOS_COMPAT_API int xios_accept4(int fd, struct sockaddr *addr, socklen_t *addrlen, int flags)
{
    if ((flags & ~(SOCK_CLOEXEC | SOCK_NONBLOCK)) != 0) {
        errno = EINVAL;
        return -1;
    }
    int nfd = accept(fd, addr, addrlen);
    if (nfd == -1)
        return -1;
    /* Darwin's accept() inherits O_NONBLOCK from the listening socket; Linux's accept4() does
     * not (the new socket is blocking unless SOCK_NONBLOCK is given). Match Linux. */
    int flflags = fcntl(nfd, F_GETFL);
    if (flflags == -1 ||
        (!(flags & SOCK_NONBLOCK) && (flflags & O_NONBLOCK) &&
         fcntl(nfd, F_SETFL, flflags & ~O_NONBLOCK) == -1) ||
        xios_compat_socket_set_flags(nfd, flags) == -1) {
        xios_compat_socket_close_keep_errno(nfd);
        return -1;
    }
    return nfd;
}

#else /* the declarations a program sees; the functions are in libxios-compat */

#ifdef __cplusplus
extern "C" {
#endif
XIOS_COMPAT_API int xios_socket(int domain, int type, int protocol);
XIOS_COMPAT_API int xios_socketpair(int domain, int type, int protocol, int sv[2]);
XIOS_COMPAT_API int xios_accept4(int fd, struct sockaddr *addr, socklen_t *addrlen, int flags);

/* socket() and accept4() are not macros: they are declared with an assembler label, so every
 * reference to them, calls and function pointers alike (wayland: `wl_socket = socket`), binds to
 * xios_socket/xios_accept4, and a C++ member named socket() (QSocketNotifier::socket()) is left
 * alone. socketpair() can't be done the same way: the SDK already gives it a label
 * (__DARWIN_ALIAS) and clang refuses a second one, so it stays a function-like macro. Not in the
 * library's own build, where xios_socket calls the real socket(). */
#undef socket
#undef accept4
int socket(int domain, int type, int protocol) __asm__("_xios_socket");
int accept4(int fd, struct sockaddr *addr, socklen_t *addrlen, int flags) __asm__("_xios_accept4");
#ifdef __cplusplus
}
#endif

#endif /* XIOS_COMPAT_BUILDING */

#undef socketpair
#define socketpair(d, t, p, sv) xios_socketpair((d), (t), (p), (sv))

#endif /* __APPLE__ && !XIOS_COMPAT_NATIVE_SOCKET */
#endif /* XIOS_COMPAT_SOCKET_H */
