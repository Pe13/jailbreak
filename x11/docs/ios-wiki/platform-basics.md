# Platform basics

Small facts that break ports in surprising ways. Most came from the guide's old "iOS traps"
list (moved here 2026-12-01) and were measured on 2026-12-02.

**Short version:** raise the open-file limit in launchers of programs that hold many files;
don't expect udev, DRM, `/proc` or systemd; thread stacks are multiples of 16 KiB and the main
thread gets about 924 KiB unless the binary asks for more; no unnamed semaphores. Apple target
macros are in `apple-target-in-upstream-code.md`; which libSystem functions and frameworks
exist is in `libsystem-and-frameworks.md`.

## Linux subsystems that don't exist

- **Fact:** no `/proc`, no `/dev/dri` (DRM, GBM, dmabuf). No udev, systemd/logind, PAM
  password quality or VA-API files at their Linux paths.
- **Source:** `sys-limits.c` (paths mode), `sys-limits-results-2026-12-02.txt`, iOS 16.6.
  For udev, systemd, PAM and VA-API this checks only that their files are absent.
- **In code:** stub libraries for the desktop's udev, gudev, pwquality and gsound
  dependencies (FIX_STRATEGIES 8.15); GPU buffers through IOSurface instead of DRM
  (`gpu-and-egl.md`); hardware video through VideoToolbox (`videotoolbox.md`).

## The soft limit on open files is 256

- **You see:** unrelated errors together: FreeType error 1 (cannot open resource), SQLite
  error 14 ("unable to open database file"), then a crash (Krita at startup: it holds every
  font file open).
- **Fact:** soft `RLIMIT_NOFILE` 256, hard unlimited, `kern.maxfilesperproc` 10240. Raising the
  soft limit works (`setrlimit`, also with `RLIM_INFINITY` accepted), and the 257th open fails
  with EMFILE before that. VTE's `fdwalk`, which derives its range from the limit, also failed
  on Darwin (observed, `x11/ports/vte/patches/0001-darwin-fdwalk-nofile-limit.patch`).
- **Source:** iOS 16.6, 2026-12-02: `sys-limits.c`, `sys-limits-results-2026-12-02.txt`.
  **Unverified:** the count of about 1,385 fonts iOS exposes to fontconfig.
- **In code:** test the theory with `ulimit -n 10240`; fix in the program's launcher with
  `ulimit -n 10240 2>/dev/null || true` (FIX_STRATEGIES 8.47, 8.72).

## Thread stacks

- **Fact:** `pthread_attr_setstacksize` rejects sizes that aren't multiples of 16 KiB (the
  page size) with EINVAL, 4 KiB and 8 KiB included. A thread's reported stack is the request
  plus 12 KiB; the default for secondary threads is 512 KiB (536576). The main thread's stack
  is 1032192 bytes (`pthread_get_stacksize_np`), about 924 KiB usable; linked with
  `-Wl,-stack_size,0x800000` it is 8 MiB, about 8108 KiB usable. `RLIMIT_STACK` reads 1032192
  either way.
- **Source:** `sys-limits.c`, `sys-limits-results-2026-12-02.txt`.
- **In code:** round requested sizes up to 16 KiB; link with `-Wl,-stack_size,<hex>` for a
  bigger main stack (Ladybird's WebContent asks for 8 MiB).

## Unnamed semaphores don't exist

- **You see:** `sem_init` returns -1 with errno 78 (ENOSYS), for `pshared` 0 and 1.
- **Fact:** the header only marks it deprecated. `sem_open`, `sem_wait`, `sem_post`,
  `sem_trywait` work, and so does `dispatch_semaphore`.
- **Source:** `libc-symbols.c`, `libc-symbols-results-2026-12-02.txt`; `sys-limits.c`.
- **In code:** use named semaphores, a mutex and condition variable, or `dispatch_semaphore`.

## A pty master rejects window sizes until the slave is open

- **You see:** `ioctl(master, TIOCSWINSZ)` fails with ENOTTY (25) after
  `posix_openpt`/`grantpt`/`unlockpt`, while the slave isn't open yet.
- **Source:** `sys-limits.c` (pty mode), `sys-limits-results-2026-12-02.txt`.
- **In code:** open the slave (`ptsname`, `open`) before setting the size.

## Address space

About 7 GiB in one reservation without an entitlement: see `jit-memory.md`.
