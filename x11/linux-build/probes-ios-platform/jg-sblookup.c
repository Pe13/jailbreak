// jg-sblookup: the bootstrap_look_up rows of sandbox-profiles.md ("What the two profiles deny"):
// after confinement with a named profile, can a process look up (a) a Mach service its PARENT
// registered (what Ladybird helpers do) and (b) an Apple system service? Also: confine first or
// look up first? Derived from probes-ladybird-sandbox/sbprobe.c and sbprobe5.c, but writes nothing
// to disk (those two write test files into /var/jb, outside the allowed device area).
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk jg-sblookup.c -o jg-sblookup; ldid -S jg-sblookup
// Run:   ./jg-sblookup <profile>      (as mobile, from /var/jb/var/mobile/tmp/jg/); the program registers a
//        service and spawns itself as the child.
#include <errno.h>
#include <mach/mach.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
extern mach_port_t bootstrap_port;
extern kern_return_t bootstrap_register(mach_port_t, const char *, mach_port_t);
extern kern_return_t bootstrap_look_up(mach_port_t, const char *, mach_port_t *);
extern int sandbox_init_with_parameters(const char *, uint64_t, const char *const[], char **);

static void lk(const char *tag, const char *name)
{
    mach_port_t p = MACH_PORT_NULL;
    kern_return_t kr = bootstrap_look_up(bootstrap_port, name, &p);
    printf("  %-34s look_up(%s): kr=0x%x %s\n", tag, name, kr, kr ? mach_error_string(kr) : "OK");
}
static int child(const char *app, const char *profile)
{
    const char *sys = "com.apple.cfprefsd.daemon";
    printf("[child] profile=%s\n", profile);
    lk("before confinement, app service", app);
    lk("before confinement, system service", sys);
    char *err = NULL;
    int rc = sandbox_init_with_parameters(profile, 1, NULL, &err);
    printf("  confine rc=%d err=%s\n", rc, err ? err : "(none)");
    lk("after confinement, app service", app);
    lk("after confinement, system service", sys);
    return 0;
}
int main(int argc, char **argv)
{
    if (argc >= 4 && !strcmp(argv[1], "child")) return child(argv[2], argv[3]);
    if (argc < 2) return 2;
    char name[128]; snprintf(name, sizeof name, "com.max.jgsb.%d", getpid());
    mach_port_t recv;
    mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &recv);
    mach_port_insert_right(mach_task_self(), recv, recv, MACH_MSG_TYPE_MAKE_SEND);
    kern_return_t kr = bootstrap_register(bootstrap_port, name, recv);
    printf("[parent] bootstrap_register(%s) kr=0x%x\n", name, kr);
    if (kr) return 2;
    char *a[] = { argv[0], "child", name, argv[1], NULL }; pid_t pid;
    if (posix_spawn(&pid, argv[0], NULL, NULL, a, NULL)) return 3;
    int st; waitpid(pid, &st, 0); return 0;
}
