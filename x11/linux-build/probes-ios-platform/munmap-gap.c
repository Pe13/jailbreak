/* munmap-gap.c: what happens on iOS when munmap() covers an address range that is not mapped
 * (a second munmap of the same range, or a range that runs past a mapping)? On Linux it returns
 * 0. KCoreAddons' KSharedDataCache unmaps its segment twice in a row (ksdcmapping_p.h,
 * detachFromSharedMemory, KF 6.30), and kde-kf6.md records an EXC_GUARD "in munmap" that made
 * kcoreaddons.mk switch iOS to the no-op cache backend.
 *
 * Each case runs in a forked child, so a kill is reported instead of ending the probe.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <iPhoneOS.sdk> \
 *          -miphoneos-version-min=16.0 -O2 munmap-gap.c -o munmap-gap && ldid -S munmap-gap
 * Run as mobile from /var/jb/var/mobile/tmp. One line per case. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

#define SZ (64 * 1024)

static int anon_twice(void)
{
    void *p = mmap(NULL, SZ, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
    if (p == MAP_FAILED)
        return 100;
    if (munmap(p, SZ) != 0)
        return 101;
    int r = munmap(p, SZ);
    printf("    second munmap returned %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "-");
    fflush(stdout);
    return 0;
}

static int shared_file_twice(void)
{
    char path[] = "/var/jb/var/mobile/tmp/munmap-gap-XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0)
        return 100;
    unlink(path);
    if (ftruncate(fd, SZ) != 0)
        return 101;
    void *p = mmap(NULL, SZ, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (p == MAP_FAILED)
        return 102;
    ((char *)p)[0] = 1;
    msync(p, SZ, MS_INVALIDATE | MS_ASYNC);
    if (munmap(p, SZ) != 0)
        return 103;
    int r = munmap(p, SZ);
    printf("    second munmap returned %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "-");
    fflush(stdout);
    close(fd);
    return 0;
}

static int past_end(void)
{
    /* map 2*SZ, unmap the upper half, then unmap the full 2*SZ (half of it is a gap) */
    char *p = mmap(NULL, 2 * SZ, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
    if (p == MAP_FAILED)
        return 100;
    if (munmap(p + SZ, SZ) != 0)
        return 101;
    int r = munmap(p, 2 * SZ);
    printf("    munmap over mapping+gap returned %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "-");
    fflush(stdout);
    return 0;
}

static int single_ok(void)
{
    void *p = mmap(NULL, SZ, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
    if (p == MAP_FAILED)
        return 100;
    int r = munmap(p, SZ);
    printf("    single munmap returned %d\n", r);
    fflush(stdout);
    return 0;
}

static void run(const char *name, int (*fn)(void))
{
    fflush(stdout);
    pid_t pid = fork();
    if (pid == 0)
        _exit(fn());
    int st = 0;
    waitpid(pid, &st, 0);
    if (WIFSIGNALED(st))
        printf("%-22s child KILLED by signal %d (%s)\n", name, WTERMSIG(st), strsignal(WTERMSIG(st)));
    else
        printf("%-22s child exited %d\n", name, WEXITSTATUS(st));
}

int main(void)
{
    printf("uid %d\n", getuid());
    run("single", single_ok);
    run("anon-twice", anon_twice);
    run("shared-file-twice", shared_file_twice);
    run("past-end", past_end);
    return 0;
}
