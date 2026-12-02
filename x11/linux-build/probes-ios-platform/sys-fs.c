// sys-fs: filesystem-and-users.md claims, measured on the device.
//   prefix   - /var/jb is a symlink, where it resolves, how long, and whether a Unix socket can
//              be bound at the resolved path (sun_path is 104 bytes); is "/" mounted read-only;
//              which hard-coded Linux paths exist
//   sticky   - behaviour of a sticky 1777 directory between root and mobile. Run it AS ROOT
//              inside your own directory: it creates <dir>/sticky (mode 1777), plants root-owned
//              files, and a forked child drops to uid 501 (mobile) and tries to replace them.
//   users    - root's and mobile's pw_dir and what a fresh root and mobile see as $HOME
//   hello    - prints one line and exits (used to test where a signed binary may run from)
//   stat     - lstat/stat of /var/jb/tmp (symlink target and mode); read only
// Build: CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   $CC -arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1 sys-fs.c -o sys-fs
//   ldid -S sys-fs                                   (or ldid -S<ent.xml> for the GPU test)
// Run from /var/jb/var/mobile/tmp/sys:  ./sys-fs prefix | stat | users   (as mobile)
//                                         ./sys-fs sticky                 (as root)
#include <errno.h>
#include <fcntl.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

static void prefix(void) {
  char rp[PATH_MAX];
  struct stat st;
  char link[256];
  ssize_t n = readlink("/var/jb", link, sizeof link - 1);
  if (n > 0) { link[n] = 0; printf("readlink(/var/jb) = %s\n", link); }
  if (realpath("/var/jb", rp)) printf("realpath(/var/jb) = %s (length %zu)\n", rp, strlen(rp));
  char sub[PATH_MAX + 64];
  snprintf(sub, sizeof sub, "%s/var/mobile/tmp/sys", rp);
  printf("  prefixed socket path %s/s.sock has %zu bytes; sizeof(sun_path)=%zu\n", sub, strlen(sub) + 7,
         sizeof(((struct sockaddr_un *)0)->sun_path));
  for (int v = 0; v < 2; v++) {
    const char *base = v ? sub : "/var/jb/var/mobile/tmp/sys";
    char p[PATH_MAX + 64];
    snprintf(p, sizeof p, "%s/s.sock", base);
    struct sockaddr_un a;
    printf("  bind to %s (%zu bytes): ", v ? "the resolved prefix path" : "the /var/jb path", strlen(p));
    if (strlen(p) >= sizeof a.sun_path) {
      printf("does not fit in sun_path (%zu), cannot be bound\n", sizeof a.sun_path);
      continue;
    }
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    memset(&a, 0, sizeof a);
    a.sun_family = AF_UNIX;
    strcpy(a.sun_path, p);
    errno = 0;
    int r = bind(fd, (struct sockaddr *)&a, sizeof a);
    printf("bind -> %d errno %d (%s)\n", r, r ? errno : 0, r ? strerror(errno) : "ok");
    if (r == 0) unlink(a.sun_path);
    close(fd);
  }
  struct statfs sf;
  if (statfs("/", &sf) == 0)
    printf("statfs(/): fstype %s mntfromname %s flags 0x%x (MNT_RDONLY=0x%x -> %s)\n", sf.f_fstypename,
           sf.f_mntfromname, sf.f_flags, MNT_RDONLY, (sf.f_flags & MNT_RDONLY) ? "read-only" : "writable");
  if (statfs("/var/jb", &sf) == 0)
    printf("statfs(/var/jb): fstype %s mntfromname %s flags 0x%x (%s)\n", sf.f_fstypename, sf.f_mntfromname,
           sf.f_flags, (sf.f_flags & MNT_RDONLY) ? "read-only" : "writable");
  const char *ps[] = {"/bin/sh", "/bin/bash", "/usr/bin/env", "/usr/bin/python3", "/etc/passwd", "/etc/hosts",
                      "/etc/resolv.conf", "/etc/fonts", "/usr/share", "/usr/lib/libz.dylib", "/usr/lib/libc++.1.dylib",
                      "/var/jb/bin/sh", "/var/jb/usr/bin/env", "/var/jb/etc/fonts", "/var/jb/etc/resolv.conf",
                      "/etc/ssl/certs", "/var/jb/etc/ssl/certs"};
  for (unsigned i = 0; i < sizeof ps / sizeof *ps; i++)
    printf("  stat %-28s %s\n", ps[i], stat(ps[i], &st) ? strerror(errno) : "exists");
}

static void statp(void) {
  struct stat st;
  char link[256];
  if (lstat("/var/jb/tmp", &st) == 0)
    printf("lstat(/var/jb/tmp): %s, mode %o\n", S_ISLNK(st.st_mode) ? "symlink" : "not a symlink", st.st_mode & 07777);
  ssize_t n = readlink("/var/jb/tmp", link, sizeof link - 1);
  if (n > 0) { link[n] = 0; printf("readlink(/var/jb/tmp) = %s\n", link); }
  if (stat("/var/jb/tmp", &st) == 0)
    printf("stat(/var/jb/tmp): mode %o (sticky bit %s), uid %d gid %d\n", st.st_mode & 07777,
           (st.st_mode & S_ISVTX) ? "set" : "NOT set", st.st_uid, st.st_gid);
}

static const char *e(int r) { static char b[64]; if (r == 0) return "ok"; snprintf(b, sizeof b, "errno %d (%s)", errno, strerror(errno)); return b; }

static void sticky(void) {
  if (getuid() != 0) { puts("run as root"); return; }
  mkdir("sticky", 0700);
  chmod("sticky", 01777);
  struct stat st;
  stat("sticky", &st);
  printf("created sticky dir, mode %o\n", st.st_mode & 07777);
  int f = open("sticky/root-0644", O_CREAT | O_WRONLY, 0644); write(f, "root\n", 5); close(f);
  f = open("sticky/root-0666", O_CREAT | O_WRONLY, 0666); fchmod(f, 0666); write(f, "root\n", 5); close(f);
  f = open("sticky/root-0644-b", O_CREAT | O_WRONLY, 0644); write(f, "root\n", 5); close(f);
  chown("sticky", 0, 0);
  fflush(stdout);
  pid_t p = fork();
  if (p == 0) {
    setgid(501);
    if (setuid(501) != 0) { puts("setuid failed"); _exit(1); }
    printf("  [as uid %d]\n", getuid());
    int r;
    errno = 0; r = open("sticky/root-0644", O_WRONLY | O_TRUNC); printf("  open(root-0644, O_WRONLY|O_TRUNC) -> %d %s\n", r, r < 0 ? e(-1) : "ok");
    errno = 0; r = open("sticky/root-0666", O_WRONLY | O_TRUNC); printf("  open(root-0666, O_WRONLY|O_TRUNC) -> %d %s\n", r, r < 0 ? e(-1) : "ok");
    errno = 0; r = unlink("sticky/root-0666"); printf("  unlink(root-0666 file, mode 0666) -> %s\n", e(r));
    errno = 0; r = unlink("sticky/root-0644"); printf("  unlink(root-0644 file) -> %s\n", e(r));
    errno = 0; r = rename("sticky/root-0644-b", "sticky/moved"); printf("  rename(root file away) -> %s\n", e(r));
    int g = open("sticky/mine", O_CREAT | O_WRONLY, 0644); printf("  create sticky/mine -> %d\n", g);
    if (g >= 0) close(g);
    // rename mine over a root-owned file
    errno = 0; r = rename("sticky/mine", "sticky/root-0644"); printf("  rename(mine -> root-0644) (replace) -> %s\n", e(r));
    errno = 0; r = open("sticky/root-0644", O_CREAT | O_WRONLY | O_TRUNC, 0644); printf("  open(root-0644, O_CREAT|O_TRUNC) -> %d %s\n", r, r < 0 ? e(-1) : "ok");
    errno = 0; r = unlink("sticky/mine"); printf("  unlink(own file) -> %s\n", e(r));
    g = open("sticky/mine2", O_CREAT | O_WRONLY, 0644); if (g >= 0) close(g);
    fflush(stdout);
    _exit(0);
  }
  int stt; waitpid(p, &stt, 0);
  // root can delete a mobile-owned file in the sticky dir
  int r = unlink("sticky/mine2");
  printf("  [as root] unlink(mobile's file) -> %s\n", e(r));
  // clean up
  unlink("sticky/root-0644"); unlink("sticky/root-0666"); unlink("sticky/root-0644-b"); unlink("sticky/moved");
  rmdir("sticky");
}

static void users(void) {
  const char *names[] = {"root", "mobile"};
  for (int i = 0; i < 2; i++) {
    struct passwd *pw = getpwnam(names[i]);
    if (pw) printf("getpwnam(%s): uid %d pw_dir %s shell %s\n", names[i], pw->pw_uid, pw->pw_dir, pw->pw_shell);
    else printf("getpwnam(%s): none\n", names[i]);
  }
  printf("this process: uid %d, $HOME=%s, $USER=%s\n", getuid(), getenv("HOME") ? getenv("HOME") : "(unset)",
         getenv("USER") ? getenv("USER") : "(unset)");
}

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);
  const char *m = argc > 1 ? argv[1] : "hello";
  if (!strcmp(m, "prefix")) prefix();
  else if (!strcmp(m, "stat")) statp();
  else if (!strcmp(m, "sticky")) sticky();
  else if (!strcmp(m, "users")) users();
  else printf("hello from %s as uid %d\n", argv[0], getuid());
  return 0;
}
