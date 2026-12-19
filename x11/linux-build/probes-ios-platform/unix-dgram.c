/* unix-dgram.c: what WebKitGTK's IPC on Darwin relies on (webkitgtk patches 0037 and 0042).
 * WebKit's GLib IPC uses SOCK_SEQPACKET socketpairs on Linux; the port uses SOCK_DGRAM and says:
 *   - SOCK_SEQPACKET socketpairs are not supported;
 *   - a datagram larger than the 2048-byte default send buffer fails with EMSGSIZE;
 *   - a full socket fails with ENOBUFS, not EAGAIN, and still polls as writable;
 *   - closing one end (or the exit of its process) does not wake a peer already waiting in
 *     poll or kevent; an empty datagram does, and reads as 0 bytes.
 * GLib on Darwin emulates g_poll with select(), so select() is measured as well.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <iPhoneOS.sdk> \
 *          -miphoneos-version-min=16.0 -O2 unix-dgram.c -o unix-dgram && ldid -S unix-dgram
 * Run as mobile from /var/jb/var/mobile/tmp: ./unix-dgram. One line per case. */
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

static double now_ms(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}

static const char *err(int r) { return r < 0 ? strerror(errno) : "ok"; }

/* Wait for the fd to become readable with one mechanism, up to ms. Returns elapsed ms, or -1 on
 * timeout; *what gets revents (poll), 1 (select) or the kevent flags. */
static double wait_readable(const char *how, int fd, int ms, int *what)
{
    double t0 = now_ms();
    *what = 0;
    if (!strcmp(how, "poll")) {
        struct pollfd p = { fd, POLLIN, 0 };
        int n = poll(&p, 1, ms);
        *what = p.revents;
        if (n <= 0) return -1;
    } else if (!strcmp(how, "select")) {
        fd_set r;
        struct timeval tv = { ms / 1000, (ms % 1000) * 1000 };
        FD_ZERO(&r);
        FD_SET(fd, &r);
        int n = select(fd + 1, &r, NULL, NULL, &tv);
        if (n <= 0) return -1;
        *what = 1;
    } else {
        int kq = kqueue();
        struct kevent ev;
        EV_SET(&ev, fd, EVFILT_READ, EV_ADD, 0, 0, NULL);
        struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
        int n = kevent(kq, &ev, 1, &ev, 1, &ts);
        close(kq);
        if (n <= 0) return -1;
        *what = ev.flags;
    }
    return now_ms() - t0;
}

struct closer { int fd; int delay_ms; int empty_first; };

static void *close_later(void *arg)
{
    struct closer *c = arg;
    usleep(c->delay_ms * 1000);
    if (c->empty_first)
        send(c->fd, NULL, 0, MSG_DONTWAIT);
    else
        close(c->fd);
    return NULL;
}

/* One end waits in `how`; after 200 ms the other end is closed (or sends an empty datagram). */
static void peer_wake(int type, const char *how, int empty)
{
    int sv[2];
    if (socketpair(AF_UNIX, type, 0, sv) < 0) { printf("socketpair failed: %s\n", err(-1)); return; }
    struct closer c = { sv[1], 200, empty };
    pthread_t t;
    pthread_create(&t, NULL, close_later, &c);
    int what;
    double ms = wait_readable(how, sv[0], 1500, &what);
    pthread_join(t, NULL);
    char buf[16];
    ssize_t r = recv(sv[0], buf, sizeof buf, MSG_DONTWAIT);
    int e = errno;
    printf("%s, %s %s: woke=%s after %.0f ms (flags 0x%x); recv -> %zd %s\n",
           type == SOCK_DGRAM ? "dgram" : "stream", how,
           empty ? "while peer sends an empty datagram" : "while peer closes",
           ms < 0 ? "NO" : "yes", ms < 0 ? 1500.0 : ms, what, r, r < 0 ? strerror(e) : "");
    close(sv[0]);
    if (empty) close(sv[1]);
}

/* The end held by another process that exits after 200 ms. */
static void peer_exit(const char *self, const char *how)
{
    int sv[2];
    socketpair(AF_UNIX, SOCK_DGRAM, 0, sv);
    char fdarg[16];
    snprintf(fdarg, sizeof fdarg, "%d", sv[1]);
    char *argv[] = { (char *)self, "child", fdarg, NULL };
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    pid_t pid;
    int rc = posix_spawn(&pid, self, &fa, NULL, argv, environ);
    if (rc) { printf("posix_spawn: %s\n", strerror(rc)); return; }
    close(sv[1]);
    int what;
    double ms = wait_readable(how, sv[0], 1500, &what);
    int status;
    waitpid(pid, &status, 0);
    printf("dgram, %s while the peer process exits: woke=%s after %.0f ms (flags 0x%x)\n",
           how, ms < 0 ? "NO" : "yes", ms < 0 ? 1500.0 : ms, what);
    struct pollfd p = { sv[0], POLLIN | POLLOUT, 0 };
    poll(&p, 1, 0);
    char b = 0;
    ssize_t s = send(sv[0], &b, 1, MSG_DONTWAIT);
    printf("  after the exit: poll(0) revents 0x%x; send -> %zd %s\n", p.revents, s, s < 0 ? strerror(errno) : "");
    close(sv[0]);
}

int main(int argc, char **argv)
{
    if (argc == 3 && !strcmp(argv[1], "child")) {
        usleep(200000);
        return 0; /* the inherited descriptor closes with the process */
    }
    signal(SIGPIPE, SIG_IGN);
    int sv[2], r;

    r = socketpair(AF_UNIX, SOCK_SEQPACKET, 0, sv);
    printf("socketpair(AF_UNIX, SOCK_SEQPACKET) -> %d %s\n", r, err(r));
    if (r == 0) { close(sv[0]); close(sv[1]); }

    socketpair(AF_UNIX, SOCK_DGRAM, 0, sv);
    int snd = 0, rcv = 0;
    socklen_t l = sizeof snd;
    getsockopt(sv[0], SOL_SOCKET, SO_SNDBUF, &snd, &l);
    l = sizeof rcv;
    getsockopt(sv[0], SOL_SOCKET, SO_RCVBUF, &rcv, &l);
    printf("dgram default SO_SNDBUF=%d SO_RCVBUF=%d\n", snd, rcv);
    static char big[300 * 1024];
    size_t sizes[] = { 2048, 2049, 4096 };
    for (int i = 0; i < 3; i++) {
        ssize_t s = send(sv[0], big, sizes[i], MSG_DONTWAIT);
        printf("dgram default buffers, send %zu bytes -> %zd %s\n", sizes[i], s, s < 0 ? strerror(errno) : "ok");
        if (s > 0) recv(sv[1], big, sizeof big, 0);
    }
    int want = 256 * 1024;
    int a = setsockopt(sv[0], SOL_SOCKET, SO_SNDBUF, &want, sizeof want);
    int b = setsockopt(sv[1], SOL_SOCKET, SO_RCVBUF, &want, sizeof want);
    int c = setsockopt(sv[1], SOL_SOCKET, SO_SNDBUF, &want, sizeof want);
    int d = setsockopt(sv[0], SOL_SOCKET, SO_RCVBUF, &want, sizeof want);
    printf("setsockopt 256 KiB SO_SNDBUF/SO_RCVBUF on both ends -> %d %d %d %d\n", a, b, c, d);
    size_t sizes2[] = { 4096, 65536, 200 * 1024 };
    for (int i = 0; i < 3; i++) {
        ssize_t s = send(sv[0], big, sizes2[i], MSG_DONTWAIT);
        printf("dgram 256 KiB buffers, send %zu bytes -> %zd %s\n", sizes2[i], s, s < 0 ? strerror(errno) : "ok");
        if (s > 0) recv(sv[1], big, sizeof big, 0);
    }

    /* Fill the receiver without reading. */
    fcntl(sv[0], F_SETFL, O_NONBLOCK);
    int count = 0;
    ssize_t s;
    while ((s = send(sv[0], big, 4096, 0)) == 4096 && count < 100000) count++;
    int e = errno;
    struct pollfd p = { sv[0], POLLOUT, 0 };
    poll(&p, 1, 0);
    fd_set w;
    FD_ZERO(&w);
    FD_SET(sv[0], &w);
    struct timeval tv = { 0, 0 };
    int sel = select(sv[0] + 1, NULL, &w, NULL, &tv);
    printf("fill with 4096-byte datagrams, nobody reading: %d sent, then -> %zd %s (errno %d); "
           "poll POLLOUT revents 0x%x; select writable=%d\n",
           count, s, s < 0 ? strerror(e) : "", e, p.revents, sel > 0 && FD_ISSET(sv[0], &w));
    recv(sv[1], big, sizeof big, 0);
    s = send(sv[0], big, 4096, 0);
    printf("after the reader takes one datagram, send -> %zd %s\n", s, s < 0 ? strerror(errno) : "ok");
    close(sv[0]);
    close(sv[1]);

    const char *hows[] = { "poll", "select", "kevent" };
    for (int i = 0; i < 3; i++) peer_wake(SOCK_DGRAM, hows[i], 0);
    for (int i = 0; i < 3; i++) peer_wake(SOCK_DGRAM, hows[i], 1);
    for (int i = 0; i < 3; i++) peer_wake(SOCK_STREAM, hows[i], 0);
    for (int i = 0; i < 3; i++) peer_exit(argv[0], hows[i]);
    printf("exit=0\n");
    return 0;
}
