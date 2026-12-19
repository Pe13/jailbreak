// proc-pidpath: can a process find another process's executable path on iOS 16?
// KWin's ClientConnection::executablePath() needs it: kwin-ios-fixes.sh's Darwin
// executable_path_sysctl.cpp answers only for KWin's own pid, so every other client has
// an empty path and KWin refuses it the restricted Wayland interfaces
// (org_kde_plasma_window_management, fake_input, screencast, ...).
// The iOS SDK has no <libproc.h>, but libSystem.B.tbd exports _proc_pidpath; declared here.
// Usage: proc-pidpath [pid...]   (default: self, parent, 1)
// Build: CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   $CC -arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1 proc-pidpath.c -o proc-pidpath
//   ldid -S proc-pidpath     (no entitlements; kwin_wayland has iosc-gl-ent.xml, rerun signed with it)
// Run as mobile and as root from /var/jb/var/mobile/tmp.
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define PROC_PIDPATHINFO_MAXSIZE (4 * 1024)
extern int proc_pidpath(int pid, void *buffer, uint32_t buffersize);

static void probe(int pid) {
  char buf[PROC_PIDPATHINFO_MAXSIZE];
  errno = 0;
  int n = proc_pidpath(pid, buf, sizeof(buf));
  if (n > 0)
    printf("pid %-6d ok   len=%d %s\n", pid, n, buf);
  else
    printf("pid %-6d FAIL ret=%d errno=%d (%s)\n", pid, n, errno, strerror(errno));
}

int main(int argc, char **argv) {
  printf("uid=%d euid=%d\n", getuid(), geteuid());
  if (argc > 1) {
    for (int i = 1; i < argc; i++) probe(atoi(argv[i]));
  } else {
    probe(getpid());
    probe(getppid());
    probe(1);
  }
  return 0;
}
