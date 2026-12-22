/* xios-compat.h: all of xios-compat except xios-semaphore.h (which renames sem_t), xios-socket.h,
 * xios-memfd.h, xios-shell.h and xios-popen.h, which have to be chosen on purpose; see those files.
 *
 * xios-compat supplies, in libxios-compat.1.dylib (xios-compat-lib.h: a header links it by itself),
 * POSIX/C11/glibc functions that a port
 * expects and that iOS's libSystem lacks at run time (checked with dlsym on iOS 16.6). Each
 * header is self-contained and switches itself off on non-Apple targets; see each file for its
 * own switch and its differences from a native implementation.
 *
 *   xios-pipe2.h      pipe2
 *   xios-stdlib.h     reallocarray
 *   xios-threads.h    C11 <threads.h>: thrd_*, mtx_*, cnd_*, call_once, tss_*
 *   xios-uchar.h      C11 <uchar.h>: char16_t, char32_t, mbrtoc16, c16rtomb, mbrtoc32, c32rtomb
 *   xios-timers.h     struct itimerspec, timer_t, TIMER_ABSTIME, timer_create and friends
 *   xios-wordexp.h    wordexp, wordfree (no command substitution)
 *   xios-string.h     strchrnul (before iOS 18.4), memrchr, explicit_bzero
 *   xios-random.h     getrandom, GRND_* (on arc4random_buf)
 *   xios-poll.h       ppoll (poll, the signal mask set around it)
 *   xios-semaphore.h  sem_init and friends for unnamed semaphores (not included here)
 *   xios-socket.h     SOCK_CLOEXEC/SOCK_NONBLOCK for socket()/socketpair(), accept4 (not
 *                     included here: it wraps socket() and socketpair() with macros)
 *   xios-memfd.h      memfd_create on shm_open (not included here: Darwin shm objects size
 *                     once and map MAP_SHARED only; read the file before using it)
 *   xios-shell.h      XIOS_SHELL_PATH, the jailbreak's sh (not included here: the recipe passes
 *                     $(XIOS_SHELL_CFLAGS))
 *   xios-popen.h      popen, pclose through that shell (not included here, same reason)
 *   std/threads.h, std/uchar.h  for -I.../xios-compat/std, so unpatched includes resolve
 *   std/endian.h, std/byteswap.h  glibc's byte-order macros, likewise (macros only)
 *
 * Usage: `#include <xios-compat/xios-compat.h>`, or one header, or force-include with
 * `-include xios-compat/xios-pipe2.h`. */
#ifndef XIOS_COMPAT_H
#define XIOS_COMPAT_H

#include "xios-pipe2.h"
#include "xios-stdlib.h"
#include "xios-threads.h"
#include "xios-uchar.h"
#include "xios-timers.h"
#include "xios-wordexp.h"
#include "xios-string.h"
#include "xios-random.h"
#include "xios-poll.h"

#endif /* XIOS_COMPAT_H */
