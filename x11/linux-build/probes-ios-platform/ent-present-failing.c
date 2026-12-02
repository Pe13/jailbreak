// ent-present-failing: do functions that exist but fail change behaviour with entitlements or root?
//   mode shm     : shmget(IPC_PRIVATE) (SIGSYS kills it), plus raw syscall(SYS_shmget=265) and
//                  POSIX shm_open for contrast (child 2), nonexistent syscall 9999 (3), semget (4), msgget (5). Run each in a child so a signal is reported.
//   mode locale  : newlocale() with many names, setlocale(), errno, PATH_LOCALE (honoured: a copy of LC_CTYPE under $PATH_LOCALE/en_US.UTF-8 makes the LC_CTYPE_MASK call succeed), plus stat of locale dirs
//   mode utmpx   : _PATH_UTMPX, utmpxname(), stat of the file; getutxent() reads only. pututxline NOT called.
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//          -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk ent-present-failing.c -o ent-pf
// Sign:  ldid -S ent-pf | ldid -S<xml> ent-pf   (xml: kwin_wayland's entitlements = ent-kwin.xml, etc.)
// Run:   su mobile -c './ent-pf shm'   (and as root); modes: shm locale utmpx
#include <dlfcn.h>
#include <errno.h>
#include <locale.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <utmpx.h>
#include <xlocale.h>
#include <sys/shm.h>
#include <sys/sem.h>
#include <sys/msg.h>
#include <sys/mman.h>
#include <fcntl.h>
#include <spawn.h>
extern char **environ;

static void child_shm(int which) {
  if (which == 0) {
    int id = shmget(IPC_PRIVATE, 4096, 0600 | IPC_CREAT);
    printf("  shmget -> %d errno=%d (%s)\n", id, errno, strerror(errno));
    if (id >= 0) { void *p = shmat(id, 0, 0); printf("  shmat -> %p errno=%d\n", p, errno); shmctl(id, IPC_RMID, 0); }
  } else if (which == 1) {
        long r = syscall(SYS_shmget, 0, 4096, 0600 | 01000);
    printf("  raw syscall(SYS_shmget=265) -> %ld errno=%d (%s)\n", r, errno, strerror(errno));
  } else if (which == 3) {
    long r = syscall(9999);  // nonexistent syscall number, for comparison with shmget's SIGSYS
    printf("  syscall(9999) -> %ld errno=%d\n", r, errno);
  } else if (which == 4) {
    int q = semget(IPC_PRIVATE, 1, 0600 | IPC_CREAT);  // SysV semaphores
    printf("  semget -> %d errno=%d (%s)\n", q, errno, strerror(errno));
  } else if (which == 5) {
    int q = msgget(IPC_PRIVATE, 0600 | IPC_CREAT);  // SysV message queues
    printf("  msgget -> %d errno=%d (%s)\n", q, errno, strerror(errno));
  } else {
    char nm[64]; snprintf(nm, sizeof nm, "/ent%d", getpid());
    int fd = shm_open(nm, O_CREAT | O_RDWR, 0600);
    printf("  shm_open -> %d errno=%d (%s)\n", fd, errno, strerror(errno));
    if (fd >= 0) shm_unlink(nm);
  }
  fflush(stdout);
}

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IONBF, 0);
  const char *m = argc > 1 ? argv[1] : "";
  printf("uid=%d mode=%s\n", getuid(), m);
  if (m[0] == 'c') { child_shm(m[1] - '0'); return 0; }
  if (!strcmp(m, "shm")) {
    for (int w = 0; w < 6; w++) {
      fflush(stdout);
      pid_t p; char a[8]; snprintf(a, sizeof a, "c%d", w);
      char *av[] = {argv[0], a, 0};
      int rc = posix_spawn(&p, argv[0], 0, 0, av, environ);
      if (rc) { printf("  spawn failed %d\n", rc); continue; }
      int st; waitpid(p, &st, 0);
      if (WIFSIGNALED(st)) printf("  child %d killed by signal %d\n", w, WTERMSIG(st));
      else printf("  child %d exit %d\n", w, WEXITSTATUS(st));
    }
  } else if (!strcmp(m, "locale")) {
    const char *names[] = {"C", "POSIX", "", "en_US.UTF-8", "en_US", "UTF-8", "C.UTF-8", "en_US.utf8", "en_GB.UTF-8", "de_DE.UTF-8", 0};
    for (int i = 0; names[i]; i++) {
      errno = 0;
      locale_t l = newlocale(LC_ALL_MASK, names[i], NULL);
      printf("  newlocale(LC_ALL_MASK,\"%s\") -> %p errno=%d (%s)\n", names[i], (void *)l, errno, strerror(errno));
      if (l) freelocale(l);
      errno = 0;
      locale_t l2 = newlocale(LC_CTYPE_MASK, names[i], NULL);
      printf("  newlocale(LC_CTYPE_MASK,\"%s\") -> %p errno=%d\n", names[i], (void *)l2, errno);
      if (l2) freelocale(l2);
      char *r = setlocale(LC_ALL, names[i]);
      printf("  setlocale(LC_ALL,\"%s\") -> %s\n", names[i], r ? r : "(null)");
    }
    const char *cat[] = {"COLLATE", "CTYPE", "MONETARY", "NUMERIC", "TIME", "MESSAGES"};
    int mk[] = {LC_COLLATE_MASK, LC_CTYPE_MASK, LC_MONETARY_MASK, LC_NUMERIC_MASK, LC_TIME_MASK, LC_MESSAGES_MASK};
    for (int i = 0; i < 6; i++) {  // which categories of "UTF-8" exist on the device?
      errno = 0; locale_t l = newlocale(mk[i], "UTF-8", NULL);
      printf("  newlocale(LC_%s_MASK,\"UTF-8\") -> %p errno=%d\n", cat[i], (void *)l, errno);
      if (l) freelocale(l);
    }
    const char *dirs[] = {"/usr/share/locale", "/usr/share/locale/UTF-8", "/usr/share/locale/en_US.UTF-8", "/var/jb/usr/share/locale/en_US", "/var/jb/usr/share/locale/en_US.UTF-8", "/var/jb/usr/share/locale/UTF-8", "/usr/share/locale/C", 0};
    for (int i = 0; dirs[i]; i++) { struct stat s; printf("  stat %s -> %s\n", dirs[i], stat(dirs[i], &s) ? strerror(errno) : "exists"); }
  } else if (!strcmp(m, "utmpx")) {
    printf("  _PATH_UTMPX = %s\n", _PATH_UTMPX);
    struct stat s; printf("  stat -> %s", stat(_PATH_UTMPX, &s) ? strerror(errno) : "exists");
    if (!stat(_PATH_UTMPX, &s)) printf(" size=%lld mode=%o uid=%d", (long long)s.st_size, s.st_mode & 07777, s.st_uid);
    printf("\n");
    errno = 0; int r = utmpxname("/var/jb/var/mobile/tmp/ent/none");  // only changes the name, writes nothing
    printf("  utmpxname(custom path inside /var/jb) -> %d errno=%d\n", r, errno);
    setutxent(); struct utmpx *u = getutxent(); printf("  getutxent -> %p errno=%d\n", (void *)u, errno);
    if (u) printf("  first record: user=%s line=%s type=%d\n", u->ut_user, u->ut_line, u->ut_type);
    endutxent();
  }
  return 0;
}
