/* <threads.h> for ports that include it unpatched. Opt-in: only on the include path of a
 * recipe that adds -I<prefix>/include/xios-compat/std. Uses a real <threads.h> further down
 * the include path if there is one, then xios-threads.h (see that file). */
#ifndef XIOS_COMPAT_STD_THREADS_H
#define XIOS_COMPAT_STD_THREADS_H
#if defined(__has_include_next)
#  if __has_include_next(<threads.h>)
#    include_next <threads.h>
#  endif
#endif
#include "../xios-threads.h"
#endif
