// Compile-only check: every header in C++ (and the semaphore header beside the rest).
#include <xios-compat/xios-compat.h>
#include <xios-compat/xios-semaphore.h>
int main()
{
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
