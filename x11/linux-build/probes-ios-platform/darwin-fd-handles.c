/* darwin-fd-handles: Darwin stand-ins for the Linux file-handle calls Luciole (Noctalia's file
 * manager) is built on: O_PATH descriptors that pin an item without reading it, renameat2 flags,
 * FICLONE, /proc/self/fd paths. Each case prints what was tried, the result and errno.
 *
 *   darwin-fd-handles <scratch dir on the filesystem to test>   (run as mobile; it also needs a
 *                     root-owned 0600 file at <dir>/root-only, created beforehand by root)
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 darwin-fd-handles.c -o darwin-fd-handles && ldid -S darwin-fd-handles */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/clonefile.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <spawn.h>
#include <unistd.h>

extern char **environ;
int renameatx_np(int, const char *, int, const char *, unsigned int);
#ifndef RENAME_SWAP
#define RENAME_SWAP 0x00000002
#define RENAME_EXCL 0x00000004
#endif

static const char *kind(int fd)
{
    struct stat st;
    if (fstat(fd, &st) != 0) return "fstat-failed";
    return S_ISLNK(st.st_mode) ? "symlink" : S_ISDIR(st.st_mode) ? "dir" : S_ISREG(st.st_mode) ? "file" : "other";
}

static void try_open(int dir, const char *name, int flags, const char *label)
{
    int fd = openat(dir, name, flags);
    if (fd < 0) { printf("open %-10s %-34s -> -1 %s\n", name, label, strerror(errno)); return; }
    char path[1024] = "";
    int gp = fcntl(fd, F_GETPATH, path);
    int ch = fchmod(fd, 0644);
    int che = ch ? errno : 0;
    printf("open %-10s %-34s -> fd %s, F_GETPATH %s, fchmod %s\n", name, label, kind(fd),
           gp == 0 ? "ok" : strerror(errno), ch == 0 ? "ok" : strerror(che));
    close(fd);
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (argc < 2) { fprintf(stderr, "usage: darwin-fd-handles <dir>\n"); return 2; }
    printf("uid=%d dir=%s\n", getuid(), argv[1]);
    int dir = open(argv[1], O_RDONLY | O_DIRECTORY);
    if (dir < 0) { perror("open dir"); return 1; }
    int f = openat(dir, "file", O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (write(f, "hello\n", 6) != 6) perror("write");
    close(f);
    mkdirat(dir, "sub", 0755);
    unlinkat(dir, "link", 0);
    symlinkat("file", dir, "link");

    /* O_PATH stand-ins */
    const struct { int flags; const char *label; } modes[] = {
        { O_EVTONLY, "O_EVTONLY" },
        { O_EVTONLY | O_NOFOLLOW, "O_EVTONLY|O_NOFOLLOW" },
        { O_EVTONLY | O_SYMLINK, "O_EVTONLY|O_SYMLINK" },
        { O_EVTONLY | O_SYMLINK | O_NOFOLLOW, "O_EVTONLY|O_SYMLINK|O_NOFOLLOW" },
        { O_RDONLY | O_SYMLINK, "O_RDONLY|O_SYMLINK" },
        { O_EVTONLY | O_DIRECTORY | O_NOFOLLOW, "O_EVTONLY|O_DIRECTORY|O_NOFOLLOW" },
    };
    const char *names[] = { "file", "sub", "link", "root-only" };
    for (size_t n = 0; n < 4; n++)
        for (size_t m = 0; m < sizeof(modes) / sizeof(modes[0]); m++)
            try_open(dir, names[n], modes[m].flags, modes[m].label);

    /* A pinned directory used as a dirfd, and ".." from it */
    int sub = openat(dir, "sub", O_EVTONLY | O_DIRECTORY);
    int fc = openat(sub, "x", O_CREAT | O_WRONLY, 0644);
    printf("openat(O_EVTONLY dir fd, create x) -> %s\n", fc >= 0 ? "ok" : strerror(errno));
    if (fc >= 0) close(fc);
    unlinkat(sub, "x", 0);
    int up = openat(sub, "..", O_EVTONLY | O_DIRECTORY | O_NOFOLLOW);
    printf("openat(O_EVTONLY dir fd, \"..\") -> %s\n", up >= 0 ? kind(up) : strerror(errno));
    if (up >= 0) close(up);
    /* readlink through a symlink handle */
    int lk = openat(dir, "link", O_EVTONLY | O_SYMLINK);
    char buf[64] = "";
    ssize_t rl = lk >= 0 ? read(lk, buf, sizeof buf) : -1;
    printf("read() on an O_SYMLINK handle -> %zd %s\n", rl, rl < 0 ? strerror(errno) : "");
    char tgt[64] = "";
    ssize_t r2 = readlinkat(dir, "link", tgt, sizeof tgt);
    printf("readlinkat(dir, \"link\") -> %zd\n", r2);
    if (lk >= 0) close(lk);

    /* renameat2 flags */
    int t = openat(dir, "other", O_CREAT | O_WRONLY | O_TRUNC, 0644); close(t);
    int r = renameatx_np(dir, "file", dir, "other", RENAME_EXCL);
    printf("renameatx_np RENAME_EXCL onto an existing name -> %d %s\n", r, r ? strerror(errno) : "");
    r = renameatx_np(dir, "file", dir, "fresh", RENAME_EXCL);
    printf("renameatx_np RENAME_EXCL onto a free name -> %d %s\n", r, r ? strerror(errno) : "");
    r = renameatx_np(dir, "fresh", dir, "other", RENAME_SWAP);
    printf("renameatx_np RENAME_SWAP -> %d %s\n", r, r ? strerror(errno) : "");
    renameatx_np(dir, "other", dir, "file", 0);
    unlinkat(dir, "fresh", 0);

    /* clones */
    int src = openat(dir, "file", O_RDONLY);
    unlinkat(dir, "clone", 0);
    r = fclonefileat(src, dir, "clone", 0);
    printf("fclonefileat(src fd, dir, new name) -> %d %s\n", r, r ? strerror(errno) : "");
    r = fclonefileat(src, dir, "clone", 0);
    printf("fclonefileat onto an existing name -> %d %s\n", r, r ? strerror(errno) : "");
    close(src);
    unlinkat(dir, "clone", 0);

    /* /dev/fd/3 in a child, as Luciole hands /proc/self/fd/3 to helpers */
    int in = openat(dir, "file", O_RDONLY);
    dup2(in, 3);
    pid_t pid;
    char *av[] = { "cat", "/dev/fd/3", NULL };
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    int rc = posix_spawnp(&pid, "cat", &fa, NULL, av, environ);
    int st = 0;
    if (rc == 0) waitpid(pid, &st, 0);
    printf("child cat /dev/fd/3 -> spawn %s, exit %d\n", rc ? strerror(rc) : "ok", WEXITSTATUS(st));
    return 0;
}
