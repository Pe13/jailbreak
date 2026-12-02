// sysapis: are the system calls Firefox's port treats as missing on iOS really missing on
// iOS 16? Each is looked up with dlsym (the SDK marks them unavailable on iOS, or doesn't
// declare them) and then used:
//   posix_spawn_file_actions_addchdir_np   (patch 0010: workdir returned ENOTSUP)
//   responsibility_spawnattrs_setdisclaim  (patch 0010: disclaim kept to macOS)
//   accept4, socket(SOCK_CLOEXEC|SOCK_NONBLOCK) (patch 0005: emulated with fcntl)
//   MAP_JIT, pthread_jit_write_protect_np/_supported_np, pthread_jit_write_with_callback_np
//     (patches 0004/0012: "MAP_JIT fails, no fast W^X before iOS 17.4")
// Run as mobile from /var/jb/var/mobile/tmp; sign once as Firefox is signed and once with
// dynamic-codesigning added, to see what MAP_JIT depends on.
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <libkern/OSCacheControl.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static void *sym(const char *name) {
  void *p = dlsym(RTLD_DEFAULT, name);
  Dl_info info;
  const char *lib = (p && dladdr(p, &info) && info.dli_fname) ? info.dli_fname : "";
  const char *base = strrchr(lib, '/');
  printf("  %-42s %s %s\n", name, p ? "present" : "ABSENT", base ? base + 1 : "");
  return p;
}

static void spawn_chdir(void) {
  int (*addchdir)(posix_spawn_file_actions_t *, const char *) =
      (int (*)(posix_spawn_file_actions_t *, const char *))sym("posix_spawn_file_actions_addchdir_np");
  if (!addchdir) return;
  posix_spawn_file_actions_t fa;
  posix_spawn_file_actions_init(&fa);
  int pipefd[2];
  pipe(pipefd);
  posix_spawn_file_actions_adddup2(&fa, pipefd[1], 1);
  int rv = addchdir(&fa, "/var/jb/usr");
  printf("    addchdir(/var/jb/usr) -> %d\n", rv);
  pid_t pid;
  char *argv[] = {"pwd", NULL};
  rv = posix_spawn(&pid, "/var/jb/bin/pwd", &fa, NULL, argv, environ);
  close(pipefd[1]);
  char buf[256] = "";
  if (rv == 0) {
    ssize_t n = read(pipefd[0], buf, sizeof buf - 1);
    if (n > 0) buf[n - 1] = 0;
    waitpid(pid, NULL, 0);
  }
  printf("    posix_spawn(pwd) -> %d, child printed \"%s\"\n", rv, buf);
  close(pipefd[0]);
  posix_spawn_file_actions_destroy(&fa);
}

static void disclaim(void) {
  int (*fn)(posix_spawnattr_t *, int) = (int (*)(posix_spawnattr_t *, int))sym("responsibility_spawnattrs_setdisclaim");
  if (!fn) return;
  posix_spawnattr_t a;
  posix_spawnattr_init(&a);
  int rv = fn(&a, 1);
  pid_t pid;
  char *argv[] = {"true", NULL};
  int sv = posix_spawn(&pid, "/var/jb/usr/bin/true", NULL, &a, argv, environ);
  if (sv == 0) waitpid(pid, NULL, 0);
  printf("    setdisclaim -> %d, posix_spawn(true) with it -> %d\n", rv, sv);
  posix_spawnattr_destroy(&a);
}

static void sockets(void) {
  int (*acc4)(int, struct sockaddr *, socklen_t *, int) = (int (*)(int, struct sockaddr *, socklen_t *, int))sym("accept4");
  (void)acc4;
  // Linux values; Darwin's headers don't define them.
  int s = socket(AF_UNIX, SOCK_STREAM | 0x80000 /* SOCK_CLOEXEC */, 0);
  printf("    socket(SOCK_STREAM|SOCK_CLOEXEC 0x80000) -> %d errno %d\n", s, s < 0 ? errno : 0);
  if (s >= 0) close(s);
  s = socket(AF_UNIX, SOCK_STREAM | 0x10000000 /* compat value */, 0);
  printf("    socket(SOCK_STREAM|0x10000000) -> %d errno %d\n", s, s < 0 ? errno : 0);
  if (s >= 0) close(s);
}

// mov w0, #42 ; ret
static const uint32_t code42[] = {0x52800540, 0xd65f03c0};

static int write_code(void *ctx) {
  memcpy(ctx, code42, sizeof code42);
  return 0;
}

static void jit(void) {
  void (*protect)(int) = (void (*)(int))sym("pthread_jit_write_protect_np");
  int (*supported)(void) = (int (*)(void))sym("pthread_jit_write_protect_supported_np");
  int (*with_cb)(int (*)(void *), void *) = (int (*)(int (*)(void *), void *))sym("pthread_jit_write_with_callback_np");
  (void)with_cb;
  if (supported) printf("    pthread_jit_write_protect_supported_np() -> %d\n", supported());

  size_t len = 16384;
  void *p = mmap(NULL, len, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANON | MAP_JIT, -1, 0);
  printf("    mmap(RWX, MAP_JIT) -> %s", p == MAP_FAILED ? "FAILED" : "ok");
  if (p == MAP_FAILED) {
    printf(" errno %d (%s)\n", errno, strerror(errno));
    return;
  }
  printf("\n");
  if (!protect) return;
  protect(0);  // writable on this thread
  write_code(p);
  protect(1);  // executable on this thread
  sys_icache_invalidate(p, sizeof code42);
  int r = ((int (*)(void))p)();
  printf("    wrote with protect(0), ran with protect(1): returned %d (expect 42)\n", r);
  munmap(p, len);
}

int main(void) {
  printf("posix_spawn working directory (0010):\n");
  spawn_chdir();
  printf("posix_spawn responsibility disclaim (0010):\n");
  disclaim();
  printf("sockets (0005):\n");
  sockets();
  printf("JIT memory (0004/0012):\n");
  fflush(stdout);
  jit();
  return 0;
}
