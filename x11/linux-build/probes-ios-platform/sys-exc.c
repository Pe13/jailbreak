// sys-exc: what happens when a process sets its OWN Mach exception ports (signals-and-exceptions.md
// "Mach exception ports set by the process itself are fatal"), and two related claims from
// processes-and-ipc.md:
//   - thread control ports are immovable (mach_port_extract_right on a thread port, sending one
//     in a Mach message): KERN_INVALID_CAPABILITY / death
//   - exception ports set for a CHILD at spawn (posix_spawnattr_setexceptionports_np) are accepted
// Every case runs in its own spawned copy so a kill is visible as a signal in the parent.
// Build: CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
//   $CC -arch arm64 -miphoneos-version-min=16.0 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -O1 sys-exc.c -o sys-exc
//   ldid -S sys-exc        (also tried with -Siosc-gpu-client-ent.xml as sys-exc-gpu)
// Run as mobile:  ./sys-exc     (no args: runs the whole matrix)
#include <errno.h>
#include <mach/mach.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <sys/mman.h>
#include <pthread.h>
#include <unistd.h>

extern char **environ;

static mach_port_t newport(void) {
  mach_port_t p = MACH_PORT_NULL;
  mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &p);
  mach_port_insert_right(mach_task_self(), p, p, MACH_MSG_TYPE_MAKE_SEND);
  return p;
}

static const char *kr(kern_return_t k) { static char b[64]; snprintf(b, sizeof b, "%d (%s)", k, mach_error_string(k)); return b; }

static void *handler(void *arg) {
  mach_port_t p = (mach_port_t)(uintptr_t)arg;
  struct { mach_msg_header_t h; char body[1024]; } m;
  kern_return_t k = mach_msg(&m.h, MACH_RCV_MSG, 0, sizeof m, p, MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
  printf("    handler thread received a message: kr %s, msgh_id %d (2405 = mach_exception_raise, 2401 = exception_raise)\n", kr(k), m.h.msgh_id);
  fflush(stdout);
  _exit(0);
  return NULL;
}

static int child(const char *c) {
  setvbuf(stdout, NULL, _IONBF, 0);
  kern_return_t k;
  mach_port_t p = newport();
  mach_port_t th = mach_thread_self();
  if (!strcmp(c, "task-bad-access")) {
    k = task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, p, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
  } else if (!strcmp(c, "task-bad-access-state")) {  // what SpiderMonkey/wasm uses
    k = task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS | EXC_MASK_BAD_INSTRUCTION,
                                 p, EXCEPTION_STATE_IDENTITY | MACH_EXCEPTION_CODES, ARM_THREAD_STATE64);
  } else if (!strcmp(c, "task-all")) {
    k = task_set_exception_ports(mach_task_self(), EXC_MASK_ALL, p, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
  } else if (!strcmp(c, "task-null")) {
    k = task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, MACH_PORT_NULL, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
  } else if (!strcmp(c, "thread-bad-access")) {
    k = thread_set_exception_ports(th, EXC_MASK_BAD_ACCESS, p, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
  } else if (!strcmp(c, "thread-bad-access-state")) {
    k = thread_set_exception_ports(th, EXC_MASK_BAD_ACCESS | EXC_MASK_BAD_INSTRUCTION,
                                   p, EXCEPTION_STATE_IDENTITY | MACH_EXCEPTION_CODES, ARM_THREAD_STATE64);
  } else if (!strcmp(c, "thread-breakpoint")) {
    k = thread_set_exception_ports(th, EXC_MASK_BREAKPOINT, p, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
  } else if (!strcmp(c, "thread-null")) {
    k = thread_set_exception_ports(th, EXC_MASK_BAD_ACCESS, MACH_PORT_NULL, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
  } else if (!strcmp(c, "thread-swap")) {
    exception_mask_t m[EXC_TYPES_COUNT]; mach_msg_type_number_t n = EXC_TYPES_COUNT;
    mach_port_t hs[EXC_TYPES_COUNT]; exception_behavior_t bs[EXC_TYPES_COUNT]; thread_state_flavor_t fs[EXC_TYPES_COUNT];
    k = thread_swap_exception_ports(th, EXC_MASK_BAD_ACCESS, p, EXCEPTION_DEFAULT, THREAD_STATE_NONE, m, &n, hs, bs, fs);
  } else if (!strcmp(c, "task-get")) {  // reading is harmless?
    exception_mask_t m[EXC_TYPES_COUNT]; mach_msg_type_number_t n = EXC_TYPES_COUNT;
    mach_port_t hs[EXC_TYPES_COUNT]; exception_behavior_t bs[EXC_TYPES_COUNT]; thread_state_flavor_t fs[EXC_TYPES_COUNT];
    k = task_get_exception_ports(mach_task_self(), EXC_MASK_ALL, m, &n, hs, bs, fs);
    printf("    task_get_exception_ports: %u handlers\n", n);
    for (unsigned i = 0; i < n; i++) printf("      mask 0x%x port 0x%x behavior 0x%x flavor %d\n", m[i], hs[i], bs[i], fs[i]);
  } else if (!strcmp(c, "thread-extract")) {
    // immovable? try to take a send right to our own thread port out of the task's name space
    mach_port_t out = MACH_PORT_NULL; mach_msg_type_name_t t = 0;
    k = mach_port_extract_right(mach_task_self(), th, MACH_MSG_TYPE_COPY_SEND, &out, &t);
    printf("    mach_port_extract_right(thread port, COPY_SEND) -> %s\n", kr(k));
    k = mach_port_extract_right(mach_task_self(), th, MACH_MSG_TYPE_MAKE_SEND, &out, &t);
    printf("    mach_port_extract_right(thread port, MAKE_SEND) -> %s\n", kr(k));
    mach_port_t tk = MACH_PORT_NULL;
    k = mach_port_extract_right(mach_task_self(), mach_task_self(), MACH_MSG_TYPE_COPY_SEND, &tk, &t);
    printf("    mach_port_extract_right(task port, COPY_SEND) -> %s\n", kr(k));
    k = mach_port_extract_right(mach_task_self(), p, MACH_MSG_TYPE_COPY_SEND, &tk, &t);
    printf("    mach_port_extract_right(ordinary port, COPY_SEND) -> %s   (control)\n", kr(k));
    k = KERN_SUCCESS;
  } else if (!strcmp(c, "thread-send")) {
    // send the thread port (copy send) in a message to our own port
    struct { mach_msg_header_t h; mach_msg_body_t b; mach_msg_port_descriptor_t d; } m;
    memset(&m, 0, sizeof m);
    m.h.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, 0) | MACH_MSGH_BITS_COMPLEX;
    m.h.msgh_size = sizeof m; m.h.msgh_remote_port = p;
    m.b.msgh_descriptor_count = 1;
    m.d.name = th; m.d.disposition = MACH_MSG_TYPE_COPY_SEND; m.d.type = MACH_MSG_PORT_DESCRIPTOR;
    k = mach_msg(&m.h, MACH_SEND_MSG | MACH_SEND_TIMEOUT, sizeof m, 0, MACH_PORT_NULL, 100, MACH_PORT_NULL);
    printf("    mach_msg sending the thread port (copy send) -> %s\n", kr(k));
    m.d.name = p; m.h.msgh_size = sizeof m;
    k = mach_msg(&m.h, MACH_SEND_MSG | MACH_SEND_TIMEOUT, sizeof m, 0, MACH_PORT_NULL, 100, MACH_PORT_NULL);
    printf("    mach_msg sending an ordinary port (control) -> %s\n", kr(k));
    k = KERN_SUCCESS;
  } else if (!strcmp(c, "deliver")) {
    // set the task's BAD_ACCESS port to our own port, with a handler thread, then fault
    k = task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, p, EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES, THREAD_STATE_NONE);
    printf("    task_set_exception_ports -> %s\n", kr(k));
    pthread_t t;
    pthread_create(&t, NULL, handler, (void *)(uintptr_t)p);
    usleep(100000);
    char *mem = mmap(NULL, 16384, PROT_NONE, MAP_ANON | MAP_PRIVATE, -1, 0);
    printf("    faulting on a PROT_NONE page...\n");
    volatile char x = *mem;
    (void)x;
    printf("    fault returned (no exception delivered?)\n");
  } else { puts("unknown case"); return 2; }
  printf("    survived; kern_return %s\n", kr(k));
  // after setting, do something to see the process is still alive and what the ports are now
  getpid();
  return 0;
}

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);
  if (argc > 2 && !strcmp(argv[1], "child")) return child(argv[2]);
  const char *cases[] = {"task-get", "task-bad-access", "task-bad-access-state", "task-all", "task-null",
                         "thread-bad-access", "thread-bad-access-state", "thread-breakpoint", "thread-null",
                         "thread-swap", "thread-extract", "thread-send", "deliver"};
  for (unsigned i = 0; i < sizeof cases / sizeof *cases; i++) {
    printf("-- %s\n", cases[i]);
    fflush(stdout);
    char *av[] = {argv[0], "child", (char *)cases[i], NULL};
    pid_t pid;
    int r = posix_spawn(&pid, argv[0], NULL, NULL, av, environ);
    if (r) { printf("  spawn failed %d\n", r); continue; }
    int st = 0;
    waitpid(pid, &st, 0);
    if (WIFSIGNALED(st)) printf("  child KILLED by signal %d (%s)\n", WTERMSIG(st), strsignal(WTERMSIG(st)));
    else printf("  child exited %d\n", WEXITSTATUS(st));
  }
  // exception ports for a CHILD set at spawn
  {
    mach_port_t p = newport();
    posix_spawnattr_t at;
    posix_spawnattr_init(&at);
    int r = posix_spawnattr_setexceptionports_np(&at, EXC_MASK_BAD_ACCESS, p, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
    printf("-- exception port set for a child at spawn: setexceptionports_np -> %d\n", r);
    char *av[] = {argv[0], "child", "task-get", NULL};
    pid_t pid;
    fflush(stdout);
    r = posix_spawn(&pid, argv[0], &at, NULL, av, environ);
    int st = 0;
    if (r == 0) waitpid(pid, &st, 0);
    printf("  posix_spawn -> %d; child status 0x%x\n", r, st);
  }
  return 0;
}
