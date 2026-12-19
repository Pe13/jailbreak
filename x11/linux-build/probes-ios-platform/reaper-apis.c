/* reaper-apis: can an iOS process do what Ladybird's macOS ProcessReaper does?
 * ProcessReaper (Services/ProcessReaper/main.cpp) kills a browser's helpers once the browser is
 * gone, because the kernel does not. For each helper it needs task_name_for_pid() and
 * task_info(TASK_AUDIT_TOKEN), audit_token_to_pid(), proc_pidpath_audittoken() and an
 * EVFILT_PROC/NOTE_EXIT kqueue filter. This checks each one on a child it spawns, then checks
 * that a child outlives a parent killed with SIGKILL (the case the reaper exists for).
 *
 *   reaper-apis
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 reaper-apis.c -lbsm -o reaper-apis && ldid -S reaper-apis
 * libbsm.h and libproc.h are not in the iOS SDK, so the two functions are declared here. */
#include <errno.h>
#include <mach/mach.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/event.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
pid_t audit_token_to_pid(audit_token_t);
int proc_pidpath_audittoken(audit_token_t *, void *, uint32_t);

static pid_t spawn_sleep(char const *seconds)
{
    char *argv[] = { "sleep", (char *)seconds, NULL };
    pid_t pid = -1;
    int rc = posix_spawnp(&pid, "sleep", NULL, NULL, argv, environ);
    if (rc != 0) {
        printf("posix_spawnp(sleep): %s\n", strerror(rc));
        return -1;
    }
    return pid;
}

int main(void)
{
    printf("uid %d\n", getuid());
    pid_t child = spawn_sleep("30");
    if (child < 0)
        return 1;

    mach_port_t name = MACH_PORT_NULL;
    kern_return_t kr = task_name_for_pid(mach_task_self(), child, &name);
    printf("task_name_for_pid(child)          kr=%d (%s)\n", kr, mach_error_string(kr));

    audit_token_t token;
    memset(&token, 0, sizeof token);
    if (kr == KERN_SUCCESS) {
        mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
        kr = task_info(name, TASK_AUDIT_TOKEN, (task_info_t)&token, &count);
        printf("task_info(TASK_AUDIT_TOKEN)       kr=%d (%s)\n", kr, mach_error_string(kr));
        printf("audit_token_to_pid                %d (child %d)\n", audit_token_to_pid(token), child);
        char path[1024] = { 0 };
        int n = proc_pidpath_audittoken(&token, path, sizeof path);
        printf("proc_pidpath_audittoken           %d \"%s\"\n", n, n > 0 ? path : strerror(errno));
    }

    int kq = kqueue();
    struct kevent change;
    EV_SET(&change, child, EVFILT_PROC, EV_ADD | EV_ONESHOT, NOTE_EXIT, 0, NULL);
    printf("kevent(EVFILT_PROC, NOTE_EXIT)    %d\n", kevent(kq, &change, 1, NULL, 0, NULL));
    kill(child, SIGTERM);
    struct kevent event;
    struct timespec timeout = { 5, 0 };
    int got = kevent(kq, NULL, 0, &event, 1, &timeout);
    printf("NOTE_EXIT delivered               %s\n", got == 1 && (event.fflags & NOTE_EXIT) ? "yes" : "no");
    if (kr == KERN_SUCCESS) {
        char path[1024] = { 0 };
        int n = proc_pidpath_audittoken(&token, path, sizeof path);
        printf("proc_pidpath_audittoken (exited)  %d (%s)\n", n, n > 0 ? "still answers" : "fails, as the reaper expects");
    }
    waitpid(child, NULL, 0);

    /* A grandchild started by a child that is then SIGKILLed: does it stay? */
    fflush(stdout);
    pid_t middle = fork();
    if (middle == 0) {
        pid_t grandchild = spawn_sleep("20");
        printf("grandchild                        %d\n", grandchild);
        fflush(stdout);
        pause();
        _exit(0);
    }
    sleep(1);
    kill(middle, SIGKILL);
    waitpid(middle, NULL, 0);
    sleep(1);
    printf("after SIGKILL of its parent: ");
    fflush(stdout);
    char *ps[] = { "sh", "-c", "ps -o pid,ppid,command -ax | grep '[s]leep 20' || echo 'grandchild gone'", NULL };
    pid_t ps_pid;
    posix_spawnp(&ps_pid, "sh", NULL, NULL, ps, environ);
    waitpid(ps_pid, NULL, 0);
    return 0;
}
