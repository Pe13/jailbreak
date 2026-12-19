# Filesystem and users

**Short version:** everything we install lives under `/var/jb`, and the system outside it is
read-only to us (never write there). Build socket paths from `/var/jb/...`, never from its
resolved target, which is too long. There is no `/bin/sh`, and any `#!` script started by code
that doesn't link libiosexec fails. Sessions run as `mobile`, not root, and `/var/jb/tmp` is
sticky. Test binaries go in `/var/jb/var/mobile/tmp`: binaries are killed in `/var/jb/tmp`.

## Rootless: the prefix is `/var/jb`

- **Fact:** Dopamine is rootless: Procursus installs into `/var/jb` (`/var/jb/usr/bin`,
  `/var/jb/usr/lib`, `/var/jb/etc`, ...). `/` is a read-only APFS snapshot. Paths that Linux
  code hard-codes (`/usr/bin/<tool>`, `/etc/<file>`, `/bin/sh`) don't exist, or are Apple's.
- **Source:** `sys-fs.c`, `sys-fs-results-2026-12-02.txt` (iOS 16.6).
- **In code:** take paths from the build's prefix (`$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)`), never
  from the host; pass runtime tool paths to configure explicitly (FIX_STRATEGIES 8.23).

## The resolved prefix is too long for a socket path

- **You see:** `bind`/`connect` on a Unix socket fails (path too long) when the path was built
  from the resolved prefix, e.g. from `ROOT_PATH` in libroot's `rootless.h`.
- **Fact:** `/var/jb` is a symlink to
  `/private/preboot/<96-hex boot-manifest hash>/dopamine-<6 random characters>/procursus`:
  139 characters on the owner's iPad (2026-12-02), well over `sun_path`'s 104 bytes. The hash
  and the random part come from the install, so **the length can vary** between installs and
  Dopamine versions (an earlier note here said 150); don't assume a value.
- **Source:** `readlink /var/jb` and `sys-fs.c`, `sys-fs-results-2026-12-02.txt`.
  **Unverified:** that `ROOT_PATH` returns the resolved path (libroot's header wasn't read).
- **In code:** bind sockets under `/var/jb/...` (those fit); Xios uses a build-time prefix
  instead of `ROOT_PATH`.

## There is no `/bin/sh`

- **You see:** a program that starts a script fails although the script runs from a shell:
  `posix_spawn failed: No such file or directory` (ENOENT) or `Operation not permitted`
  (EPERM), or a child exiting 127. Seen with `ioscd` starting `.desktop` targets that are
  scripts, and with clang running a linker wrapper script.
- **Fact:** without libiosexec, the kernel gives **ENOENT** for a script whose interpreter
  doesn't exist (`#!/bin/sh`, `#!/usr/bin/env sh`) and **EPERM for any script whose
  interpreter does exist**, under `/var/jb` (`sh`, `dash`, `env`, `true`) or Apple's
  (`#!/bin/df`). A file with no `#!` gives ENOEXEC. `system()` returns 127. Linking
  libiosexec (its `ie_*` versions of `posix_spawn`, `execve`, `system`) makes the
  `/var/jb`-prefix, `/bin/sh` and `/usr/bin/env` cases run; an interpreter under an Apple path
  (`/bin/df`) is redirected into the prefix and then gives ENOENT. Linking `-liosexec`
  without `-Wl,-rpath,/var/jb/usr/lib` aborts at launch (`linking-and-dyld.md`).
- **Source:** iOS 16.6, 2026-12-02: `sys-spawn.c`, `sys-spawn-results-2026-12-02.txt`.
  **Unverified:** the name of libiosexec's redirect setting (`SHEBANG_REDIRECT_PATH`).
- **`popen()` hides the failure:** it returns a stream, not NULL, with `errno` 0. Reading gives
  end of file, a short write succeeds, and only `pclose()` tells, with exit status 127. A program
  that ignores `pclose()` sees a command with no output. The shell's path is compiled into libSystem, so naming
  the jailbreak's shell in the command doesn't help, and neither does running as root.
  libiosexec wraps `system()` but not `popen()`, nor a program's own
  `posix_spawn("/bin/sh")` or `execl("/bin/sh", ...)`: those give ENOENT.
  Source: iOS 16.6, 2026-12-18: `popen.c`, `popen-results-2026-12-18.txt`. Online: Apple Libc
  `popen.c` (apple-oss-distributions, `main`: the spawn of `_PATH_BSHELL` returns NULL only for
  ENOMEM and EAGAIN; `pclose` makes up the 127).
- **In code:** start children through libiosexec's exec entry points if the caller is ours
  (`x11/apps/iosc-desktop/src/xios-iosexec.h`); make the helper a compiled program if the
  caller is someone else's (`swift-toolchain` patch 0001) (FIX_STRATEGIES 8.76). Testing
  from an interactive shell hides the failure, since the shell links libiosexec. For `popen()`
  and a built-in `/bin/sh`, use `xios-popen.h` and `xios-shell.h` (FIX_STRATEGIES 8.80).

## `/var/jb/tmp` is sticky and shared by root and `mobile`

- **You see:** a session that works as root fails as `mobile` with a permission error on a
  leftover file, or a helper that exits at once.
- **Fact:** `/var/jb/tmp` is a symlink to `/private/var/tmp`, mode `drwxrwxrwt`: anyone can
  create files, but only the file's owner (or root) can delete, rename or replace them. As
  `mobile`, opening a root-owned file with `O_TRUNC`, unlinking it, renaming it or renaming
  over it all give EACCES.
- **Source:** `sys-fs.c` (sticky mode, reproduced in a sticky directory of its own),
  `sys-fs-results-2026-12-02.txt`. **Unverified:** that dbus-daemon admits only its own uid,
  so a root bus can't serve `mobile`'s apps (observed during session work; no probe).
- **In code:** drop privileges once (`xios-user-shell`), and have the root launcher remove or
  chown what `mobile` must recreate (FIX_STRATEGIES 8.59).

## Per-user state: root and `mobile` each have their own

- **Fact:** apps keep config, caches and databases under `$HOME`, so a run as root and a run
  as `mobile` (`/var/mobile`) don't share state. A failed first run can leave state the app
  trusts from then on (Krita's `resourcecache.sqlite`; observed, FIX_STRATEGIES 8.50).
- **In code:** retest with fresh state before concluding a fix failed; move the old state
  aside, don't delete it.

## iOS's cache cleaner doesn't know `/var/jb`

- **You see:** `.cache` and `Library/Caches` under `/var/jb/var/mobile` only grow, and the cache
  of an uninstalled program stays (3.9 GB on the owner's iPad, 2.3 GB of it from a removed
  browser).
- **Fact:** iOS empties an app's `Library/Caches` when space is low and the app isn't running
  (Apple's documentation, below). CacheDelete does it: the `deleted` daemon and the services
  listed in `/System/Library/CacheDelete`. None of those lists, and none of the five cleaner
  programs read by the probe, names `/var/jb` or its volume; the app-cache service names
  `/private/var/mobile/Containers/Data`. The prefix is on the Preboot volume, which shares its
  free space with `/private/var`, so our caches use up the space iOS is trying to free.
- **Source:** iOS 16.6, 2026-12-17: `cache-delete-paths.sh`,
  `cache-delete-paths-results-2026-12-17.txt`. This is read from the programs' built-in paths.
  **Unverified:** that a real purge leaves `/var/jb` alone (none was forced, since it would
  empty the iOS apps' caches), and the code in the dyld shared cache or in other daemons'
  plugins. A low-space purge with a marker file in our caches would check both.
  Apple: [File System Programming Guide](https://developer.apple.com/library/archive/documentation/FileManagement/Conceptual/FileSystemProgrammingGuide/FileSystemOverview/FileSystemOverview.html),
  [Reducing your app's disk usage](https://developer.apple.com/documentation/xcode/reducing-your-app-s-disk-usage).
- **In code:** `xios-cache-cleaner` (a dependency of `xios-core`) does this for the prefix: hourly,
  below 5 GB free. Put anything that can be rebuilt in `$XDG_CACHE_HOME` or `Library/Caches`, and
  nothing else: those folders get emptied.

## Binaries run from `/var/jb/tmp` are killed

- **You see:** a test binary dies at launch (SIGKILL, exit status 137, no output) when run
  from `/var/jb/tmp` (`/private/var/tmp`), as `mobile` or root.
- **Fact:** any `ldid`-signed binary, even one with no entitlements, dies there; the same
  binaries run from `/var/jb/var/mobile/tmp`. (This page used to say only GPU-entitled
  binaries.) **Unverified:** why; a likely reason is that the path isn't under the Dopamine
  prefix, so the binary isn't treated as a platform binary (check the kernel/AMFI log).
- **Source:** iOS 16.6, 2026-12-02: `sys-fs.c`, `sys-fs-results-2026-12-02.txt`.
- **In code:** put test binaries in `/var/jb/var/mobile/tmp` and delete them afterwards
  (guide section 9).

## File watching: kqueue has no open, close or read events

- **You see:** code ported from Linux waits for `IN_CLOSE_WRITE` (or `IN_OPEN`, `IN_ACCESS`,
  `IN_CLOSE_NOWRITE`) and never reacts, although the file changes. Seen with Noctalia's config
  reload on libinotify-kqueue.
- **Fact:** XNU's `EVFILT_VNODE` reports only `NOTE_DELETE`, `NOTE_WRITE`, `NOTE_EXTEND`,
  `NOTE_ATTRIB`, `NOTE_LINK`, `NOTE_RENAME`, `NOTE_REVOKE`, `NOTE_FUNLOCK` (and the lease
  notes). There is no `NOTE_OPEN`, `NOTE_CLOSE`, `NOTE_CLOSE_WRITE` or `NOTE_READ`; FreeBSD's
  kqueue has them, which is why libraries written for the BSDs can offer close events there and
  not here. On the iPad a write gives `NOTE_WRITE|NOTE_EXTEND`, open, read and close give
  nothing, chmod and truncate give `NOTE_ATTRIB`, and a watched directory gets `NOTE_WRITE` for
  a create, delete or rename inside it, without `NOTE_EXTEND` for a rename in or out. So
  inotify on kqueue (libinotify-kqueue) never delivers `IN_OPEN`, `IN_CLOSE_WRITE`,
  `IN_CLOSE_NOWRITE` or `IN_ACCESS`. Root and entitlements don't change it: it is the kernel's
  event set.
- **Source:** iOS 16.6, 2026-12-09: `probes-ios-platform/inotify-kqueue.c`,
  `inotify-kqueue-results-2026-12-09.txt`, and libinotify-kqueue's own suite on the iPad
  (`libinotify-kqueue-tests-results-2026-12-09.txt`: 239 passed, the 20 skips are these
  events). XNU `bsd/sys/event.h` at `xnu-8796.141.3` (the iPad runs `xnu-8796.142.1`) defines
  only the vnode notes above, and `bsd/sys/vnode.h`'s `VNODE_EVENT_*` (what the VFS posts)
  matches them
  (<https://github.com/apple-oss-distributions/xnu/blob/xnu-8796.141.3/bsd/sys/event.h>,
  checked 2026-12-09). FreeBSD's flags: kqueue(2), <https://man.freebsd.org/cgi/man.cgi?query=kqueue&sektion=2>.
- **In code:** treat `IN_MODIFY` as the end of a write (Noctalia patch 0005 reports it as
  `IN_CLOSE_WRITE`) and debounce, since every `write(2)` gives one; or watch for the rename of
  an atomic save. Don't wait for open or close events.

## No `/dev/fd`, no `/dev/stdin`, no `/proc`

- **You see:** a child process that was handed `/proc/self/fd/3` or `/dev/fd/3` (the Linux way
  to give a helper an already-open file by name) fails to open it: `No such file or directory`,
  or the helper exits non-zero. Seen with Luciole's thumbnail, metadata, highlight and 7z
  helpers.
- **Fact:** iOS has no `fdesc` filesystem: `/dev/fd` and `/dev/stdin` don't exist, and there is
  no `/proc` (`platform-basics.md`). Being root doesn't change it; the release kernels don't
  provide it. The parent can still name an open descriptor with `fcntl(fd, F_GETPATH)` (the
  path it has now; a rename in between makes the child miss it), but an unlinked file, a pipe
  or a POSIX shm object has no path.
- **Source:** iOS 16.6, 2026-12-09: `probes-ios-platform/darwin-fd-handles.c`,
  `darwin-fd-handles-results-2026-12-09.txt` (a spawned `cat /dev/fd/3` exits 1), and
  `ls -ld /dev/fd /dev/stdin /proc` as root: all three missing. Online: Synacktiv's Hexacon 2023
  talk on an XNU `/dev/fd` bug says shipping iOS kernels don't include it (it appeared only in
  some accidentally released iOS 15 development kernels),
  <https://synacktiv.com/sites/default/files/2024-11/finding_and_exploiting_an_old_xnu_logic_bug.pdf>
  (checked 2026-12-09).
- **In code:** give the child a real path (`F_GETPATH` of the parent's descriptor, or a private
  named temporary file for data that only exists in memory), or its stdin/stdout. A program
  re-running itself needs `_NSGetExecutablePath` instead of `/proc/self/exe`. Luciole patch 0003
  (`childProcPaths()`, the highlighter's named input) does both.

## File times have nanoseconds, in `st_mtimespec`; GLib before 2.87 drops them

- **You see:** GLib reports every file time with 0 ns (`time::modified-nsec` 0, etags like
  `1796854976:0:0`), so code that compares its own `stat()` times with GLib's thinks the file
  changed: Luciole's folder totals said "Partial result" and "A selected item changed".
- **Fact:** APFS keeps nanosecond times and Darwin's `struct stat` returns them in
  `st_mtimespec`/`st_atimespec`/`st_ctimespec`/`st_birthtimespec`; the iOS 16 SDK's
  `<sys/stat.h>` has no `st_mtim` at all (`st_mtime` is a macro for `st_mtimespec.tv_sec`). GLib up to 2.86 looks only for `st_mtim.tv_nsec` or
  `st_mtimensec`, so on Darwin it fills in 0. Fixed upstream in GLib 2.87.0 (commit 9222f717);
  our GLib 2.78.0+ios3 carries the backport.
- **Source:** iPad, 2026-12-09: GLib's etag against Luciole's `stat` for the same folder
  (niri-noctalia.md Session 8). Online: GLib commit 9222f717,
  <https://gitlab.gnome.org/GNOME/glib/-/commit/9222f717> (checked 2026-12-09).
- **In code:** read `st_mtimespec.tv_nsec` on Darwin; in a port, check which field the project's
  configure test looks for (`st_mtim.tv_nsec`, `st_mtimensec`, `st_mtimespec.tv_nsec`).

## No `O_PATH`: pinning an item without reading it

- **You see:** `use of undeclared identifier 'O_PATH'`.
- **Fact:** Darwin has no `O_PATH` (a descriptor that pins a file, directory or symlink without
  opening it for I/O). The nearest stand-ins and how they behave on the iPad:
  - `O_RDONLY|O_SYMLINK` pins an item, and a symlink itself rather than its target; `read()` on
    such a symlink handle fails `EPERM`. `F_GETPATH` and `fchmod` work on it.
  - `O_SYMLINK|O_NOFOLLOW` on a symlink fails `ELOOP` (`O_NOFOLLOW` refuses any symlink target).
  - `O_EVTONLY` opens without blocking an unmount, but a directory opened that way can't be used
    as the `*at()` base to create inside it, nor to open `..` (`EACCES`).
  - An item without read permission can't be pinned at all (`EACCES`), where Linux `O_PATH`
    needs no permission on the item.
- **Source:** iOS 16.6, 2026-12-09: `probes-ios-platform/darwin-fd-handles.c`,
  `darwin-fd-handles-results-2026-12-09.txt`. Online (checked 2026-12-09): XNU
  `bsd/sys/fcntl.h` at `xnu-8796.141.3` defines `O_EVTONLY`, `O_SYMLINK` ("allow open of a
  symlink") and `O_NOFOLLOW_ANY` and no `O_PATH`
  (<https://github.com/apple-oss-distributions/xnu/blob/xnu-8796.141.3/bsd/sys/fcntl.h>);
  Apple's open(2) documents `O_SYMLINK` opening the link itself and `ELOOP` for `O_NOFOLLOW` on
  a symlink, and doesn't mention `O_PATH`
  (<https://keith.github.io/xcode-man-pages/open.2.html>, a copy of the Xcode man page).
- **In code:** `O_RDONLY|O_SYMLINK` for items and `O_RDONLY` for directories (Luciole patch
  0003, `LUCIOLE_O_PATH_NOFOLLOW` / `LUCIOLE_O_PATH_DIR`), and expect `EACCES` on unreadable
  items.
