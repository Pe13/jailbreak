# Processes and IPC

**Short version:** `posix_spawn` works, including `addchdir_np`, and so does `fork()` under
Dopamine; scripts need libiosexec (`filesystem-and-users.md`). Get a child's task port with
`task_for_pid` and `get-task-allow`, never by having it send its own; never put a thread port
in a message. Set close-on-exec and non-blocking with `fcntl`, not socket flags. Share memory
with `shm_open` descriptors (names of 31 bytes at most) over Unix sockets.

## Starting processes

- `posix_spawn_file_actions_addchdir_np` works (a spawned `pwd` ran in the given directory),
  although the SDK marks it unavailable on iOS (`sysapis.c`, `sysapis-results-2026-12-01.txt`;
  `sdk-availability.md`).
- `responsibility_spawnattrs_setdisclaim` (macOS's "don't make me responsible for the child")
  doesn't exist (`sysapis.c`).
- Scripts with a `#!` line fail unless the caller links libiosexec: see
  `filesystem-and-users.md`, "There is no `/bin/sh`". `system()` returns 127 for the same
  reason (`libsystem-and-frameworks.md`).

### `fork()` works under Dopamine

- **Fact:** `fork()` works from an unsandboxed process (run as `mobile`): the child runs, can
  `exec`, and the parent reads its status with `waitpid`; also after the parent has created a
  thread. Both SDKs declare `fork` normally (prohibited only on watchOS and tvOS:
  `unistd.h`); a 2026-12-02 audit note said it was marked unavailable on iOS, which was wrong.
- **Source:** iOS 16.6, 2026-12-02: `sys-limits.c` (fork mode),
  `sys-limits-results-2026-12-02.txt`; `ports-libc.c`, `ports-libc-results-2026-12-02.txt`.
- **Dopamine:** Dopamine ships `/var/jb/basebin/forkfix.dylib`, and its `systemhook.dylib`
  (loaded into the processes it starts) names that file and a `process-fork` string.
  **Unverified:** that forkfix is what makes `fork()` work here, and whether `fork()` works
  without Dopamine's hooks or in a sandboxed app. Check by listing the probe's loaded images
  (`_dyld_image_count`) and, on a device without Dopamine, rerunning it.
- **In code:** usable in our programs as declared.

## Another process's working directory: `proc_pidinfo`, not `/proc`

- **You see:** code that reads `/proc/<pid>/cwd` (a terminal opening a new window or a hint
  command in the shell's folder) falls back to the home directory or errors with ENOENT.
- **Fact:** iOS has no `/proc`. `proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info,
  sizeof info)` returns a `struct proc_vnodepathinfo` whose `pvi_cdir.vip_path` is the process's
  working directory: it worked for a child and for another process of the same user (`mobile`),
  and failed EPERM for launchd. The path comes back resolved (`/var/jb` expanded to the
  `/private/preboot/.../procursus` directory), which `chdir` accepts. The iOS SDK has no
  `<libproc.h>`; the function is in libSystem, so declare it (and the struct, from macOS's
  `<sys/proc_info.h>`) yourself. Rust's `libc` crate declares it for all Apple targets.
- **Source:** iOS 16.6, 2026-12-11, as `mobile`, ad hoc signed: `proc-pidinfo-cwd.c`,
  `proc-pidinfo-cwd-results-2026-12-11.txt`.
- **In code:** take the macOS branch on iOS (`target_vendor = "apple"`, `__APPLE__`):
  alacritty patch 0003 compiles its `src/macos/proc.rs` for iOS.

## Task ports

Source: `x11/linux-build/probes-ios-platform/taskport.c` (README there), results in
`taskport-results-2026-12-01.txt`, run as `mobile` on iOS 16.6.

- `task_for_pid` on another process works when the target has `get-task-allow` or the caller
  has `task_for_pid-allow`. `com.apple.system-task-ports` is never needed for our own
  processes. **Unverified:** that it fails (KERN_FAILURE) with neither: `run-all.sh` has no
  plain/plain `tfp` case, so no saved result shows it.
- **A process can't send its own task port**: a child that sends `mach_task_self()` to its
  parent (macOS's handoff, through a bootstrap or exception port given at spawn) dies.
- **Unverified:** that iOS launchd refuses the `bootstrap_check_in` service macOS's handoff
  uses (stated in the probe README, not re-measured).

### A thread port in a Mach message kills the sender

- **You see:** the process dies with SIGKILL; the crash report says `EXC_GUARD`,
  `GUARD_TYPE_MACH_PORT`, `ILLEGAL_MOVE`. Firefox's crash reporter did this.
- **Fact:** putting the thread's own control port in a message (copy-send, as a port
  descriptor) kills the sender; the same message with an ordinary port is delivered.
  Extracting the thread port inside the same task with `MACH_MSG_TYPE_COPY_SEND` succeeds
  (`MAKE_SEND`: `KERN_INVALID_RIGHT`).
- **Source:** iOS 16.6, 2026-12-02: `sys-exc.c` modes `thread-send` and `thread-extract`,
  `sys-exc-results-2026-12-02.txt`. **Unverified:** the `KERN_INVALID_CAPABILITY` this page
  used to give for extracting the port from another task.
- **In code:** pass thread ids, not thread ports (Firefox patch 0010).

## Sockets

- **Fact:** no `accept4`. `socket()` and `socketpair()` reject Linux's `SOCK_CLOEXEC`
  (0x80000, and the 0x10000000 compat value) and `SOCK_NONBLOCK` (0x800) in the type with
  EPROTONOSUPPORT. `recvmsg` accepts Linux's `MSG_CMSG_CLOEXEC` (0x40000000) without error;
  whether received descriptors then get close-on-exec is **Unverified**. `fcntl(F_SETFD,
  FD_CLOEXEC)` and `O_NONBLOCK` work.
- **Source:** `sysapis.c`, `sysapis-results-2026-12-01.txt`; `sys-ipc.c`,
  `sys-ipc-results-2026-12-02.txt`.
- **In code:** create the socket plainly, then set the flags with `fcntl`.

## Shared memory

- **Fact:** `shm_open` + `shm_unlink` + `ftruncate` + `mmap` work, and a descriptor passed
  over a Unix socket (`SCM_RIGHTS`) to a separately spawned process maps the same memory in
  both directions. Names are limited to **31 bytes** (a 46-byte name gives ENAMETOOLONG).
  System V `shmget` kills the caller (`libsystem-and-frameworks.md`).
- **Source:** `sys-ipc.c`, `sys-ipc-results-2026-12-02.txt`. Firefox's patch 0010 shares
  memory this way.
- Unnamed semaphores (`sem_init`) return ENOSYS: see `platform-basics.md`.
