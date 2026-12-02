// sys-ipc: processes-and-ipc.md claims about sockets and shared memory.
//   - socket()/socketpair() with Linux's SOCK_NONBLOCK (0x800) and SOCK_CLOEXEC (0x80000), and
//     recvmsg with Linux's MSG_CMSG_CLOEXEC (0x40000000); fcntl as the replacement
//   - shm_open + ftruncate + mmap, shm_unlink, a descriptor passed over a Unix socket (SCM_RIGHTS)
//     to a SEPARATE process (posix_spawn of this binary) which maps it and sees the parent's write
//   - posix_spawn_file_actions_addchdir_np (also covered by sysapis.c)
// Build: CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   $CC -arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1 sys-ipc.c -o sys-ipc
//   ldid -S sys-ipc
// Run as mobile:  ./sys-ipc
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
#define LINUX_SOCK_NONBLOCK 0x800
#define LINUX_SOCK_CLOEXEC 0x80000
#define LINUX_MSG_CMSG_CLOEXEC 0x40000000

static int recv_fd(int s) {
  char b;
  struct iovec iov = {&b, 1};
  union { struct cmsghdr h; char buf[CMSG_SPACE(sizeof(int))]; } u;
  struct msghdr m;
  memset(&m, 0, sizeof m);
  m.msg_iov = &iov; m.msg_iovlen = 1; m.msg_control = u.buf; m.msg_controllen = sizeof u.buf;
  if (recvmsg(s, &m, 0) <= 0) return -1;
  struct cmsghdr *c = CMSG_FIRSTHDR(&m);
  if (!c || c->cmsg_type != SCM_RIGHTS) return -1;
  int fd;
  memcpy(&fd, CMSG_DATA(c), sizeof fd);
  return fd;
}

static int child(void) {
  int fd = recv_fd(3);
  if (fd < 0) { printf("  [child] no fd received\n"); return 1; }
  struct stat st;
  fstat(fd, &st);
  char *p = mmap(NULL, 16384, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  if (p == MAP_FAILED) { printf("  [child] mmap failed errno %d (%s)\n", errno, strerror(errno)); return 1; }
  printf("  [child] received fd %d (size %lld), mapped it, sees \"%s\"\n", fd, (long long)st.st_size, p);
  strcpy(p + 100, "written by the child");
  return 0;
}

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);
  if (argc > 1 && !strcmp(argv[1], "child")) return child();
  int sv[2], r;
  errno = 0;
  r = socketpair(AF_UNIX, SOCK_STREAM | LINUX_SOCK_CLOEXEC, 0, sv);
  printf("socketpair(SOCK_STREAM|0x80000 SOCK_CLOEXEC) -> %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "ok");
  errno = 0;
  r = socketpair(AF_UNIX, SOCK_STREAM | LINUX_SOCK_NONBLOCK, 0, sv);
  printf("socketpair(SOCK_STREAM|0x800 SOCK_NONBLOCK) -> %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "ok");
  if (r == 0) {
    int fl = fcntl(sv[0], F_GETFL);
    printf("  O_NONBLOCK set on the result? %s\n", (fl & O_NONBLOCK) ? "yes" : "no");
    close(sv[0]); close(sv[1]);
  }
  errno = 0;
  int s = socket(AF_UNIX, SOCK_STREAM | LINUX_SOCK_NONBLOCK, 0);
  printf("socket(AF_UNIX, SOCK_STREAM|0x800) -> %d errno %d (%s)\n", s, s < 0 ? errno : 0, s < 0 ? strerror(errno) : "ok");
  if (s >= 0) close(s);
  // plain socketpair, flags by fcntl
  socketpair(AF_UNIX, SOCK_STREAM, 0, sv);
  printf("fcntl(F_SETFD FD_CLOEXEC) -> %d, fcntl(F_SETFL O_NONBLOCK) -> %d\n",
         fcntl(sv[0], F_SETFD, FD_CLOEXEC), fcntl(sv[0], F_SETFL, fcntl(sv[0], F_GETFL) | O_NONBLOCK));
  // MSG_CMSG_CLOEXEC on recvmsg
  {
    char b = 'x';
    send(sv[1], &b, 1, 0);
    char rb;
    struct iovec iov = {&rb, 1};
    struct msghdr m;
    memset(&m, 0, sizeof m);
    m.msg_iov = &iov; m.msg_iovlen = 1;
    errno = 0;
    ssize_t n = recvmsg(sv[0], &m, LINUX_MSG_CMSG_CLOEXEC);
    printf("recvmsg(flags=0x40000000 Linux MSG_CMSG_CLOEXEC) -> %zd errno %d (%s)\n", n, n < 0 ? errno : 0, n < 0 ? strerror(errno) : "ok");
  }
  close(sv[0]); close(sv[1]);

  // shared memory across processes
  char name[32];
  snprintf(name, sizeof name, "/sysshm%d", getpid());
  int fd = shm_open(name, O_CREAT | O_EXCL | O_RDWR, 0600);
  printf("shm_open(%s, O_CREAT|O_EXCL) -> %d errno %d (%s)\n", name, fd, fd < 0 ? errno : 0, fd < 0 ? strerror(errno) : "ok");
  if (fd < 0) return 1;
  int u = shm_unlink(name);
  printf("shm_unlink right after creating -> %d (descriptor stays usable)\n", u);
  printf("ftruncate(16384) -> %d\n", ftruncate(fd, 16384));
  char *p = mmap(NULL, 16384, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  strcpy(p, "written by the parent");
  char longname[80];
  snprintf(longname, sizeof longname, "/sys-a-name-longer-than-thirty-one-bytes-%d", getpid());
  errno = 0;
  int lf = shm_open(longname, O_CREAT | O_EXCL | O_RDWR, 0600);
  printf("shm_open(name of %zu bytes) -> %d errno %d (%s)\n", strlen(longname), lf, lf < 0 ? errno : 0, lf < 0 ? strerror(errno) : "ok");
  if (lf >= 0) { close(lf); shm_unlink(longname); }
  socketpair(AF_UNIX, SOCK_STREAM, 0, sv);
  // send fd to a separate process over the socket (the child holds sv[1] as fd 3)
  posix_spawn_file_actions_t fa;
  posix_spawn_file_actions_init(&fa);
  posix_spawn_file_actions_adddup2(&fa, sv[1], 3);
  char *av[] = {argv[0], "child", NULL};
  pid_t pid;
  r = posix_spawn(&pid, argv[0], &fa, NULL, av, environ);
  printf("spawn child -> %d\n", r);
  {
    char b = 'f';
    struct iovec iov = {&b, 1};
    union { struct cmsghdr h; char buf[CMSG_SPACE(sizeof(int))]; } cm;
    memset(&cm, 0, sizeof cm);
    struct msghdr m;
    memset(&m, 0, sizeof m);
    m.msg_iov = &iov; m.msg_iovlen = 1; m.msg_control = cm.buf; m.msg_controllen = sizeof cm.buf;
    struct cmsghdr *c = CMSG_FIRSTHDR(&m);
    c->cmsg_level = SOL_SOCKET; c->cmsg_type = SCM_RIGHTS; c->cmsg_len = CMSG_LEN(sizeof(int));
    memcpy(CMSG_DATA(c), &fd, sizeof fd);
    printf("sendmsg(SCM_RIGHTS shm fd) -> %zd\n", sendmsg(sv[0], &m, 0));
  }
  int st = 0;
  waitpid(pid, &st, 0);
  printf("child exit status %d; parent now reads \"%s\" at offset 100\n", WEXITSTATUS(st), p + 100);
  return 0;
}
