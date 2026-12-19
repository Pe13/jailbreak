/* wltools-shm-backing.c -- foot/fuzzel fall back to mkostemp("/tmp/...-XXXXXX") + unlink for their
 * wl_shm pools; tofi/mako/swaybg use shm_open + shm_unlink. Which is cheaper to write to, and does
 * either fail as mobile? Writes a 16 MB buffer (about one iPad frame) NPASS times through a
 * MAP_SHARED mapping and prints the time per pass, plus the time to ftruncate+mmap+unmap a pool.
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk
 *        -miphoneos-version-min=16.0 -O2 wltools-shm-backing.c -o wltools-shm-backing
 * Sign: ldid -S wltools-shm-backing; run as mobile from /var/jb/var/mobile/tmp, then delete. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <sys/mman.h>
#include <sys/stat.h>

#define SZ (16u << 20)
#define NPASS 40

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }

static void run(const char *label, int fd)
{
    if (fd < 0) { printf("%s: open failed: %s\n", label, strerror(errno)); return; }
    double t0 = now();
    if (ftruncate(fd, SZ) < 0) { printf("%s: ftruncate: %s\n", label, strerror(errno)); close(fd); return; }
    unsigned char *m = mmap(NULL, SZ, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (m == MAP_FAILED) { printf("%s: mmap: %s\n", label, strerror(errno)); close(fd); return; }
    double t1 = now();
    double worst = 0, sum = 0;
    for (int p = 0; p < NPASS; p++) {
        double a = now();
        memset(m, p + 1, SZ);
        double d = now() - a;
        sum += d; if (d > worst) worst = d;
    }
    double t2 = now();
    munmap(m, SZ); close(fd);
    printf("%s: setup %.2f ms, memset 16 MB x%d: avg %.2f ms, worst %.2f ms, total %.0f ms\n",
           label, t1 - t0, NPASS, sum / NPASS, worst, t2 - t1);
}

int main(void)
{
    struct stat st;
    if (stat("/tmp", &st) == 0) printf("/tmp mode %o uid %d\n", st.st_mode & 07777, st.st_uid);
    printf("uid %d\n", getuid());
    for (int round = 0; round < 2; round++) {
        char name[] = "/tmp/probe-shm-pool-XXXXXX";
        int fd = mkstemp(name);
        if (fd >= 0) { fcntl(fd, F_SETFD, FD_CLOEXEC); unlink(name); }
        run("mkstemp /tmp (foot, fuzzel)", fd);

        char sn[] = "/wlprobe-XXXXXX";
        srand(getpid() + round);
        for (int i = 0; i < 6; i++) sn[9 + i] = 'A' + rand() % 26;
        fd = shm_open(sn, O_RDWR | O_CREAT | O_EXCL, 0600);
        if (fd >= 0) shm_unlink(sn);
        run("shm_open (tofi, mako)", fd);
    }
    return 0;
}
