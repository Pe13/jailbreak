/*
 * inotify-kqueue: what libinotify-kqueue's configure measures at run time, measured on the
 * iPad instead (configure cannot run target programs when cross-compiling), plus the kqueue
 * vnode events the library builds inotify events from.
 *
 * Cases (each prints one line):
 *  1. configure's NOTE_EXTEND checks: renaming a file into / out of a watched directory,
 *     does the directory's EVFILT_VNODE event carry NOTE_EXTEND?
 *     (HAVE_NOTE_EXTEND_ON_MOVE_TO / _FROM)
 *  2. open(dir, O_EVTONLY) works and a kqueue vnode watch on it fires;
 *  3. open(symlink, O_SYMLINK) gives a descriptor on the link itself;
 *  4. which fflags a regular file's watch reports for write+close, open+close (read),
 *     attribute change, rename, unlink (Darwin has no NOTE_OPEN/NOTE_CLOSE*, so inotify's
 *     IN_OPEN/IN_CLOSE_WRITE cannot be derived);
 *  5. a directory watch on create, delete, rename-within.
 *
 * Build (host):
 *   aarch64-apple-darwin-clang -isysroot ~/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 \
 *     -O1 -o inotify-kqueue inotify-kqueue.c && ldid -S inotify-kqueue
 * Run as mobile from /var/jb/var/mobile/tmp: ./inotify-kqueue  (works in ./ikprobe.<pid>).
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>

static const struct timespec tout = { 1, 0 };

static void flags_str(unsigned f, char *out, size_t n)
{
    out[0] = 0;
    struct { unsigned bit; const char *name; } names[] = {
        { NOTE_DELETE, "DELETE" }, { NOTE_WRITE, "WRITE" }, { NOTE_EXTEND, "EXTEND" },
        { NOTE_ATTRIB, "ATTRIB" }, { NOTE_LINK, "LINK" }, { NOTE_RENAME, "RENAME" },
        { NOTE_REVOKE, "REVOKE" }, { NOTE_FUNLOCK, "FUNLOCK" },
    };
    for (size_t i = 0; i < sizeof names / sizeof names[0]; i++)
        if (f & names[i].bit) {
            strlcat(out, out[0] ? "|" : "", n);
            strlcat(out, names[i].name, n);
        }
    if (!out[0]) strlcpy(out, "(none)", n);
}

/* watch fd with all vnode flags, run action, report what arrived (all events within 1 s) */
static void watch_case(const char *label, int fd, void (*action)(void))
{
    int kq = kqueue();
    struct kevent ev;
    unsigned all = NOTE_DELETE | NOTE_WRITE | NOTE_EXTEND | NOTE_ATTRIB | NOTE_LINK |
                   NOTE_RENAME | NOTE_REVOKE | NOTE_FUNLOCK;
    EV_SET(&ev, fd, EVFILT_VNODE, EV_ADD | EV_ENABLE | EV_CLEAR, all, 0, 0);
    if (kevent(kq, &ev, 1, NULL, 0, &tout) == -1) {
        printf("%s: kevent add -> errno %d (%s)\n", label, errno, strerror(errno));
        close(kq);
        return;
    }
    action();
    unsigned got = 0;
    int n;
    static const struct timespec shortt = { 0, 200000000 };
    while ((n = kevent(kq, NULL, 0, &ev, 1, &shortt)) == 1) got |= ev.fflags;
    char s[128];
    flags_str(got, s, sizeof s);
    printf("%s: fflags %s\n", label, s);
    close(kq);
}

static void act_write_close(void) { int f = open("d/f", O_WRONLY | O_APPEND); write(f, "x", 1); close(f); }
static void act_read_close(void) { char b[4]; int f = open("d/f", O_RDONLY); read(f, b, sizeof b); close(f); }
static void act_chmod(void) { chmod("d/f", 0600); }
static void act_truncate(void) { truncate("d/f", 0); }
static void act_rename_file(void) { rename("d/f", "d/g"); }
static void act_unlink_file(void) { unlink("d/g"); }
static void act_create(void) { close(open("d/new", O_CREAT | O_WRONLY, 0644)); }
static void act_rename_in_dir(void) { rename("d/new", "d/new2"); }
static void act_delete_in_dir(void) { unlink("d/new2"); }
static void act_mkdir_in_dir(void) { mkdir("d/sub", 0755); }

int main(void)
{
    char dir[64];
    snprintf(dir, sizeof dir, "ikprobe.%d", (int)getpid());
    if (mkdir(dir, 0755) || chdir(dir)) { perror("workdir"); return 1; }

    /* 1. configure's NOTE_EXTEND checks */
    mkdir("iktestdir", 0755);
    close(open("iktestfile", O_CREAT | O_WRONLY, 0644));
    for (int pass = 0; pass < 2; pass++) {
        int fd = open("iktestdir", O_RDONLY), kq = kqueue();
        struct kevent ev;
        EV_SET(&ev, fd, EVFILT_VNODE, EV_ADD | EV_ENABLE | EV_ONESHOT, NOTE_WRITE | NOTE_EXTEND, 0, 0);
        kevent(kq, &ev, 1, NULL, 0, &tout);
        int r = pass == 0 ? rename("iktestfile", "iktestdir/iktestfile")
                          : rename("iktestdir/iktestfile", "iktestfile");
        int n = kevent(kq, NULL, 0, &ev, 1, &tout);
        char s[128];
        flags_str(n == 1 ? ev.fflags : 0, s, sizeof s);
        printf("configure NOTE_EXTEND on move %s: rename %d, events %d, fflags %s -> %s\n",
               pass == 0 ? "to (HAVE_NOTE_EXTEND_ON_MOVE_TO)" : "from (HAVE_NOTE_EXTEND_ON_MOVE_FROM)",
               r, n, s, (n == 1 && (ev.fflags & NOTE_EXTEND)) ? "yes" : "no");
        close(kq);
        close(fd);
    }
    unlink("iktestfile");
    rmdir("iktestdir");

    /* 2. O_EVTONLY on a directory */
    mkdir("d", 0755);
    int dfd = open("d", O_RDONLY | O_EVTONLY);
    printf("open(dir, O_RDONLY|O_EVTONLY) -> %d errno %d\n", dfd, dfd < 0 ? errno : 0);

    /* 3. O_SYMLINK */
    symlink("nowhere", "lnk");
    int lfd = open("lnk", O_RDONLY | O_SYMLINK | O_EVTONLY);
    struct stat st;
    int sr = lfd >= 0 ? fstat(lfd, &st) : -1;
    printf("open(symlink, O_SYMLINK|O_EVTONLY) -> %d errno %d, fstat is link: %s\n", lfd,
           lfd < 0 ? errno : 0, sr == 0 && S_ISLNK(st.st_mode) ? "yes" : "no");
    if (lfd >= 0) close(lfd);
    unlink("lnk");

    /* 4. a regular file */
    close(open("d/f", O_CREAT | O_WRONLY, 0644));
    int ffd = open("d/f", O_RDONLY | O_EVTONLY);
    watch_case("file write+close", ffd, act_write_close);
    watch_case("file open+read+close", ffd, act_read_close);
    watch_case("file chmod", ffd, act_chmod);
    watch_case("file truncate", ffd, act_truncate);
    watch_case("file rename", ffd, act_rename_file);
    watch_case("file unlink", ffd, act_unlink_file);
    close(ffd);

    /* 5. the directory */
    watch_case("dir create file", dfd, act_create);
    watch_case("dir rename within", dfd, act_rename_in_dir);
    watch_case("dir delete file", dfd, act_delete_in_dir);
    watch_case("dir mkdir", dfd, act_mkdir_in_dir);
    close(dfd);

    rmdir("d/sub");
    rmdir("d");
    chdir("..");
    rmdir(dir);
    return 0;
}
