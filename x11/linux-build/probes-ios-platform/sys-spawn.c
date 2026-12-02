// sys-spawn: scripts started with posix_spawn / execve / system, with and without libiosexec.
// Claims checked (filesystem-and-users.md "There is no /bin/sh", processes-and-ipc.md):
//   #!/bin/sh -> ENOENT; #!/var/jb/bin/sh -> EPERM when spawned directly; libiosexec redirects.
// Writes its own test scripts into the current directory (run it in your own directory) and
// removes them at the end.
// Build two copies, same source:
//   CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   F="-arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1"
//   B=/home/pi/repos/Procursus-roothide/build_base/iphoneos-arm64-rootless/1900/var/jb/usr
//   $CC $F sys-spawn.c -o sys-spawn-plain
//   $CC $F -DUSE_IOSEXEC -I<dir holding a copy of libiosexec.h only: build_base/include also shadows the SDK headers> sys-spawn.c -o sys-spawn-ie -L$B/lib -liosexec -Wl,-rpath,/var/jb/usr/lib
//   $CC $F -DUSE_IOSEXEC -I<dir holding a copy of libiosexec.h only: build_base/include also shadows the SDK headers> sys-spawn.c -o sys-spawn-ie-norpath -L$B/lib -liosexec
//   ldid -S each
// Run as mobile:  ./sys-spawn-plain ; ./sys-spawn-ie ; ./sys-spawn-ie-norpath (dyld error expected)
#include <dlfcn.h>
#include <errno.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef USE_IOSEXEC
#include <libiosexec.h>   // after spawn.h/unistd.h: #defines posix_spawn -> ie_posix_spawn, execve, system...
#endif

extern char **environ;

static void mk(const char *name, const char *interp) {
  FILE *f = fopen(name, "w");
  if (interp) fprintf(f, "#!%s\n", interp);
  fprintf(f, "echo \"  [script %s ran, args: $*]\"\n", name);
  fclose(f);
  chmod(name, 0755);
}

static void run_spawn(const char *what, const char *path) {
  char *argv[] = {(char *)path, "a1", NULL};
  pid_t pid = 0;
  fflush(stdout);
  int r = posix_spawn(&pid, path, NULL, NULL, argv, environ);
  if (r) { printf("%-14s posix_spawn -> %d (%s)\n", what, r, strerror(r)); return; }
  int st = 0;
  waitpid(pid, &st, 0);
  printf("%-14s posix_spawn -> 0, child %s %d\n", what, WIFEXITED(st) ? "exit" : "signal",
         WIFEXITED(st) ? WEXITSTATUS(st) : WTERMSIG(st));
}

static void run_exec(const char *what, const char *path) {
  fflush(stdout);
  pid_t p = fork();
  if (p == 0) {
    char *argv[] = {(char *)path, "a1", NULL};
    execve(path, argv, environ);
    printf("%-14s execve -> -1 errno %d (%s)\n", what, errno, strerror(errno));
    fflush(stdout);
    _exit(99);
  }
  int st = 0;
  waitpid(p, &st, 0);
  if (WIFEXITED(st) && WEXITSTATUS(st) != 99) printf("%-14s execve ran, exit %d\n", what, WEXITSTATUS(st));
}

static void run_system(const char *what, const char *path) {
  char cmd[256];
  snprintf(cmd, sizeof cmd, "%s a1", path);
  fflush(stdout);
#ifdef USE_IOSEXEC
  int r = system(cmd);
#else
  // the SDK marks system() unavailable on iOS; call it through dlsym
  int (*sysp)(const char *) = (int (*)(const char *))dlsym(RTLD_DEFAULT, "system");
  int r = sysp ? sysp(cmd) : -999;
#endif
  printf("%-14s system(\"%s\") -> 0x%x\n", what, cmd, r);
}

int main(void) {
  setvbuf(stdout, NULL, _IOLBF, 0);
#ifdef USE_IOSEXEC
  puts("== linked with libiosexec (posix_spawn/execve/system are the ie_ versions)");
#else
  puts("== NOT linked with libiosexec");
#endif
  struct { const char *file, *interp; } t[] = {
      {"t-binsh.sh", "/bin/sh"},
      {"t-jbsh.sh", "/var/jb/bin/sh"},
      {"t-dash.sh", "/var/jb/usr/bin/dash"},
      {"t-envsh.sh", "/usr/bin/env sh"},
      {"t-jbenv.sh", "/var/jb/usr/bin/env sh"},
      {"t-sysbin.sh", "/bin/df"},                   // interpreter is an Apple binary outside /var/jb
      {"t-jbbin.sh", "/var/jb/usr/bin/true"},       // interpreter is a Mach-O under /var/jb
      {"t-nointerp.sh", NULL},
  };
  char cwd[512], full[600];
  getcwd(cwd, sizeof cwd);
  for (unsigned i = 0; i < sizeof t / sizeof *t; i++) mk(t[i].file, t[i].interp);
  for (unsigned i = 0; i < sizeof t / sizeof *t; i++) {
    snprintf(full, sizeof full, "%s/%s", cwd, t[i].file);
    printf("-- %s (#!%s)\n", t[i].file, t[i].interp ? t[i].interp : "(none)");
    run_spawn("absolute", full);
    run_exec("absolute", full);
    run_system("absolute", full);
  }
  // posix_spawn of a real binary with an absolute prefix path: sanity
  run_spawn("true", "/var/jb/usr/bin/true");
  // posix_spawnp finding a script on PATH
  {
    setenv("PATH", cwd, 1);
    char *argv[] = {"t-jbsh.sh", NULL};
    pid_t pid;
    fflush(stdout);
    int r = posix_spawnp(&pid, "t-jbsh.sh", NULL, NULL, argv, environ);
    if (r) printf("posix_spawnp(t-jbsh.sh) -> %d (%s)\n", r, strerror(r));
    else { int st; waitpid(pid, &st, 0); printf("posix_spawnp(t-jbsh.sh) -> 0, exit %d\n", WEXITSTATUS(st)); }
  }
  for (unsigned i = 0; i < sizeof t / sizeof *t; i++) unlink(t[i].file);
  return 0;
}
