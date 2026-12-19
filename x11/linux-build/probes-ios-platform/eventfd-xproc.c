/*
 * eventfd-xproc: can a Linux eventfd be stood in for by one descriptor that another process
 * can be handed over a Unix socket (SCM_RIGHTS)? PipeWire wakes graph nodes in other
 * processes this way (client-node activation: one eventfd per node, written by the peer).
 *
 * Cases:
 *  1. a FIFO opened O_RDWR|O_NONBLOCK, unlinked at once: write 8 bytes / read them back on
 *     the same descriptor, poll and kqueue readiness;
 *  2. the same descriptor sent to a spawned child, which writes a count; the parent's
 *     kqueue (EVFILT_READ) wakes and reads it;
 *  3. a kqueue descriptor (what epoll-shim's eventfd is on Darwin) sent over SCM_RIGHTS;
 *  4. ftruncate twice on a shm_open descriptor (PipeWire's mempool grows blocks).
 *
 * Build (host):
 *   aarch64-apple-darwin-clang -isysroot ~/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 \
 *     -O1 -o eventfd-xproc eventfd-xproc.c && ldid -S eventfd-xproc
 * Run as mobile from /var/jb/var/mobile/tmp: ./eventfd-xproc  (it spawns itself as child).
 */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static int send_fd(int sock, int fd)
{
    char byte = 'F';
    struct iovec iov = { &byte, 1 };
    char cbuf[CMSG_SPACE(sizeof(int))];
    memset(cbuf, 0, sizeof cbuf);
    struct msghdr msg = { 0 };
    msg.msg_iov = &iov;
    msg.msg_iovlen = 1;
    msg.msg_control = cbuf;
    msg.msg_controllen = sizeof cbuf;
    struct cmsghdr *c = CMSG_FIRSTHDR(&msg);
    c->cmsg_level = SOL_SOCKET;
    c->cmsg_type = SCM_RIGHTS;
    c->cmsg_len = CMSG_LEN(sizeof(int));
    memcpy(CMSG_DATA(c), &fd, sizeof(int));
    return (int)sendmsg(sock, &msg, 0);
}

static int recv_fd(int sock)
{
    char byte;
    struct iovec iov = { &byte, 1 };
    char cbuf[CMSG_SPACE(sizeof(int))];
    struct msghdr msg = { 0 };
    msg.msg_iov = &iov;
    msg.msg_iovlen = 1;
    msg.msg_control = cbuf;
    msg.msg_controllen = sizeof cbuf;
    if (recvmsg(sock, &msg, 0) <= 0)
        return -1;
    struct cmsghdr *c = CMSG_FIRSTHDR(&msg);
    if (!c || c->cmsg_type != SCM_RIGHTS)
        return -1;
    int fd;
    memcpy(&fd, CMSG_DATA(c), sizeof(int));
    return fd;
}

static int child_main(int sock)
{
    int fd = recv_fd(sock);
    printf("  [child] received fd %d\n", fd);
    if (fd < 0)
        return 1;
    uint64_t v = 7;
    ssize_t n = write(fd, &v, sizeof v);
    printf("  [child] write(8 bytes, value 7) -> %zd errno %d (%s)\n", n, n < 0 ? errno : 0,
           n < 0 ? strerror(errno) : "ok");
    /* second fd: the kqueue, if the parent managed to send it */
    char byte = 0;
    if (read(sock, &byte, 1) == 1 && byte == 'K') {
        struct pollfd p = { sock, POLLIN, 0 };
        if (poll(&p, 1, 2000) == 1) {
            int kq = recv_fd(sock);
            printf("  [child] kqueue fd over SCM_RIGHTS: received %d\n", kq);
        } else {
            printf("  [child] kqueue fd over SCM_RIGHTS: nothing arrived in 2 s\n");
        }
    }
    return 0;
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (argc == 3 && strcmp(argv[1], "child") == 0)
        return child_main(atoi(argv[2]));

    char path[128];
    snprintf(path, sizeof path, "/var/jb/var/mobile/tmp/evfifo-%d", getpid());
    int r = mkfifo(path, 0600);
    printf("mkfifo(%s) -> %d errno %d (%s)\n", path, r, r ? errno : 0, r ? strerror(errno) : "ok");
    int fd = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    printf("open(fifo, O_RDWR|O_NONBLOCK|O_CLOEXEC) -> %d errno %d (%s)\n", fd, fd < 0 ? errno : 0,
           fd < 0 ? strerror(errno) : "ok");
    if (fd < 0)
        return 1;
    printf("unlink(fifo) -> %d\n", unlink(path));

    uint64_t v = 1, got = 0;
    struct pollfd p = { fd, POLLIN, 0 };
    printf("poll before write -> %d revents 0x%x\n", poll(&p, 1, 0), p.revents);
    printf("write(8, value 1) -> %zd\n", write(fd, &v, sizeof v));
    v = 2;
    printf("write(8, value 2) -> %zd\n", write(fd, &v, sizeof v));
    p.revents = 0;
    printf("poll after writes -> %d revents 0x%x\n", poll(&p, 1, 0), p.revents);
    uint64_t buf[16];
    ssize_t n = read(fd, buf, sizeof buf);
    uint64_t sum = 0;
    for (ssize_t i = 0; i < n / 8; i++)
        sum += buf[i];
    printf("read(128) -> %zd bytes, sum %llu\n", n, (unsigned long long)sum);
    n = read(fd, &got, sizeof got);
    printf("read on empty -> %zd errno %d (%s)\n", n, n < 0 ? errno : 0, n < 0 ? strerror(errno) : "ok");

    /* fill: how many 8-byte writes fit before EAGAIN */
    long writes = 0;
    while (write(fd, &v, sizeof v) == sizeof v)
        writes++;
    printf("writes until full -> %ld (%ld bytes), then errno %d (%s)\n", writes, writes * 8, errno,
           strerror(errno));
    while (read(fd, buf, sizeof buf) > 0)
        ;

    int kq = kqueue();
    struct kevent ev;
    EV_SET(&ev, fd, EVFILT_READ, EV_ADD, 0, 0, NULL);
    printf("kevent(EV_ADD EVFILT_READ fifo) -> %d\n", kevent(kq, &ev, 1, NULL, 0, NULL));

    int sv[2];
    printf("socketpair -> %d\n", socketpair(AF_UNIX, SOCK_STREAM, 0, sv));
    char arg[16];
    snprintf(arg, sizeof arg, "%d", sv[1]);
    char *cargv[] = { argv[0], "child", arg, NULL };
    pid_t pid;
    int sr = posix_spawn(&pid, argv[0], NULL, NULL, cargv, environ);
    printf("spawn child -> %d\n", sr);
    printf("sendmsg(SCM_RIGHTS fifo fd) -> %d\n", send_fd(sv[0], fd));
    struct timespec ts = { 3, 0 };
    struct kevent out;
    int ne = kevent(kq, NULL, 0, &out, 1, &ts);
    printf("parent kevent wait -> %d (data %ld)\n", ne, ne > 0 ? (long)out.data : 0L);
    n = read(fd, &got, sizeof got);
    printf("parent read -> %zd value %llu\n", n, (unsigned long long)got);

    char k = 'K';
    write(sv[0], &k, 1);
    int ks = send_fd(sv[0], kq);
    printf("sendmsg(SCM_RIGHTS kqueue fd) -> %d errno %d (%s)\n", ks, ks < 0 ? errno : 0,
           ks < 0 ? strerror(errno) : "ok");
    int status = 0;
    waitpid(pid, &status, 0);
    printf("child exit status %d\n", WEXITSTATUS(status));

    char name[32];
    snprintf(name, sizeof name, "/evx%d", getpid());
    int shm = shm_open(name, O_RDWR | O_CREAT | O_EXCL, 0600);
    shm_unlink(name);
    r = ftruncate(shm, 16384);
    printf("shm ftruncate(16384) -> %d\n", r);
    r = ftruncate(shm, 65536);
    printf("shm second ftruncate(65536) -> %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "ok");
    return 0;
}
