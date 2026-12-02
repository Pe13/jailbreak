/*
 * Firefox IPC probe: can the parent get a child's task port on iOS 16, and can it move Mach
 * send rights with it the way Firefox's macOS broker does?
 *
 * Firefox on Darwin passes shared memory (mach_make_memory_entry_64) and semaphores as Mach
 * send rights. Over its socket channels the parent is the broker: it holds each child's task
 * port and moves rights with mach_port_allocate/mach_port_extract_right on that task
 * (BrokerTransferSendRight / BrokerExtractSendRight in ipc/chromium/.../ipc_channel_posix.cc).
 * macOS gets the task port by the child sending it over a bootstrap_check_in service, which
 * launchd refuses on iOS without a plist. This probe tries the alternatives:
 *
 *   handoff-bootstrap  the parent sets the child's TASK_BOOTSTRAP_PORT at spawn
 *                      (posix_spawnattr_setspecialport_np); the child sends mach_task_self()
 *                      there and gets its real bootstrap port back. No entitlement.
 *   handoff-exc        same, carried by an exception port (posix_spawnattr_setexceptionports_np),
 *                      so the child's startup lookups never reach the parent. No entitlement.
 *   tfp                the parent calls task_for_pid() on the child. Needs entitlements; which
 *                      ones is what the matrix in run-all.sh measures.
 *
 * With the task port it runs Firefox's operations: memory entry parent -> child (transfer),
 * semaphore parent -> child (transfer), memory entry child -> parent (extract). The child's
 * port names travel over a socketpair, as in Firefox.
 *
 * Usage: taskport parent <handoff-bootstrap|handoff-exc|tfp> <child-binary>
 *        (the parent spawns "<child-binary> child <mode>" with the socket on fd 3)
 */
#include <errno.h>
#include <mach/mach.h>
#include <mach/vm_map.h> /* mach_vm.h is macOS-only; vm_* is 64-bit on arm64 */
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
extern kern_return_t bootstrap_look_up(mach_port_t bp, const char *name, mach_port_t *sp);
extern int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);

#define MAGIC_ID 0x46784950 /* "FxIP" */
#define SOCK_FD 3
#define CARRIER_EXC_MASK EXC_MASK_BAD_INSTRUCTION
#define PAGE 16384

static const char *role = "?";
static int failures;

#define LOG(...) do { printf("[%s %d] ", role, getpid()); printf(__VA_ARGS__); printf("\n"); } while (0)

static void result(const char *what, kern_return_t kr) {
    if (kr == KERN_SUCCESS) {
        LOG("PASS %s", what);
    } else {
        LOG("FAIL %s: 0x%x %s", what, kr, mach_error_string(kr));
        failures++;
    }
}

static void print_cs(void) {
    uint32_t flags = 0;
    if (csops(getpid(), 0 /* CS_OPS_STATUS */, &flags, sizeof(flags)) != 0) {
        LOG("csops: %s", strerror(errno));
        return;
    }
    LOG("cs flags 0x%08x%s%s%s", flags,
        (flags & 0x4000000) ? " platform-binary" : "",
        (flags & 0x4) ? " get-task-allow" : "",
        (flags & 0x10000000) ? " debugged" : "");
}

/* Fixed-size records over the socket: an opcode and a port name. */
struct rec { char op; uint32_t val; };

static void send_rec(char op, uint32_t val) {
    struct rec r = { op, val };
    if (write(SOCK_FD, &r, sizeof(r)) != sizeof(r)) { LOG("socket write: %s", strerror(errno)); exit(3); }
}

static struct rec recv_rec(char expect) {
    struct rec r;
    ssize_t n = read(SOCK_FD, &r, sizeof(r));
    if (n != sizeof(r)) { LOG("socket read: %zd %s", n, strerror(errno)); exit(3); }
    if (expect && r.op != expect) { LOG("protocol: got '%c', expected '%c'", r.op, expect); exit(3); }
    return r;
}

/* One port descriptor, as Firefox's MachSinglePortMessage. */
typedef struct {
    mach_msg_header_t header;
    mach_msg_body_t body;
    mach_msg_port_descriptor_t port;
} port_msg_t;

typedef struct {
    port_msg_t m;
    mach_msg_trailer_t trailer;
} port_msg_rcv_t;

static kern_return_t send_port(mach_port_t dest, mach_msg_type_name_t dest_disp, mach_port_t reply,
                               mach_port_t attach, mach_msg_type_name_t attach_disp) {
    port_msg_t msg;
    memset(&msg, 0, sizeof(msg));
    msg.header.msgh_bits = MACH_MSGH_BITS(dest_disp, reply ? MACH_MSG_TYPE_MAKE_SEND_ONCE : 0) |
                           MACH_MSGH_BITS_COMPLEX;
    msg.header.msgh_size = sizeof(msg);
    msg.header.msgh_remote_port = dest;
    msg.header.msgh_local_port = reply;
    msg.header.msgh_id = MAGIC_ID;
    msg.body.msgh_descriptor_count = 1;
    msg.port.name = attach;
    msg.port.disposition = attach_disp;
    msg.port.type = MACH_MSG_PORT_DESCRIPTOR;
    return mach_msg(&msg.header, MACH_SEND_MSG | MACH_SEND_TIMEOUT, sizeof(msg), 0, MACH_PORT_NULL,
                    2000, MACH_PORT_NULL);
}

/* Receive our message on `port`, destroying strays (e.g. libxpc lookups sent to a borrowed
 * bootstrap port). Returns the attached port and the reply port. */
static kern_return_t recv_port(mach_port_t port, mach_port_t *attached, mach_port_t *reply, int *strays) {
    union { port_msg_rcv_t r; char buf[8192]; } u;
    for (;;) {
        memset(&u, 0, sizeof(u));
        kern_return_t kr = mach_msg(&u.r.m.header, MACH_RCV_MSG | MACH_RCV_TIMEOUT | MACH_RCV_LARGE, 0,
                                    sizeof(u), port, 5000, MACH_PORT_NULL);
        if (kr != KERN_SUCCESS) return kr;
        if (u.r.m.header.msgh_id != MAGIC_ID || !(u.r.m.header.msgh_bits & MACH_MSGH_BITS_COMPLEX) ||
            u.r.m.body.msgh_descriptor_count != 1) {
            if (strays) (*strays)++;
            mach_msg_destroy(&u.r.m.header);
            continue;
        }
        *attached = u.r.m.port.name;
        if (reply) *reply = u.r.m.header.msgh_remote_port;
        return KERN_SUCCESS;
    }
}

/* BrokerTransferSendRight: a receive right made inside the other task, then the right sent
 * to it through a send-once right extracted from it. Returns the name in the other task. */
static kern_return_t broker_transfer(task_t task, mach_port_t right, mach_port_name_t *endpoint) {
    kern_return_t kr = mach_port_allocate(task, MACH_PORT_RIGHT_RECEIVE, endpoint);
    if (kr) { LOG("  mach_port_allocate(child task): 0x%x %s", kr, mach_error_string(kr)); return kr; }
    mach_port_limits_t limits = { .mpl_qlimit = 1 };
    kr = mach_port_set_attributes(task, *endpoint, MACH_PORT_LIMITS_INFO, (mach_port_info_t)&limits,
                                  MACH_PORT_LIMITS_INFO_COUNT);
    if (kr) { LOG("  mach_port_set_attributes(child task): 0x%x %s", kr, mach_error_string(kr)); return kr; }
    mach_port_t send_once;
    mach_msg_type_name_t type;
    kr = mach_port_extract_right(task, *endpoint, MACH_MSG_TYPE_MAKE_SEND_ONCE, &send_once, &type);
    if (kr) { LOG("  mach_port_extract_right(MAKE_SEND_ONCE): 0x%x %s", kr, mach_error_string(kr)); return kr; }
    kr = send_port(send_once, MACH_MSG_TYPE_MOVE_SEND_ONCE, MACH_PORT_NULL, right, MACH_MSG_TYPE_COPY_SEND);
    if (kr) LOG("  send into child endpoint: 0x%x %s", kr, mach_error_string(kr));
    return kr;
}

static kern_return_t make_memory(const char *text, vm_address_t *addr, mach_port_t *entry) {
    kern_return_t kr = vm_allocate(mach_task_self(), addr, PAGE, VM_FLAGS_ANYWHERE);
    if (kr) return kr;
    strcpy((char *)*addr, text);
    memory_object_size_t size = PAGE;
    return mach_make_memory_entry_64(mach_task_self(), &size, *addr, VM_PROT_READ | VM_PROT_WRITE,
                                     entry, MACH_PORT_NULL);
}

static kern_return_t map_memory(mach_port_t entry, vm_address_t *addr) {
    *addr = 0;
    return vm_map(mach_task_self(), addr, PAGE, 0, VM_FLAGS_ANYWHERE, entry, 0, FALSE,
                       VM_PROT_READ | VM_PROT_WRITE, VM_PROT_READ | VM_PROT_WRITE, VM_INHERIT_NONE);
}

/* ---------------------------------------------------------------- child */

static int child_main(const char *mode) {
    role = "child";
    print_cs();

    if (!strcmp(mode, "handoff-bootstrap") || !strcmp(mode, "handoff-exc")) {
        int via_bootstrap = !strcmp(mode, "handoff-bootstrap");
        mach_port_t carrier = MACH_PORT_NULL;
        kern_return_t kr;
        if (via_bootstrap) {
            kr = task_get_bootstrap_port(mach_task_self(), &carrier);
        } else {
            exception_mask_t masks[EXC_TYPES_COUNT];
            mach_msg_type_number_t count = EXC_TYPES_COUNT;
            exception_handler_t ports[EXC_TYPES_COUNT];
            exception_behavior_t behaviors[EXC_TYPES_COUNT];
            thread_state_flavor_t flavors[EXC_TYPES_COUNT];
            kr = task_get_exception_ports(mach_task_self(), CARRIER_EXC_MASK, masks, &count, ports,
                                          behaviors, flavors);
            if (kr == KERN_SUCCESS) carrier = count ? ports[0] : MACH_PORT_NULL;
        }
        result("child: read the carrier port", kr);
        if (kr || !MACH_PORT_VALID(carrier)) { LOG("no carrier port"); send_rec('X', 0); return 1; }

        mach_port_t reply;
        mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &reply);
        kr = send_port(carrier, MACH_MSG_TYPE_COPY_SEND, reply, mach_task_self(), MACH_MSG_TYPE_COPY_SEND);
        result("child: send mach_task_self() to the parent", kr);
        if (kr) { send_rec('X', 0); return 1; }

        mach_port_t real_bootstrap = MACH_PORT_NULL;
        kr = recv_port(reply, &real_bootstrap, NULL, NULL);
        result("child: receive the parent's reply", kr);
        if (via_bootstrap) {
            kr = task_set_bootstrap_port(mach_task_self(), real_bootstrap);
            result("child: restore the real bootstrap port", kr);
            bootstrap_port = real_bootstrap;
            mach_port_t svc;
            kr = bootstrap_look_up(bootstrap_port, "com.apple.system.notification_center", &svc);
            result("child: bootstrap_look_up after restore", kr);
        } else {
            mach_port_deallocate(mach_task_self(), real_bootstrap);
            kr = task_set_exception_ports(mach_task_self(), CARRIER_EXC_MASK, MACH_PORT_NULL,
                                          EXCEPTION_DEFAULT, THREAD_STATE_NONE);
            result("child: clear the carrier exception port", kr);
        }
    }

    send_rec('R', 0);
    for (;;) {
        struct rec r = recv_rec(0);
        switch (r.op) {
        case 'M': { /* memory entry from the parent, received on a port the parent made in us */
            mach_port_t entry = MACH_PORT_NULL;
            kern_return_t kr = recv_port(r.val, &entry, NULL, NULL);
            result("child: receive the memory entry", kr);
            vm_address_t addr = 0;
            if (!kr) kr = map_memory(entry, &addr);
            if (!kr) {
                LOG("mapped parent memory: \"%s\"", (char *)addr);
                strcpy((char *)addr, "child was here");
            }
            result("child: map the parent's memory", kr);
            send_rec('m', kr);
            break;
        }
        case 'S': {
            mach_port_t sem = MACH_PORT_NULL;
            kern_return_t kr = recv_port(r.val, &sem, NULL, NULL);
            result("child: receive the semaphore", kr);
            if (!kr) kr = semaphore_signal(sem);
            result("child: semaphore_signal", kr);
            send_rec('s', kr);
            break;
        }
        case 'E': { /* a memory entry of ours for the parent to extract */
            vm_address_t addr = 0;
            mach_port_t entry = MACH_PORT_NULL;
            kern_return_t kr = make_memory("hello from the child", &addr, &entry);
            result("child: make a memory entry", kr);
            send_rec('e', kr ? 0 : entry);
            break;
        }
        case 'Q':
            LOG("done");
            return 0;
        default:
            LOG("unknown op '%c'", r.op);
            return 1;
        }
    }
}

/* ---------------------------------------------------------------- parent */

static int parent_main(const char *mode, const char *child_path) {
    role = "parent";
    print_cs();
    int handoff_bootstrap = !strcmp(mode, "handoff-bootstrap");
    int handoff_exc = !strcmp(mode, "handoff-exc");
    int tfp = !strcmp(mode, "tfp");
    if (!handoff_bootstrap && !handoff_exc && !tfp) { LOG("unknown mode %s", mode); return 2; }

    int sv[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, sv)) { LOG("socketpair: %s", strerror(errno)); return 2; }

    posix_spawnattr_t attr;
    posix_spawn_file_actions_t fa;
    posix_spawnattr_init(&attr);
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_adddup2(&fa, sv[1], SOCK_FD);

    mach_port_t carrier = MACH_PORT_NULL;
    if (handoff_bootstrap || handoff_exc) {
        mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &carrier);
        mach_port_insert_right(mach_task_self(), carrier, carrier, MACH_MSG_TYPE_MAKE_SEND);
        int rc = handoff_bootstrap
                     ? posix_spawnattr_setspecialport_np(&attr, carrier, TASK_BOOTSTRAP_PORT)
                     : posix_spawnattr_setexceptionports_np(&attr, CARRIER_EXC_MASK, carrier,
                                                            EXCEPTION_DEFAULT, THREAD_STATE_NONE);
        LOG("%s: %d", handoff_bootstrap ? "setspecialport_np" : "setexceptionports_np", rc);
    }

    char *argv[] = { (char *)child_path, "child", (char *)mode, NULL };
    pid_t pid;
    int rc = posix_spawn(&pid, child_path, &fa, &attr, argv, environ);
    if (rc) { LOG("posix_spawn: %s", strerror(rc)); return 2; }
    close(sv[1]);
    LOG("spawned child %d (%s)", pid, mode);

    task_t task = MACH_PORT_NULL;
    kern_return_t kr;
    if (tfp) {
        recv_rec('R');
        kr = task_for_pid(mach_task_self(), pid, &task);
        result("parent: task_for_pid(child)", kr);
    } else {
        mach_port_t reply = MACH_PORT_NULL;
        int strays = 0;
        kr = recv_port(carrier, &task, &reply, &strays);
        LOG("stray messages on the carrier: %d", strays);
        result("parent: receive the child's task port", kr);
        if (!kr) {
            kern_return_t kr2 = send_port(reply, MACH_MSG_TYPE_MOVE_SEND_ONCE, MACH_PORT_NULL,
                                          bootstrap_port, MACH_MSG_TYPE_COPY_SEND);
            result("parent: reply with the real bootstrap port", kr2);
        }
        struct rec r = recv_rec(0);
        if (r.op != 'R') { LOG("child failed the handoff"); kr = kr ? kr : KERN_FAILURE; }
    }

    if (kr == KERN_SUCCESS) {
        int task_pid = -1;
        kern_return_t k = pid_for_task(task, &task_pid);
        LOG("pid_for_task: %d (kr 0x%x)", task_pid, k);
        if (task_pid != pid) { LOG("FAIL the task port is not the child's"); failures++; }

        /* 1. Shared memory, parent -> child (BrokerTransferSendRight). */
        vm_address_t addr = 0;
        mach_port_t entry = MACH_PORT_NULL;
        k = make_memory("hello from the parent", &addr, &entry);
        result("parent: make a memory entry", k);
        mach_port_name_t endpoint = 0;
        if (!k) k = broker_transfer(task, entry, &endpoint);
        result("parent: transfer the memory entry into the child", k);
        if (!k) {
            send_rec('M', endpoint);
            struct rec r = recv_rec('m');
            if (r.val == 0) {
                LOG("parent memory now reads: \"%s\"", (char *)addr);
                if (strcmp((char *)addr, "child was here")) { LOG("FAIL child's write not visible"); failures++; }
                else LOG("PASS shared memory parent -> child is shared both ways");
            }
        }

        /* 2. Semaphore, parent -> child (CrossProcessSemaphore_mach). */
        semaphore_t sem;
        k = semaphore_create(mach_task_self(), &sem, SYNC_POLICY_FIFO, 0);
        if (!k) k = broker_transfer(task, sem, &endpoint);
        result("parent: transfer a semaphore into the child", k);
        if (!k) {
            send_rec('S', endpoint);
            recv_rec('s');
            mach_timespec_t ts = { 2, 0 };
            k = semaphore_timedwait(sem, ts);
            result("parent: semaphore_timedwait sees the child's signal", k);
        }

        /* 3. Shared memory, child -> parent (BrokerExtractSendRight). */
        send_rec('E', 0);
        struct rec r = recv_rec('e');
        if (r.val) {
            mach_port_t got = MACH_PORT_NULL;
            mach_msg_type_name_t type;
            k = mach_port_extract_right(task, r.val, MACH_MSG_TYPE_MOVE_SEND, &got, &type);
            result("parent: extract the child's memory entry", k);
            vm_address_t a2 = 0;
            if (!k) k = map_memory(got, &a2);
            result("parent: map the child's memory", k);
            if (!k) LOG("child memory reads: \"%s\"", (char *)a2);
        } else {
            LOG("FAIL child could not make a memory entry");
            failures++;
        }
    } else {
        failures++;
    }

    send_rec('Q', 0);
    int status = 0;
    waitpid(pid, &status, 0);
    LOG("child exit status %d%s", WIFEXITED(status) ? WEXITSTATUS(status) : -1,
        WIFSIGNALED(status) ? " (killed by a signal)" : "");
    LOG("RESULT %s: %s", mode, failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc >= 3 && !strcmp(argv[1], "child")) return child_main(argv[2]);
    if (argc >= 4 && !strcmp(argv[1], "parent")) return parent_main(argv[2], argv[3]);
    fprintf(stderr, "usage: %s parent <handoff-bootstrap|handoff-exc|tfp> <child-binary>\n", argv[0]);
    return 2;
}
