// cxx-tbd-check: read symbol names (Mach-O form, leading underscore) on stdin and print
// PRESENT or ABSENT for each, looked up with dlsym in /usr/lib/libc++.1.dylib and
// /usr/lib/libc++abi.dylib. Pairs with cxx-tbd-symbols.py.
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//          -isysroot ~/cctools/SDK/iPhoneOS.sdk cxx-tbd-check.c -o cxx-tbd-check; ldid -S
// Run as mobile from /var/jb/var/mobile/tmp/<dir>; delete afterwards.
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
int main(void) {
  void *cxx = dlopen("/usr/lib/libc++.1.dylib", RTLD_NOW);
  void *abi = dlopen("/usr/lib/libc++abi.dylib", RTLD_NOW);
  char line[8192];
  while (fgets(line, sizeof line, stdin)) {
    line[strcspn(line, "\n")] = 0;
    if (!line[0]) continue;
    const char *n = line[0] == '_' ? line + 1 : line;
    int ok = (cxx && dlsym(cxx, n)) || (abi && dlsym(abi, n));
    printf("%s %s\n", ok ? "PRESENT" : "ABSENT ", line);
  }
  return 0;
}
