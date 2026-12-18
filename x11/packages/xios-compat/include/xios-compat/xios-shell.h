/* xios-shell.h: XIOS_SHELL_PATH, the path of the POSIX shell under any kind of jailbreak.
 *
 * Part of xios-compat (x11/packages/xios-compat). Rootless and roothide jailbreaks have no
 * /bin/sh. libiosexec maps "#!/bin/sh" scripts and system(), but not a program that execs
 * "/bin/sh" itself, nor popen() (xios-popen.h). Such a program uses XIOS_SHELL_PATH instead.
 *
 * The recipe passes $(XIOS_SHELL_CFLAGS) (xios-compat.mk):
 *  - rootless: -DXIOS_SHELL_PREFIX=/var/jb, a string literal fixed at build time;
 *  - roothide: -DXIOS_SHELL_PATH_JBROOT, jbroot("/bin/sh") at run time (link -lroothide; the
 *    value is then not a constant expression). Not built or tested here;
 *  - neither, or an empty prefix (rootful): "/bin/sh", as upstream.
 *
 * The prefix is expanded where XIOS_SHELL_PATH is used: in a source that defines "var" or "jb" as
 * a macro (vi: var is extern) take its value in a function above that definition. */
#ifndef XIOS_COMPAT_SHELL_H
#define XIOS_COMPAT_SHELL_H

#if defined(XIOS_SHELL_PATH_JBROOT)
#  include <roothide.h>
#  define XIOS_SHELL_PATH jbroot("/bin/sh")
#elif defined(XIOS_SHELL_PREFIX)
#  define XIOS_SHELL_STR_(x) #x
#  define XIOS_SHELL_STR(x) XIOS_SHELL_STR_(x)
#  define XIOS_SHELL_PATH XIOS_SHELL_STR(XIOS_SHELL_PREFIX) "/bin/sh"
#else
#  define XIOS_SHELL_PATH "/bin/sh"
#endif

#endif /* XIOS_COMPAT_SHELL_H */
