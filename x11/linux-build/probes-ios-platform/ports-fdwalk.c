// ports-fdwalk: does proc_pidinfo(PROC_PIDLISTFDS) work on iOS 16.6, and can it size its own buffer?
// Background: vte 0001 (fdwalk) sizes a stack VLA from RLIMIT_NOFILE soft and fails with ENFILE when
// the soft limit is RLIM_INFINITY; at 10240 (what launchers set, FIX_STRATEGIES 8.47) it is an 80 KB VLA.
// Prints: soft/hard limits; proc_pidinfo(NULL,0) size query; listing with an exact buffer; same with
// the soft limit at 256, 10240 and RLIM_INFINITY.
// Build:  aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//           -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk ports-fdwalk.c -o ports-fdwalk && ldid -S ports-fdwalk
// Run:    /var/jb/var/mobile/tmp/ports-fdwalk   (as mobile; delete afterwards)
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <stdio.h>
#include <string.h>
#include <sys/proc_info.h>
#include <sys/resource.h>
#include <unistd.h>
#include <stdlib.h>

static void list(const char *tag) {
  struct rlimit rl;
  getrlimit(RLIMIT_NOFILE, &rl);
  int need = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, NULL, 0);
  printf("[%s] soft=%llu hard=%llu  proc_pidinfo(NULL,0) -> %d (errno %d)\n", tag,
         (unsigned long long)rl.rlim_cur, (unsigned long long)rl.rlim_max, need, need < 0 ? errno : 0);
  if (need > 0) {
    char *buf = malloc(need);
    int n = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, buf, need);
    printf("[%s]   exact buffer %d -> %d bytes = %d fds (PROC_PIDLISTFD_SIZE=%zu)\n", tag, need, n,
           n > 0 ? (int)(n / PROC_PIDLISTFD_SIZE) : 0, (size_t)PROC_PIDLISTFD_SIZE);
    free(buf);
  }
  long om = sysconf(_SC_OPEN_MAX);
  printf("[%s]   sysconf(_SC_OPEN_MAX) = %ld\n", tag, om);
}

// The listing as proposed for vte 0001 (+ios3): size the buffer from the kernel, not from the limit.
static int walk_new(int *seen, int max) {
  const int needed = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, NULL, 0);
  if (needed <= 0 || needed > 65536) return -1;
  char buffer[needed];
  const int got = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, buffer, sizeof(buffer));
  if (got <= 0 || got >= needed || got % PROC_PIDLISTFD_SIZE) return -1;
  const struct proc_fdinfo *fi = (const struct proc_fdinfo *)buffer;
  int n = got / PROC_PIDLISTFD_SIZE;
  for (int i = 0; i < n && i < max; i++) seen[i] = fi[i].proc_fd;
  return n;
}

static void walk_report(const char *tag) {
  int seen[64];
  int n = walk_new(seen, 64);
  printf("[%s] walk_new -> %d fds:", tag, n);
  for (int i = 0; i < n && i < 64; i++) printf(" %d", seen[i]);
  printf("\n");
}

int main(void) {
  for (int i = 0; i < 5; i++) open("/dev/null", O_RDONLY);
  list("start");
  walk_report("start");
  struct rlimit rl;
  getrlimit(RLIMIT_NOFILE, &rl);
  struct rlimit n = {10240, rl.rlim_max};
  printf("setrlimit(10240) -> %d\n", setrlimit(RLIMIT_NOFILE, &n));
  list("10240");
  walk_report("10240");
  for (int i = 0; i < 1000; i++) open("/dev/null", O_RDONLY);
  {
    int need = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, NULL, 0);
    int seen[2048];
    printf("[1000 more fds open] need=%d walk_new count=%d (expect 1008)\n", need, walk_new(seen, 2048));
  }
  n.rlim_cur = RLIM_INFINITY;
  printf("setrlimit(INFINITY) -> %d errno %d\n", setrlimit(RLIMIT_NOFILE, &n), errno);
  list("infinity");
  walk_report("infinity");
  return 0;
}
