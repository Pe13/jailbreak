/* kqueue-select.c: does select() or poll() on a kqueue descriptor report it readable when the
 * kqueue has a pending event? GLib on Darwin builds with BROKEN_POLL and emulates g_poll with
 * select(), so this decides whether a kqueue fd (xios_input_socket_fd, epoll-shim's epoll fd)
 * can be watched with g_unix_fd_add. Mutter's MetaInputIOS polls on an 8 ms timer instead,
 * saying the fd watch "did not wake on iOS" (x11/wayland/meta-input-ios.c).
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <iPhoneOS.sdk> \
 *          -miphoneos-version-min=16.0 -O2 kqueue-select.c -o kqueue-select && ldid -S kqueue-select
 * Run as mobile from /var/jb/var/mobile/tmp. One line per case. */
#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/event.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

static int sel(int fd, int ms)
{
    fd_set r;
    struct timeval tv = { ms / 1000, (ms % 1000) * 1000 };
    FD_ZERO(&r);
    FD_SET(fd, &r);
    int n = select(fd + 1, &r, NULL, NULL, &tv);
    return n < 0 ? -errno : (n > 0 && FD_ISSET(fd, &r));
}

static int pol(int fd, int ms)
{
    struct pollfd p = { fd, POLLIN, 0 };
    int n = poll(&p, 1, ms);
    return n < 0 ? -errno : (n > 0 ? p.revents : 0);
}

int main(void)
{
    char path[] = "/var/jb/var/mobile/tmp/kqsel.sock";
    struct sockaddr_un a = { .sun_family = AF_UNIX };
    strncpy(a.sun_path, path, sizeof a.sun_path - 1);
    unlink(path);

    int l = socket(AF_UNIX, SOCK_STREAM, 0);
    if (l < 0 || bind(l, (struct sockaddr *)&a, sizeof a) < 0 || listen(l, 4) < 0) {
        printf("setup listen: errno %d\n", errno);
        return 1;
    }
    int kq = kqueue();
    struct kevent kev;
    EV_SET(&kev, l, EVFILT_READ, EV_ADD, 0, 0, NULL);
    if (kq < 0 || kevent(kq, &kev, 1, NULL, 0, NULL) < 0) {
        printf("setup kqueue: errno %d\n", errno);
        return 1;
    }

    printf("idle kqueue: select=%d poll_revents=0x%x (expect 0, 0)\n", sel(kq, 200), pol(kq, 200));

    int c = socket(AF_UNIX, SOCK_STREAM, 0);
    if (connect(c, (struct sockaddr *)&a, sizeof a) < 0) {
        printf("connect: errno %d\n", errno);
        return 1;
    }
    printf("pending accept: select=%d poll_revents=0x%x (expect 1, POLLIN=0x1)\n",
           sel(kq, 1000), pol(kq, 1000));

    int s = accept(l, NULL, NULL);
    struct kevent drain[4];
    struct timespec zero = { 0, 0 };
    kevent(kq, NULL, 0, drain, 4, &zero);
    EV_SET(&kev, s, EVFILT_READ, EV_ADD, 0, 0, (void *)1);
    kevent(kq, &kev, 1, NULL, 0, NULL);
    printf("after drain, no data: select=%d poll_revents=0x%x (expect 0, 0)\n",
           sel(kq, 200), pol(kq, 200));

    write(c, "x", 1);
    printf("pending data on accepted socket: select=%d poll_revents=0x%x (expect 1, 0x1)\n",
           sel(kq, 1000), pol(kq, 1000));

    close(c);
    close(s);
    close(l);
    close(kq);
    unlink(path);
    return 0;
}
