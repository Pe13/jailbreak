/*
 * shm-map-private: can a POSIX shared memory object be mapped MAP_PRIVATE? Wayland clients map
 * the wl_keyboard keymap fd with MAP_PRIVATE (required from wl_keyboard v7), so a compositor
 * that hands out a shm_open descriptor as its keymap needs this to work. Also checks a
 * read-only reopen of the object and an unlinked regular file for comparison.
 *
 * Build: aarch64-apple-darwin-clang -isysroot ~/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 \
 *          -O1 -o shm-map-private shm-map-private.c && ldid -S shm-map-private
 * Run as mobile from /var/jb/var/mobile/tmp.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

static void try_map(const char *what, int fd, size_t len, int prot, int flags)
{
    void *p = mmap(NULL, len, prot, flags, fd, 0);
    if (p == MAP_FAILED) {
        printf("%-44s -> MAP_FAILED errno %d (%s)\n", what, errno, strerror(errno));
        return;
    }
    printf("%-44s -> ok, first bytes \"%.12s\"\n", what, (const char *)p);
    munmap(p, len);
}

int main(void)
{
    const char text[] = "xkb_keymap { probe }";
    size_t len = sizeof text;
    char name[32];
    snprintf(name, sizeof name, "/smp%d", getpid());
    int rw = shm_open(name, O_RDWR | O_CREAT | O_EXCL, 0600);
    int ro = shm_open(name, O_RDONLY, 0);
    shm_unlink(name);
    printf("shm_open rw %d, reopen O_RDONLY %d\n", rw, ro);
    printf("ftruncate(rw, %zu) -> %d\n", len, ftruncate(rw, (off_t)len));
    ssize_t w = write(rw, text, len);
    printf("write(rw) -> %zd errno %d (%s)\n", w, w < 0 ? errno : 0, w < 0 ? strerror(errno) : "ok");
    void *p = mmap(NULL, len, PROT_READ | PROT_WRITE, MAP_SHARED, rw, 0);
    if (p != MAP_FAILED) {
        memcpy(p, text, len);
        munmap(p, len);
        printf("filled through a MAP_SHARED mapping of rw\n");
    }
    try_map("shm ro fd, PROT_READ, MAP_SHARED", ro, len, PROT_READ, MAP_SHARED);
    try_map("shm ro fd, PROT_READ, MAP_PRIVATE", ro, len, PROT_READ, MAP_PRIVATE);
    try_map("shm rw fd, PROT_READ, MAP_PRIVATE", rw, len, PROT_READ, MAP_PRIVATE);

    char path[] = "/var/jb/var/mobile/tmp/smp-XXXXXX";
    int f = mkstemp(path);
    write(f, text, len);
    int fro = open(path, O_RDONLY);
    unlink(path);
    try_map("unlinked file ro fd, PROT_READ, MAP_PRIVATE", fro, len, PROT_READ, MAP_PRIVATE);
    return 0;
}
