// Compile-only check: every header in C++ (and the semaphore header beside the rest).
#include <xios-compat/xios-compat.h>
#include <xios-compat/xios-semaphore.h>
#include <xios-compat/xios-socket.h>
// A member named socket() (Qt's QSocketNotifier::socket()) must survive xios-socket.h.
struct Notifier { int fd; int socket() const { return fd; } };
int main()
{
    Notifier n{-1};
    int sfd = ::socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0) + n.socket();
    int (*sock_fn)(int, int, int) = socket; (void)sock_fn; (void)sfd;
    int fds[2];
    if (pipe2(fds, O_CLOEXEC) == 0) { close(fds[0]); close(fds[1]); }
    mtx_t m; mtx_init(&m, mtx_plain); mtx_destroy(&m);
    char16_t u; mbstate_t st{}; mbrtoc16(&u, "a", 1, &st);
    struct itimerspec its{}; (void)its;
    wordexp_t we; if (wordexp("a", &we, 0) == 0) wordfree(&we);
    sem_t s; sem_init(&s, 0, 0); sem_destroy(&s);
    void *p = reallocarray(nullptr, 2, 2); free(p);
    return 0;
}
