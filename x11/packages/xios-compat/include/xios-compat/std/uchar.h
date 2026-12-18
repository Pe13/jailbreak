/* <uchar.h> for ports that include it unpatched. Opt-in: only on the include path of a recipe
 * that adds -I<prefix>/include/xios-compat/std. Uses a real <uchar.h> further down the include
 * path if there is one, then xios-uchar.h (see that file). */
#ifndef XIOS_COMPAT_STD_UCHAR_H
#define XIOS_COMPAT_STD_UCHAR_H
#if defined(__has_include_next)
#  if __has_include_next(<uchar.h>)
#    include_next <uchar.h>
#  endif
#endif
#include "../xios-uchar.h"
#endif
