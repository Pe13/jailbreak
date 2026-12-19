# Platform basics

Small facts that break ports in surprising ways. Most came from the guide's old "iOS traps"
list (moved here 2026-12-01) and were measured on 2026-12-02.

**Short version:** raise the open-file limit in launchers of programs that hold many files;
don't expect udev, DRM, `/proc` or systemd; thread stacks are multiples of 16 KiB and the main
thread gets about 924 KiB unless the binary asks for more; no unnamed semaphores; memory caps
through `RLIMIT_DATA`/`RLIMIT_AS` fail with `EINVAL`; replace a signed binary (`rm` then copy)
rather than overwrite it, or its next exec is killed while an old copy runs. Apple target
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

## `RLIMIT_DATA` and `RLIMIT_AS` can't be set below what is already mapped (about 425 GiB)

- **You see:** `setrlimit(RLIMIT_DATA, ...)` or `ulimit -d` fails with `EINVAL` (`Invalid
  argument`) for any ordinary cap (768 MiB, 8 GiB), as root too. A helper that caps its memory
  that way before `exec` dies in that step: Luciole's thumbnailers exited 1 from `childSetup`.
- **Fact:** XNU's `dosetrlimit` asks the VM map to take the new limit
  (`vm_map_set_data_limit`, `vm_map_set_size_limit` for `RLIMIT_AS`) and returns `EINVAL` when the
  map is already larger than it. An iOS process's map is huge before it does anything: the
  probe reports a virtual size of 434,846 MiB (about 425 GiB) with 3 MiB resident, so every
  realistic cap is "below current usage". Caps of 1 TiB and 64 TiB are accepted, and so is
  `RLIM_INFINITY`. On Darwin `RLIMIT_RSS` is an alias of `RLIMIT_AS` (`<sys/resource.h>`), so it
  behaves the same. Root changes nothing: privilege is checked only for raising the hard
  limit. (`RLIMIT_STACK` is separate: the main thread's 1008 KiB, and only root may raise its
  hard limit.)
- **Source:** iOS 16.6 (xnu-8796.142.1), 2026-12-10, as mobile and as root:
  `probes-ios-platform/rlimit-data.c`, `rlimit-data-results-2026-12-10.txt`. Online: XNU
  `bsd/kern/kern_resource.c` at xnu-8796.141.3, `dosetrlimit`, the `RLIMIT_DATA` and
  `RLIMIT_AS` cases ("The limit specified cannot be lowered because current usage is already
  higher than the limit"), no platform guard there,
  <https://github.com/apple-oss-distributions/xnu/blob/xnu-8796.141.3/bsd/kern/kern_resource.c>
  (checked 2026-12-10). The code of `vm_map_set_data_limit` itself was not read; the
  virtual-size reading is what ties the two together.
- **In code:** don't cap a helper's memory with `RLIMIT_DATA`/`RLIMIT_AS` on Darwin (Luciole
  patch 0003 skips it; the helper then runs uncapped), or treat `EINVAL` from it as "not
  supported" rather than fatal. iOS's own memory limit is jetsam, per process, not rlimits.

## Default applications need `mimeinfo.cache`

- **You see:** "Open" on a file does nothing or says no application handles it, though a
  `.desktop` file with the right `MimeType=` is installed; `gio mime text/plain` prints no
  default; Luciole logged `GIO completion (handler lookup failed)`.
- **Fact:** GLib's `GDesktopAppInfo` maps a MIME type to applications only through
  `share/applications/mimeinfo.cache` and the `mimeapps.list` files, never by reading each
  `.desktop` file's `MimeType=`. The cache is written by `update-desktop-database`
  (desktop-file-utils), which Linux distributions run from a package trigger; on the iPad
  nothing wrote it until desktop-file-utils was packaged (2026-12-09), and postinsts that
  call it `if command -v` skipped it silently. A desktop-specific list
  (`$XDG_CONFIG_DIRS/niri-mimeapps.list`, read only while `XDG_CURRENT_DESKTOP` is niri) may set
  `[Default Applications]` but not `[Added Associations]`: GLib warns and ignores that group.
- **Source:** iPad, 2026-12-09/10: `gio mime` before and after desktop-file-utils 0.29+ios1, and
  with a test `niri-mimeapps.list` (niri-noctalia.md Sessions 8 and 9). Online: GLib
  `gio/gdesktopappinfo.c` (`desktop_file_dir_unindexed_read_mimeapps_lists`: "the
  mimeinfo.cache, which is just a cached copy of what we would find in the MimeTypes= lines of
  all of the desktop files"; the lookup reads only that table),
  <https://github.com/GNOME/glib/blob/main/gio/gdesktopappinfo.c>; the freedesktop.org MIME
  Applications spec, "Added Associations ... may only appear in the non-desktop-specific
  files", <https://specifications.freedesktop.org/mime-apps/latest/associations.html>
  (both checked 2026-12-10). Not iOS-specific: it is what a Linux system without
  desktop-file-utils does too.
- **In code:** packages with `.desktop` files need nothing; the `desktop-file-utils` file
  trigger on `share/applications` rebuilds the cache, and `xios-desktop-defaults` depends on it
  (1.1.20). Set per-desktop defaults in `<desktop>-mimeapps.list`, associations only in a plain
  `mimeapps.list`.

## A signed binary overwritten in place is killed at exec while its old copy still runs

- **You see:** `Killed: 9` (exit 137, SIGKILL) the moment you run a program you just updated
  with `scp` or `cp` onto the existing file. Running it again after the old process has exited
  works. Seen with `xios-nm-bridge` (session 10), whose previous copy was still running.
- **Fact:** writing new bytes into the existing file (same inode: `scp`, `cp`, `cat >`, any
  `open(O_TRUNC)` and write) while a process is still executing the old contents makes a new
  `exec` of that path fail with SIGKILL; the running process is not disturbed. Once no process
  runs the file, an exec of the overwritten file worked in every case measured (different
  sizes, with and without entitlements, overwritten before or after an earlier run). Deleting
  the file first and copying the new one (a new inode) always worked, also while the old one
  still ran. Apple documents the mechanism for macOS: the kernel caches information about a
  file's code signature and does not flush it when the contents change, so an in-place update
  can fail with "Code Signature Invalid"; a new file gets its own cache entry. On iOS 16.6 the
  stale entry only showed while the old executable was in use. **Unverified:** whether a
  dylib still mapped by a running process (rather than an executable) behaves the same.
- **Source:** iOS 16.6 (xnu-8796.142.1), 2026-12-10, as mobile:
  `probes-ios-platform/inplace-overwrite.sh`, `inplace-overwrite-results-2026-12-10.txt` (case 6
  killed, cases 1-5, 7 and 8 ran). Online: Apple, "Updating Mac Software" ("macOS caches
  information about the code's signature in the kernel. It doesn't flush that cache when you
  modify the file's contents"; write a temporary file and `rename` it over the old one),
  <https://developer.apple.com/documentation/security/updating-mac-software>; Apple Developer
  Forums, "executable is killed after codesign" (Quinn: "the kernel caches code signing info
  from the original file and doesn't flush that cache when you rewrite it ... using `mv` not
  `cp`"), <https://developer.apple.com/forums/thread/130313>; Go issue 54132, `gomote put`
  overwrite of a binary causes immediate SIGKILL on darwin, <https://golang.org/issue/54132>
  (all checked 2026-12-10). Being root or jailbroken changes nothing here: the cache is the
  kernel's.
- **In code and in tests:** replace signed files, never rewrite them: `rm` then copy, or write
  a temporary file and `rename(2)` it into place (`install`, `ditto` and `dpkg` do this). Kill
  the old process first when you update a daemon by hand.
