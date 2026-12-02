// ports-libc: are libc/libSystem APIs that port patches treat as unavailable or missing on
// iOS really missing on iOS 16.6? Each is found with dlsym and then used.
//   wordexp/wordfree  (dunst, gnome-text-editor, waybar, grim, imv, boost-games: "unavailable")
//   system()          (babl, gimp, zero-ad, mozjs shell: "unavailable")
//   fork()            (mozjs shell: "unavailable")
//   ppoll             (wayland 0002: "iOS has no ppoll")
//   pipe2             (swayimg 0004: "does not expose pipe2")
//   timer_create      (fuzzel 0003: "no POSIX interval timers")
//   shmget/shmat      (mutter 0002, kwin-ios-fixes: "no SysV shm; SIGSYS")
//   NSLookupAndBindSymbol, NSAddressOfSymbol, NSCreateObjectFileImageFromFile, NSLinkModule
//                     (cmake kwsys, zero-ad-fcollada: "no such API on iOS")
//   __muloti4         (webkitgtk 0003: "no compiler-rt builtins")
//   getutxent/pututxline (foot: "no utmp on iOS")
//   sem_init is covered by xios-semaphore.h, not repeated here.
// Build:  aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//           -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk ports-libc.c -o ports-libc && ldid -S ports-libc
// Run:    su mobile -c '/var/jb/var/mobile/tmp/ports/ports-libc'   (re-execs itself with "shm"
//         to see whether shmget kills the process)
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <poll.h>
#include <time.h>
#include <unistd.h>

extern char **environ;
static void *sym(const char *n) {
  void *p = dlsym(RTLD_DEFAULT, n);
  Dl_info i;
  printf("%-34s %s %s\n", n, p ? "PRESENT" : "absent ", (p && dladdr(p, &i) && i.dli_fname) ? i.dli_fname : "");
  return p;
}

typedef struct { size_t we_wordc; char **we_wordv; size_t we_offs; char pad[64]; } wexp_t;

int main(int argc, char **argv) {
  if (argc > 1 && !strcmp(argv[1], "shm")) {
    int (*shmget_)(int, size_t, int) = dlsym(RTLD_DEFAULT, "shmget");
    void *(*shmat_)(int, const void *, int) = dlsym(RTLD_DEFAULT, "shmat");
    int (*shmdt_)(const void *) = dlsym(RTLD_DEFAULT, "shmdt");
    int id = shmget_(0, 4096, 0600 | 01000 /*IPC_CREAT*/);
    printf("shmget(IPC_PRIVATE) = %d errno=%d (%s)\n", id, errno, strerror(errno));
    if (id >= 0) {
      char *p = shmat_(id, 0, 0);
      printf("shmat = %p errno=%d\n", p, errno);
      if (p != (void *)-1) { strcpy(p, "hi"); printf("write ok: %s\n", p); shmdt_(p); }
    }
    return 0;
  }
  printf("== symbols ==\n");
  int (*wordexp_)(const char *, wexp_t *, int) = sym("wordexp");
  void (*wordfree_)(wexp_t *) = sym("wordfree");
  int (*system_)(const char *) = sym("system");
  pid_t (*fork_)(void) = sym("fork");
  int (*ppoll_)(struct pollfd *, unsigned, const struct timespec *, const void *) = sym("ppoll");
  int (*pipe2_)(int[2], int) = sym("pipe2");
  int (*timer_create_)(int, void *, void *) = sym("timer_create");
  sym("shmget"); sym("shmat");
  sym("NSLookupAndBindSymbol"); sym("NSAddressOfSymbol");
  sym("NSCreateObjectFileImageFromFile"); sym("NSLinkModule");
  void *(*muloti4)(void) = sym("__muloti4"); (void)muloti4;
  void *(*getutxent_)(void) = sym("getutxent"); sym("pututxline"); sym("setutxent");

  printf("== use ==\n");
  if (wordexp_) {
    wexp_t we; memset(&we, 0, sizeof we);
    setenv("XP_HOME", "/var/jb/x", 1);
    int r = wordexp_("$XP_HOME/a*b \"c d\" ~", &we, 1 /*WRDE_NOCMD*/);
    printf("wordexp -> %d, wordc=%zu\n", r, r == 0 ? we.we_wordc : 0);
    for (size_t k = 0; r == 0 && k < we.we_wordc; k++) printf("  word[%zu]=%s\n", k, we.we_wordv[k]);
    if (r == 0 && wordfree_) wordfree_(&we);
    r = wordexp_("$(echo hi)", &we, 1);
    printf("wordexp with command substitution + WRDE_NOCMD -> %d (WRDE_CMDSUB=%d)\n", r, 4);
  }
  if (system_) {
    int r = system_("exit 3");
    printf("system(\"exit 3\") -> 0x%x (exit %d) errno=%d\n", r, WEXITSTATUS(r), errno);
    r = system_("/var/jb/usr/bin/true");
    printf("system(\"/var/jb/usr/bin/true\") -> 0x%x\n", r);
    printf("/bin/sh exists: %s\n", access("/bin/sh", X_OK) == 0 ? "yes" : "no");
  }
  if (fork_) {
    pid_t p = fork_();
    if (p == 0) _exit(7);
    int st = 0; if (p > 0) waitpid(p, &st, 0);
    printf("fork -> %d errno=%d child status %d\n", p, errno, WEXITSTATUS(st));
  }
  if (ppoll_) {
    int fds[2]; pipe(fds);
    struct pollfd pf = {fds[0], POLLIN, 0};
    struct timespec ts = {0, 50 * 1000000};
    time_t t0 = time(0);
    int r = ppoll_(&pf, 1, &ts, NULL);
    printf("ppoll empty pipe 50ms -> %d (t=%lds)\n", r, (long)(time(0) - t0));
    write(fds[1], "x", 1);
    r = ppoll_(&pf, 1, &ts, NULL);
    printf("ppoll with data -> %d revents=0x%x errno=%d\n", r, pf.revents, errno);
  }
  if (pipe2_) {
    int fds[2];
    int r = pipe2_(fds, O_CLOEXEC | O_NONBLOCK);
    printf("pipe2(O_CLOEXEC|O_NONBLOCK) -> %d errno=%d  fdflags=%d fl=0x%x\n", r, errno,
           r == 0 ? fcntl(fds[0], F_GETFD) : -1, r == 0 ? fcntl(fds[0], F_GETFL) : -1);
  }
  if (timer_create_) {
    char tid[16] = {0};
    int r = timer_create_(1 /*CLOCK_MONOTONIC?*/, NULL, tid);
    printf("timer_create -> %d errno=%d\n", r, errno);
  }
  if (getutxent_) {
    void *u = getutxent_();
    printf("getutxent -> %p errno=%d\n", u, errno);
  }
  // shmget in a child, to see if the process dies
  posix_spawn_file_actions_t fa; (void)fa;
  pid_t pid;
  char *args[] = {argv[0], "shm", NULL};
  fflush(stdout);
  int rc = posix_spawn(&pid, argv[0], NULL, NULL, args, environ);
  if (rc == 0) {
    int st = 0; waitpid(pid, &st, 0);
    if (WIFSIGNALED(st)) printf("shm child killed by signal %d\n", WTERMSIG(st));
    else printf("shm child exited %d\n", WEXITSTATUS(st));
  } else printf("spawn self failed %d\n", rc);
  return 0;
}
