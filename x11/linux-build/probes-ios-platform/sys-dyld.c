// sys-dyld: does dyld honour DYLD_LIBRARY_PATH and DYLD_INSERT_LIBRARIES for a binary under
// /var/jb? (linking-and-dyld.md "DYLD_LIBRARY_PATH works"). One source, three roles selected by
// -D, built into: libsysfoo.dylib (twice, VALUE=1 in dir A and VALUE=2 in dir B), libsysins.dylib
// (the injected one: a constructor and an interpose of foo_value), and the main program.
// Build (CC/F as in sys-limits.c; paths below are relative to your scratch dir):
//   mkdir -p A B
//   $CC $F -dynamiclib -DROLE_FOO -DVALUE=1 sys-dyld.c -o A/libsysfoo.dylib -install_name @rpath/libsysfoo.dylib
//   $CC $F -dynamiclib -DROLE_FOO -DVALUE=2 sys-dyld.c -o B/libsysfoo.dylib -install_name @rpath/libsysfoo.dylib
//   $CC $F -dynamiclib -DROLE_INS sys-dyld.c -o libsysins.dylib -LA -lsysfoo
//   $CC $F -DROLE_MAIN sys-dyld.c -o main-rpath   -LA -lsysfoo -Wl,-rpath,@executable_path/A
//   $CC $F -DROLE_MAIN sys-dyld.c -o main-norpath -LA -lsysfoo
//   ldid -S on every output; main-rpath-gpu = main-rpath signed with iosc-gpu-client-ent.xml
// Run as mobile in /var/jb/var/mobile/tmp/sys/dyld (the script dyld-run.sh in this dir lists the cases).
#include <stdio.h>
#include <stdlib.h>
#ifdef ROLE_FOO
int foo_value(void) { return VALUE; }
#endif
#ifdef ROLE_INS
#define DYLD_INTERPOSE(_replacement, _replacee) \
  __attribute__((used)) static struct { const void *replacement; const void *replacee; } _interpose_##_replacee \
      __attribute__((section("__DATA,__interpose"))) = {(const void *)(unsigned long)&_replacement, (const void *)(unsigned long)&_replacee};
extern int foo_value(void);
static int my_foo_value(void) { return 99; }
DYLD_INTERPOSE(my_foo_value, foo_value)
__attribute__((constructor)) static void c(void) { fprintf(stderr, "  [libsysins constructor ran: DYLD_INSERT_LIBRARIES honoured]\n"); }
#endif
#ifdef ROLE_MAIN
extern int foo_value(void);
int main(void) {
  printf("  foo_value() = %d\n", foo_value());
  return 0;
}
#endif
