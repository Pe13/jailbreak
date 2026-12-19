// ports-gnome-apps: facts behind GNOME-app port patches (batch S2 of the 2026-12-05 port review).
//   strftime year modifiers   (tracker 0001: "use the Darwin answer directly", picked %Y)
//   strchrnul                 (gnome-terminal 0001: "Darwin libc has no strchrnul")
//   strftime %l %k, %e, %P  (evolution-data-server: pre-seeds HAVE_LKSTRFTIME=1 -- "Darwin strftime supports %l/%k")
//   uuid_generate/parse/unparse, newlocale (gnome-terminal, nautilus: already in libc-symbols)
// Build:  aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//           -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk ports-gnome-apps.c -o ports-gnome-apps && ldid -S ports-gnome-apps
// Run:    /var/jb/var/mobile/tmp/ports-gnome-apps   (as mobile or root; delete afterwards)
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

int main(void) {
  const char *mods[] = {"%Y", "%C%y", "%4Y", "%2C%y", "%G", NULL};
  long long years[] = {-58979923200LL /* 0101-01-01 */, -62135596800LL /* 0001-01-01 */,
                       -61000000000LL /* year 0037 */, 253402300799LL /* 9999 */, 0};
  for (int y = 0; years[y] || y == 0; y++) {
    time_t t = (time_t)years[y];
    struct tm tm;
    if (!gmtime_r(&t, &tm)) { printf("gmtime_r failed for %lld\n", years[y]); continue; }
    for (int i = 0; mods[i]; i++) {
      char buf[100] = "";
      size_t n = strftime(buf, sizeof buf, mods[i], &tm);
      printf("t=%lld tm_year=%d  strftime(\"%s\") = \"%s\" (n=%zu)\n", years[y], tm.tm_year, mods[i], buf, n);
    }
    if (y == 4) break;
  }
  void *p = dlsym(RTLD_DEFAULT, "strchrnul");
  printf("dlsym(strchrnul) = %p\n", p);
  {
    time_t now = 1767225600 + 3600 * 15 + 60 * 7; /* 2026-01-01 15:07 UTC */
    struct tm tm;
    gmtime_r(&now, &tm);
    const char *f[] = {"%l", "%k", "%lx%k", "%e", "%P", NULL};
    for (int i = 0; f[i]; i++) {
      char b[32] = "";
      size_t n = strftime(b, sizeof b, f[i], &tm);
      printf("strftime(\"%s\") at 15:07 = \"%s\" (n=%zu)\n", f[i], b, n);
    }
  }
  return 0;
}
