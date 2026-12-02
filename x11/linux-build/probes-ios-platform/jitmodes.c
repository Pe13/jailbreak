// jitmodes: which ways of getting JIT code memory work on this iOS, for this signing?
// The techniques Ladybird and MeloNX use (patch 0012 uses the first):
//   rx-first   map R+X, mprotect R+W, write, mprotect R+X, run        (Ladybird, Firefox 0012)
//   rw-first   map R+W, write, mprotect R+X, run      (MeloNX with dynamic-codesigning or CS_DEBUGGED)
//   none-first map PROT_NONE (a reservation, as SpiderMonkey does), mprotect R+W, write,
//              mprotect R+X, run
//   fixed-rw   reserve PROT_NONE, commit with mmap(MAP_FIXED) R+W (SpiderMonkey's original
//              Darwin commit without MAP_JIT), write, mprotect R+X, run
//   rwx        map R+W+X, write, run
//   map-jit    map R+W+X with MAP_JIT
//   dual       map R+X, vm_remap a second view, vm_protect it R+W, write there, run the R+X view
//              (MeloNX on iOS 26 with TXM)
// Also prints the process's code-signing flags (csops): CS_DEBUGGED is what a debugger sets.
// Each test runs in its own process (the probe spawns itself), so a fault in one doesn't stop
// the others.
#include <errno.h>
#include <libkern/OSCacheControl.h>
#include <mach/mach.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);
#define CS_DEBUGGED 0x10000000
#define CS_GET_TASK_ALLOW 0x00000004
#define CS_PLATFORM_BINARY 0x04000000

static const uint32_t code42[] = {0x52800540, 0xd65f03c0};  // mov w0, #42; ret
static const size_t PG = 16384;

static int run(void *rx) {
  sys_icache_invalidate(rx, sizeof code42);
  return ((int (*)(void))rx)();
}

static int rx_first(void) {
  void *p = mmap(NULL, PG, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANON, -1, 0);
  if (p == MAP_FAILED) return printf("mmap RX errno %d\n", errno), 1;
  if (mprotect(p, PG, PROT_READ | PROT_WRITE)) return printf("mprotect RW errno %d\n", errno), 1;
  memcpy(p, code42, sizeof code42);
  if (mprotect(p, PG, PROT_READ | PROT_EXEC)) return printf("mprotect RX errno %d\n", errno), 1;
  return printf("ran: %d\n", run(p)), 0;
}

static int rw_first(void) {
  void *p = mmap(NULL, PG, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
  memcpy(p, code42, sizeof code42);
  if (mprotect(p, PG, PROT_READ | PROT_EXEC)) return printf("mprotect RX errno %d\n", errno), 1;
  return printf("ran: %d\n", run(p)), 0;
}

static int none_first(void) {
  void *p = mmap(NULL, PG, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
  if (mprotect(p, PG, PROT_READ | PROT_WRITE)) return printf("mprotect RW errno %d\n", errno), 1;
  memcpy(p, code42, sizeof code42);
  if (mprotect(p, PG, PROT_READ | PROT_EXEC)) return printf("mprotect RX errno %d\n", errno), 1;
  return printf("ran: %d\n", run(p)), 0;
}

static int fixed_rw(void) {
  char *b = mmap(NULL, 64u << 20, PROT_NONE, MAP_NORESERVE | MAP_PRIVATE | MAP_ANON, -1, 0);
  void *p = mmap(b, PG, PROT_READ | PROT_WRITE, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0);
  if (p != b) return printf("commit errno %d\n", errno), 1;
  memcpy(p, code42, sizeof code42);
  if (mprotect(p, PG, PROT_READ | PROT_EXEC)) return printf("mprotect RX errno %d\n", errno), 1;
  return printf("ran: %d\n", run(p)), 0;
}

static int rwx(void) {
  void *p = mmap(NULL, PG, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANON, -1, 0);
  if (p == MAP_FAILED) return printf("mmap RWX errno %d\n", errno), 1;
  memcpy(p, code42, sizeof code42);
  return printf("ran: %d\n", run(p)), 0;
}

static int map_jit(void) {
  void *p = mmap(NULL, PG, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANON | MAP_JIT, -1, 0);
  if (p == MAP_FAILED) return printf("mmap MAP_JIT errno %d\n", errno), 1;
  memcpy(p, code42, sizeof code42);
  return printf("ran: %d\n", run(p)), 0;
}

static int dual(void) {
  void *rx = mmap(NULL, PG, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANON, -1, 0);
  if (rx == MAP_FAILED) return printf("mmap RX errno %d\n", errno), 1;
  vm_address_t rw = 0;
  vm_prot_t cur, max;
  kern_return_t kr = vm_remap(mach_task_self(), &rw, PG, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                              (vm_address_t)rx, FALSE, &cur, &max, VM_INHERIT_NONE);
  if (kr) return printf("vm_remap %d\n", kr), 1;
  kr = vm_protect(mach_task_self(), rw, PG, FALSE, VM_PROT_READ | VM_PROT_WRITE);
  if (kr) return printf("vm_protect RW %d (cur %d max %d)\n", kr, cur, max), 1;
  memcpy((void *)rw, code42, sizeof code42);
  return printf("ran: %d\n", run(rx)), 0;
}

extern char **environ;
static const char *self;

static void test(const char *name, int (*fn)(void)) {
  (void)fn;
  printf("  %-10s ", name);
  fflush(stdout);
  pid_t pid;
  char *argv[] = {(char *)self, (char *)name, NULL};
  if (posix_spawn(&pid, self, NULL, NULL, argv, environ)) return (void)printf("spawn failed\n");
  int st;
  waitpid(pid, &st, 0);
  if (WIFSIGNALED(st)) printf("killed by signal %d\n", WTERMSIG(st));
}

int main(int argc, char **argv) {
  self = argv[0];
  if (argc > 1) {
    if (!strcmp(argv[1], "rx-first")) return rx_first();
    if (!strcmp(argv[1], "rw-first")) return rw_first();
    if (!strcmp(argv[1], "none-first")) return none_first();
    if (!strcmp(argv[1], "fixed-rw")) return fixed_rw();
    if (!strcmp(argv[1], "rwx")) return rwx();
    if (!strcmp(argv[1], "map-jit")) return map_jit();
    if (!strcmp(argv[1], "dual")) return dual();
    return 2;
  }
  uint32_t flags = 0;
  csops(getpid(), 0, &flags, sizeof flags);
  printf("csops flags 0x%08x: debugged %d, get-task-allow %d, platform %d\n", flags, !!(flags & CS_DEBUGGED),
         !!(flags & CS_GET_TASK_ALLOW), !!(flags & CS_PLATFORM_BINARY));
  test("rx-first", rx_first);
  test("rw-first", rw_first);
  test("none-first", none_first);
  test("fixed-rw", fixed_rw);
  test("rwx", rwx);
  test("map-jit", map_jit);
  test("dual", dual);
  return 0;
}
