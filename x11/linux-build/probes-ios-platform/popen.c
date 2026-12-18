// popen: what libSystem's popen() does when there is no /bin/sh.
// Claim checked (filesystem-and-users.md "There is no /bin/sh"): popen() doesn't fail. It returns
// a stream that is at EOF, and only pclose() tells, with exit status 127.
// Build:
//   CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   F="-arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1"
//   B=/home/pi/repos/Procursus-roothide/build_base/iphoneos-arm64-rootless/1900/var/jb/usr
//   $CC $F popen.c -o popen-plain
//   $CC $F -DUSE_IOSEXEC -I<dir holding a copy of libiosexec.h only> popen.c -o popen-ie -L$B/lib -liosexec -Wl,-rpath,/var/jb/usr/lib
//   ldid -S each
// Run as mobile and as root: ./popen-plain ; ./popen-ie
#include <errno.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef USE_IOSEXEC
#include <libiosexec.h>
#else
int plain_system(const char *) __asm("_system");  // the SDK marks system() unavailable
#define system plain_system
#endif

extern char **environ;

int main(void) {
  char buf[64] = "";
  signal(SIGPIPE, SIG_IGN);
  printf("uid %d, access(/bin/sh): %s\n", getuid(), access("/bin/sh", X_OK) ? strerror(errno) : "ok");
  for (int i = 0; i < 2; i++) {
    const char *cmd = i ? "/var/jb/bin/sh -c 'echo ok'" : "echo ok";
    errno = 0;
    FILE *f = popen(cmd, "r");
    int e = errno;
    printf("popen(\"%s\", \"r\"): %s, errno %d (%s)\n", cmd, f ? "stream" : "NULL", e, strerror(e));
    if (!f) continue;
    char *got = fgets(buf, sizeof buf, f);
    printf("  fgets: %s, feof %d, ferror %d\n", got ? buf : "NULL", !!feof(f), !!ferror(f));
    int st = pclose(f);
    printf("  pclose: 0x%x, WIFEXITED %d, WEXITSTATUS %d\n", st, WIFEXITED(st), WEXITSTATUS(st));
  }
  FILE *w = popen("cat", "w");
  if (w) {
    errno = 0;
    int r = fputs("x\n", w), fl = fflush(w), e = errno;
    printf("popen(\"cat\", \"w\"): stream; fputs %d, fflush %d (%s)", r, fl, strerror(e));
    int st = pclose(w);
    printf(", pclose 0x%x\n", st);
  }
  pid_t pid;
  char *argv[] = {"sh", "-c", "echo '  ran'", NULL};
  fflush(stdout);
  int err = posix_spawn(&pid, "/bin/sh", NULL, NULL, argv, environ);
  printf("posix_spawn(/bin/sh): %d (%s)\n", err, strerror(err));
  fflush(stdout);
  if (!err) waitpid(pid, NULL, 0);
  int st = system("echo '  system ran'");
  printf("system: 0x%x\n", st);
  return 0;
}
