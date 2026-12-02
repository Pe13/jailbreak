// sys-limits: platform-basics.md claims, measured on the device.
//   - thread stack sizes (multiples of 16 KiB), default thread stack, main stack size and how
//     much of it can really be used, and -Wl,-stack_size
//   - RLIMIT_NOFILE soft/hard, kern.maxfilesperproc, EMFILE at the soft limit, raising it
//   - sem_init (ENOSYS?), sem_open, dispatch_semaphore
//   - pty: TIOCSWINSZ on the master before/after opening the slave
//   - fork()
//   - /proc, /dev/dri, udev, systemd, VA-API paths
// Build (two copies; the second asks for an 8 MiB main stack):
//   CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   F="-arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1"
//   $CC $F sys-limits.c -o sys-limits
//   $CC $F sys-limits.c -o sys-limits-bigstack -Wl,-stack_size,0x800000
//   ldid -S sys-limits; ldid -S sys-limits-bigstack
// Run as mobile from /var/jb/var/mobile/tmp/sys:  ./sys-limits all   (modes: stack, nofile,
//   sem, pty, fork, paths; "stackuse" is spawned by "stack" itself)
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <semaphore.h>
#include <setjmp.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>
#include <dlfcn.h>

extern char **environ;
static char *self;

static void *report_thread(void *a) {
  pthread_t t = pthread_self();
  printf("  thread: pthread_get_stacksize_np=%zu\n", pthread_get_stacksize_np(t));
  return a;
}

static void try_stack(size_t sz, const char *what) {
  pthread_attr_t at;
  pthread_attr_init(&at);
  int r = pthread_attr_setstacksize(&at, sz);
  printf("setstacksize(%zu, %s) -> %d (%s)\n", sz, what, r, r ? strerror(r) : "ok");
  if (r == 0) {
    pthread_t th;
    int c = pthread_create(&th, &at, report_thread, NULL);
    printf("  pthread_create -> %d (%s)\n", c, c ? strerror(c) : "ok");
    if (c == 0) pthread_join(th, NULL);
  }
  pthread_attr_destroy(&at);
}

static void *dflt_thread(void *a) { return report_thread(a); }

static sigjmp_buf jb;
static volatile char *deepest;
static void onsig(int s) { siglongjmp(jb, s); }

// Touch the stack downward page by page until the kernel faults; report the depth.
static void stackuse(void) {
  static char altstack[1 << 16];
  stack_t ss = {.ss_sp = altstack, .ss_size = sizeof altstack};
  sigaltstack(&ss, NULL);
  struct sigaction sa;
  memset(&sa, 0, sizeof sa);
  sa.sa_handler = onsig;
  sa.sa_flags = SA_ONSTACK | SA_NODEFER;
  sigaction(SIGBUS, &sa, NULL);
  sigaction(SIGSEGV, &sa, NULL);
  char *top = (char *)__builtin_frame_address(0);
  int s = sigsetjmp(jb, 1);
  if (s == 0) {
    for (size_t off = 0;; off += 4096) {
      volatile char *p = top - off;
      *p = 1;
      deepest = (char *)p;
    }
  }
  printf("  main stack: signal %d after touching %zu KiB below the frame\n", s,
         (size_t)(top - (char *)deepest) / 1024);
}

static void stack(void) {
  printf("getpagesize=%d  PTHREAD_STACK_MIN=%d\n", getpagesize(), (int)PTHREAD_STACK_MIN);
  pthread_t m = pthread_self();
  printf("main: pthread_get_stacksize_np=%zu  pthread_main_np=%d\n", pthread_get_stacksize_np(m),
         pthread_main_np());
  struct rlimit rl;
  getrlimit(RLIMIT_STACK, &rl);
  printf("main: RLIMIT_STACK cur=%llu max=%llu\n", (unsigned long long)rl.rlim_cur,
         (unsigned long long)rl.rlim_max);
  pthread_t t;
  pthread_create(&t, NULL, dflt_thread, NULL);
  pthread_join(t, NULL);
  size_t K = 16384;
  try_stack(K, "16K");
  try_stack(K + 1, "16K+1");
  try_stack(K - 1, "16K-1");
  try_stack(K - 4096, "16K-4K");
  try_stack(K + 4096, "16K+4K");
  try_stack(2 * K, "32K");
  try_stack(3 * K, "48K");
  try_stack(1 << 20, "1M");
  try_stack(4096, "4K");
  try_stack(8192, "8K");
  try_stack(0, "0");
  try_stack(1000000, "1000000 (not a multiple)");
  try_stack(8 * 1024 * 1024, "8M");
  // how much of the main stack can really be used: run in a child so a crash is harmless
  pid_t pid;
  char *argv[] = {self, "stackuse", NULL};
  fflush(stdout);
  int r = posix_spawn(&pid, self, NULL, NULL, argv, environ);
  int st = 0;
  if (r == 0) waitpid(pid, &st, 0);
  printf("stackuse child: spawn=%d status=0x%x\n", r, st);
}

static void nofile(void) {
  struct rlimit rl;
  getrlimit(RLIMIT_NOFILE, &rl);
  printf("RLIMIT_NOFILE cur=%llu max=%llu (RLIM_INFINITY=%llu)\n", (unsigned long long)rl.rlim_cur,
         (unsigned long long)rl.rlim_max, (unsigned long long)RLIM_INFINITY);
  int v = 0;
  size_t l = sizeof v;
  sysctlbyname("kern.maxfilesperproc", &v, &l, NULL, 0);
  printf("kern.maxfilesperproc=%d\n", v);
  sysctlbyname("kern.maxfiles", &v, &l, NULL, 0);
  printf("kern.maxfiles=%d\n", v);
  printf("OPEN_MAX=%d\n", 10240);
  // open until failure at the soft limit
  int n = 0, fd, e = 0;
  int fds[20000];
  while ((fd = open("/dev/null", O_RDONLY)) >= 0 && n < 20000) fds[n++] = fd;
  e = errno;
  printf("opened %d more fds before open() failed: errno %d (%s); last fd %d\n", n, e, strerror(e),
         n ? fds[n - 1] : -1);
  for (int i = 0; i < n; i++) close(fds[i]);
  // raise
  struct rlimit nl = {10240, rl.rlim_max};
  int rr = setrlimit(RLIMIT_NOFILE, &nl);
  printf("setrlimit(10240, hard) -> %d errno %d (%s)\n", rr, rr ? errno : 0, rr ? strerror(errno) : "ok");
  getrlimit(RLIMIT_NOFILE, &rl);
  printf("  now cur=%llu max=%llu\n", (unsigned long long)rl.rlim_cur, (unsigned long long)rl.rlim_max);
  n = 0;
  while ((fd = open("/dev/null", O_RDONLY)) >= 0 && n < 20000) fds[n++] = fd;
  printf("  opened %d fds, then errno %d (%s)\n", n, errno, strerror(errno));
  for (int i = 0; i < n; i++) close(fds[i]);
  struct rlimit beyond = {1000000, rl.rlim_max};
  rr = setrlimit(RLIMIT_NOFILE, &beyond);
  printf("setrlimit(cur=1000000, hard unchanged) -> %d errno %d (%s)\n", rr, rr ? errno : 0, rr ? strerror(errno) : "ok");
  struct rlimit infcur = {RLIM_INFINITY, rl.rlim_max};
  rr = setrlimit(RLIMIT_NOFILE, &infcur);
  printf("setrlimit(cur=INFINITY, hard unchanged) -> %d errno %d (%s)\n", rr, rr ? errno : 0, rr ? strerror(errno) : "ok");
  getrlimit(RLIMIT_NOFILE, &rl);
  printf("  now cur=%llu max=%llu\n", (unsigned long long)rl.rlim_cur, (unsigned long long)rl.rlim_max);
  struct rlimit again = {10240, rl.rlim_max};
  setrlimit(RLIMIT_NOFILE, &again);
  // lowering the hard limit is one-way for a non-root process: done last
  struct rlimit big = {20000, 20000};
  rr = setrlimit(RLIMIT_NOFILE, &big);
  printf("setrlimit(20000, 20000) -> %d errno %d (%s)\n", rr, rr ? errno : 0, rr ? strerror(errno) : "ok");
  struct rlimit inf = {RLIM_INFINITY, RLIM_INFINITY};
  rr = setrlimit(RLIMIT_NOFILE, &inf);
  printf("setrlimit(INFINITY, INFINITY) after the hard limit was lowered to 20000 -> %d errno %d (%s)\n", rr, rr ? errno : 0, rr ? strerror(errno) : "ok");
  // a child inherits the raised limit?
  getrlimit(RLIMIT_NOFILE, &rl);
  printf("  final cur=%llu max=%llu\n", (unsigned long long)rl.rlim_cur, (unsigned long long)rl.rlim_max);
}

static void sem(void) {
  sem_t s;
  errno = 0;
  int r = sem_init(&s, 0, 1);
  printf("sem_init -> %d errno %d (%s)\n", r, errno, strerror(errno));
  errno = 0;
  r = sem_init(&s, 1, 1);
  printf("sem_init(pshared=1) -> %d errno %d (%s)\n", r, errno, strerror(errno));
  char name[32];
  snprintf(name, sizeof name, "/syssem%d", getpid());
  errno = 0;
  sem_t *ns = sem_open(name, O_CREAT | O_EXCL, 0600, 1);
  printf("sem_open(%s) -> %s errno %d (%s)\n", name, ns == SEM_FAILED ? "SEM_FAILED" : "ok", errno,
         strerror(errno));
  if (ns != SEM_FAILED) {
    printf("  sem_wait -> %d, sem_post -> %d\n", sem_wait(ns), sem_post(ns));
    sem_close(ns);
    sem_unlink(name);
  }
  dispatch_semaphore_t d = dispatch_semaphore_create(1);
  long w = dispatch_semaphore_wait(d, DISPATCH_TIME_NOW);
  printf("dispatch_semaphore_wait(1) -> %ld; second -> %ld (nonzero = timed out, as expected)\n", w,
         dispatch_semaphore_wait(d, DISPATCH_TIME_NOW));
}

static void pty(void) {
  for (int variant = 0; variant < 2; variant++) {
    int m = posix_openpt(O_RDWR | O_NOCTTY);
    printf("pty variant %d (%s): posix_openpt -> %d\n", variant,
           variant == 0 ? "TIOCSWINSZ on master before slave is opened" : "slave opened first", m);
    if (m < 0) continue;
    printf("  grantpt %d unlockpt %d\n", grantpt(m), unlockpt(m));
    char *sn = ptsname(m);
    printf("  ptsname %s\n", sn ? sn : "(null)");
    struct winsize ws = {24, 80, 0, 0}, got;
    int slave = -1;
    if (variant == 1) slave = open(sn, O_RDWR | O_NOCTTY);
    errno = 0;
    int r = ioctl(m, TIOCSWINSZ, &ws);
    printf("  ioctl(master, TIOCSWINSZ 24x80) -> %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "ok");
    memset(&got, 0, sizeof got);
    r = ioctl(m, TIOCGWINSZ, &got);
    printf("  ioctl(master, TIOCGWINSZ) -> %d %dx%d\n", r, got.ws_row, got.ws_col);
    if (variant == 0) {
      slave = open(sn, O_RDWR | O_NOCTTY);
      printf("  open slave -> %d\n", slave);
      errno = 0;
      r = ioctl(m, TIOCSWINSZ, &ws);
      printf("  after slave open: ioctl(master, TIOCSWINSZ 24x80) -> %d errno %d (%s)\n", r, r ? errno : 0,
             r ? strerror(errno) : "ok");
      memset(&got, 0, sizeof got);
      r = ioctl(slave, TIOCGWINSZ, &got);
      printf("  ioctl(slave, TIOCGWINSZ) -> %d %dx%d\n", r, got.ws_row, got.ws_col);
      // also on the slave fd
      errno = 0;
      struct winsize w2 = {50, 100, 0, 0};
      r = ioctl(slave, TIOCSWINSZ, &w2);
      printf("  ioctl(slave, TIOCSWINSZ 50x100) -> %d errno %d\n", r, r ? errno : 0);
    }
    if (slave >= 0) close(slave);
    close(m);
  }
}

static void forkp(void) {
  fflush(stdout);
  pid_t p = fork();
  if (p == 0) {
    printf("  child after fork: pid %d, ppid %d\n", getpid(), getppid());
    fflush(stdout);
    char *argv[] = {"/var/jb/usr/bin/true", NULL};
    execve(argv[0], argv, environ);
    _exit(77);
  }
  int st = 0;
  if (p > 0) waitpid(p, &st, 0);
  printf("fork() -> %d errno %d (%s); child status 0x%x (exec of true then exit 0 expected: 0x0)\n", (int)p,
         p < 0 ? errno : 0, p < 0 ? strerror(errno) : "ok", st);
  // fork with threads
  fflush(stdout);
  pthread_t t;
  pthread_create(&t, NULL, dflt_thread, NULL);
  pthread_join(t, NULL);
  p = fork();
  if (p == 0) _exit(5);
  st = 0;
  if (p > 0) waitpid(p, &st, 0);
  printf("fork() after creating a thread -> %d; child exit status %d (5 expected)\n", (int)p, WEXITSTATUS(st));
}

static void paths(void) {
  const char *ps[] = {"/proc", "/proc/self", "/dev/dri", "/sys", "/run", "/run/udev", "/run/systemd",
                      "/lib/systemd", "/usr/lib/systemd", "/etc/pam.d", "/usr/lib/libudev.dylib",
                      "/usr/lib/libva.dylib", "/dev/dri/card0", "/bin/sh", "/bin/bash", "/usr/bin/env",
                      "/etc/passwd", "/etc/resolv.conf", "/etc/hosts", "/usr/bin/python3", "/tmp",
                      "/var/jb", "/var/jb/tmp", "/var/jb/bin/sh", "/var/jb/usr/lib/libudev.dylib",
                      "/var/jb/usr/lib/libva.dylib", "/var/jb/etc/pam.d"};
  for (unsigned i = 0; i < sizeof ps / sizeof *ps; i++) {
    struct stat st;
    int r = lstat(ps[i], &st);
    printf("  lstat %-34s %s\n", ps[i], r ? strerror(errno) : (S_ISLNK(st.st_mode) ? "exists (symlink)" : "exists"));
  }
  const char *libs[] = {"libudev.dylib", "libudev.1.dylib", "libva.dylib", "libpam.dylib", "libsystemd.dylib",
                        "libgbm.dylib", "libdrm.dylib"};
  for (unsigned i = 0; i < sizeof libs / sizeof *libs; i++) {
    char p[128];
    snprintf(p, sizeof p, "/usr/lib/%s", libs[i]);
    void *h = dlopen(p, RTLD_LAZY);
    printf("  dlopen(%s) -> %s\n", p, h ? "loaded" : dlerror());
  }
}

int main(int argc, char **argv) {
  self = argv[0];
  setvbuf(stdout, NULL, _IOLBF, 0);
  const char *m = argc > 1 ? argv[1] : "all";
  int all = !strcmp(m, "all");
  if (!strcmp(m, "stackuse")) {
    printf("  main thread pthread_get_stacksize_np=%zu\n", pthread_get_stacksize_np(pthread_self()));
    stackuse();
    fflush(stdout);
    _exit(0);
  }
  if (all || !strcmp(m, "stack")) { puts("== stack"); stack(); }
  if (all || !strcmp(m, "nofile")) { puts("== nofile"); nofile(); }
  if (all || !strcmp(m, "sem")) { puts("== sem"); sem(); }
  if (all || !strcmp(m, "pty")) { puts("== pty"); pty(); }
  if (all || !strcmp(m, "fork")) { puts("== fork"); forkp(); }
  if (all || !strcmp(m, "paths")) { puts("== paths"); paths(); }
  return 0;
}
