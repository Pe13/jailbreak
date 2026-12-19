// gtop-procargs: kern.procargs2 layout with empty arguments, and the libgtop backend
// (recipes/libgtop_ios.c, included below) reading it back on iOS 16.
// Question: does glibtop_get_proc_argv return the real argv of a process whose argv has
// empty entries, or does it run on into the environment block? Cases: empty argument in
// the middle, at the end, and as argv[0] (the case that cannot be told from NUL padding).
// Also prints the raw procargs2 prefix so the layout (argc, exec path, NUL padding, argv, env)
// is on record, and checks glibtop_get_proclist / glibtop_get_proc_uid for the child.
// Build: CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   $CC -arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1 \
//     -I../recipes/libgtop gtop-procargs.c -o gtop-procargs && ldid -S gtop-procargs
//   (the include "libgtop_ios.c" resolves relative to this file; its headers are glibtop/*.h)
// Run as mobile from /var/jb/var/mobile/tmp.
#include <signal.h>
#include <sys/stat.h>
#include <spawn.h>
#include <stdio.h>
#include <sys/wait.h>
#include "../recipes/libgtop_ios.c"

extern char **environ;

static void dump_raw(pid_t pid) {
  char *raw = calloc(1, 65536);
  size_t n = 65536;
  int mib[3] = {CTL_KERN, KERN_PROCARGS2, pid};
  if (!raw || sysctl(mib, 3, raw, &n, NULL, 0) != 0) {
    printf("  raw: sysctl failed errno=%d\n", errno);
    free(raw);
    return;
  }
  int argc;
  memcpy(&argc, raw, sizeof argc);
  printf("  raw: total=%zu argc=%d; bytes after argc, NUL shown as '.':\n  ", n, argc);
  for (size_t i = 4; i < n && i < 4 + 200; i++) putchar(raw[i] ? raw[i] : '.');
  putchar('\n');
  free(raw);
}


/* --pad: how many NULs follow the exec path in procargs2, by path length mod 8. Copies this
 * binary to names of different lengths next to it (deleted afterwards). */
static int count_nuls_after_path(pid_t pid, size_t *plen) {
  char *raw = calloc(1, 65536);
  size_t n = 65536;
  int mib[3] = {CTL_KERN, KERN_PROCARGS2, pid};
  if (!raw || sysctl(mib, 3, raw, &n, NULL, 0) != 0) { free(raw); return -1; }
  char *p = raw + sizeof(int);
  *plen = strlen(p);
  p += *plen;
  int k = 0;
  while (p < raw + n && *p == '\0') { p++; k++; }
  free(raw);
  return k;
}

static void pad_mode(const char *self) {
  for (int extra = 0; extra < 17; extra++) {
    char path[1200];
    snprintf(path, sizeof path, "%s-", self);
    size_t base = strlen(path);
    for (int i = 0; i < extra; i++) path[base + i] = 'a';
    path[base + extra] = 0;
    FILE *in = fopen(self, "rb"), *out = fopen(path, "wb");
    if (!in || !out) { printf("copy failed for %s\n", path); return; }
    char buf[65536]; size_t r;
    while ((r = fread(buf, 1, sizeof buf, in)) > 0) fwrite(buf, 1, r, out);
    fclose(in); fclose(out); chmod(path, 0755);
    char *envp[] = {"XIOS_A=1", NULL};
    char *argv0[] = {"name", "--child", NULL};
    char *argv1[] = {"", "--child", NULL};
    char *const *sets[2] = {argv0, argv1};
    for (int s = 0; s < 2; s++) {
      pid_t pid;
      if (posix_spawn(&pid, path, NULL, NULL, sets[s], envp)) { printf("spawn failed\n"); continue; }
      usleep(200000);
      size_t plen = 0;
      int k = count_nuls_after_path(pid, &plen);
      printf("pathlen=%zu (mod 8 = %zu) argv[0]=%-6s NULs after path: %d\n", plen, plen % 8, s ? "empty" : "name", k);
      int st; kill(pid, SIGKILL); waitpid(pid, &st, 0);
    }
    unlink(path);
  }
}

int main(int argc, char **argv) {
  if (argc > 1 && strcmp(argv[1], "--child") == 0) { sleep(4); return 0; }
  char self[1024] = "";
  uint32_t sz = sizeof self;
  extern int _NSGetExecutablePath(char *, uint32_t *);
  _NSGetExecutablePath(self, &sz);

  if (argc > 1 && strcmp(argv[1], "--pad") == 0) { pad_mode(self); return 0; }
  struct { const char *name; char *argv[8]; int n; } cases[] = {
    {"middle empty",  {"gtop", "--child", "", "x", NULL}, 4},
    {"trailing empty",{"gtop", "--child", "x", "", NULL}, 4},
    {"two empties",   {"gtop", "--child", "", "", "y", NULL}, 5},
    {"empty argv[0]", {"", "--child", "x", NULL}, 3},
  };
  char *envp[] = {"XIOS_A=1", "XIOS_B=2", NULL};
  for (size_t c = 0; c < sizeof cases / sizeof *cases; c++) {
    pid_t pid;
    int rc = posix_spawn(&pid, self, NULL, NULL, cases[c].argv, envp);
    if (rc) { printf("[%s] spawn failed %d\n", cases[c].name, rc); continue; }
    usleep(300000);
    printf("[%s] child pid %d, expected argc=%d\n", cases[c].name, pid, cases[c].n);
    dump_raw(pid);
    glibtop_proc_args pa;
    char **v = glibtop_get_proc_argv(&pa, pid, 0);
    if (!v) printf("  argv: NULL\n");
    else {
      int k = 0;
      for (; v[k]; k++) printf("  argv[%d] = \"%s\"\n", k, v[k]);
      printf("  -> %d entries, %s\n", k, k == cases[c].n ? "MATCHES argc" : "DIFFERS from argc");
      for (k = 0; v[k]; k++) free(v[k]);
      free(v);
    }
    glibtop_proc_uid u;
    glibtop_get_proc_uid(&u, pid);
    printf("  uid: flags=%lu ppid=%d (we are %d) euid=%d (we are %d)\n", u.flags, u.ppid, getpid(), u.euid, geteuid());
    glibtop_proclist pl;
    pid_t *list = glibtop_get_proclist(&pl, GLIBTOP_KERN_PROC_ALL, 0);
    int found = 0;
    for (unsigned long i = 0; list && i < pl.number; i++) if (list[i] == pid) found = 1;
    printf("  proclist: %lu pids, child %s\n", pl.number, found ? "listed" : "MISSING");
    free(list);
    int st; kill(pid, SIGKILL); waitpid(pid, &st, 0);
  }
  return 0;
}
