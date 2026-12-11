// proc-pidinfo-cwd: can a process read another process's working directory with
// proc_pidinfo(PROC_PIDVNODEPATHINFO), as alacritty's foreground_process_path does on macOS?
// iOS has no /proc, so that is the only way there. The SDK has no <libproc.h>, so the call
// and struct are declared here (layout from macOS <sys/proc_info.h>, as in alacritty's
// src/macos/proc.rs). Forks a child that chdirs to /var/jb/usr/share and reads its cwd, then
// our own, then any pids given on the command line.
// Build (cctools clang, the SDK the ports use):
//   $CC -arch arm64 -isysroot $SDK -miphoneos-version-min=16.0 -O2 proc-pidinfo-cwd.c -o proc-pidinfo-cwd
//   ldid -S proc-pidinfo-cwd
// Run as mobile from /var/jb/var/mobile/tmp: ./proc-pidinfo-cwd [pid ...]
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/param.h>
#include <sys/types.h>
#include <unistd.h>

#define PROC_PIDVNODEPATHINFO 9
struct vinfo_stat { char opaque[136]; };
struct vnode_info { struct vinfo_stat vi_stat; int vi_type; int vi_pad; long long vi_fsid[1]; };
struct vnode_info_path { struct vnode_info vip_vi; char vip_path[MAXPATHLEN]; };
struct proc_vnodepathinfo { struct vnode_info_path pvi_cdir; struct vnode_info_path pvi_rdir; };
int proc_pidinfo(int pid, int flavor, unsigned long long arg, void *buffer, int buffersize);

static void show(int pid, const char *what) {
  struct proc_vnodepathinfo info;
  memset(&info, 0, sizeof info);
  int n = proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, sizeof info);
  int e = errno;
  if (n == (int)sizeof info)
    printf("%-6s pid %d: cwd %s\n", what, pid, info.pvi_cdir.vip_path);
  else
    printf("%-6s pid %d: returned %d (want %zu), errno %d %s\n", what, pid, n, sizeof info, e,
           strerror(e));
}

int main(int argc, char **argv) {
  int fds[2];
  if (pipe(fds) != 0) return 1;
  pid_t child = fork();
  if (child == 0) {
    char c = 'x';
    if (chdir("/var/jb/usr/share") != 0) _exit(2);
    write(fds[1], &c, 1);
    pause();
    _exit(0);
  }
  char c;
  read(fds[0], &c, 1);
  show(child, "child");
  kill(child, SIGKILL);
  show(getpid(), "self");
  for (int i = 1; i < argc; i++) show(atoi(argv[i]), "arg");
  return 0;
}
