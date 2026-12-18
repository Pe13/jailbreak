/* Compile-only check: unpatched <threads.h> and <uchar.h> through -I.../xios-compat/std. */
#include <threads.h>
#include <uchar.h>
#include <xios-compat/xios-threads.h>
int main(void) { thrd_t t = thrd_current(); char32_t c = 0; mbstate_t st = {0}; (void)t; return (int)mbrtoc32(&c, "", 1, &st); }
