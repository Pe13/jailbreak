# libxios-compat: what ports implement themselves (2026-12-21)

A read-only survey of the added lines of every patch under `x11/ports/` and of recipe-generated C
under `x11/linux-build/`, made when xios-compat became a library (libxios-compat1 2.0.0, owner
2026-12-21). Line numbers are approximate. "Covered" means libxios-compat already has it.

## Migration (2026-12-22, owner: one batch)

libxios-compat 2.1.0 added strchrnul, memrchr, explicit_bzero, getrandom, ppoll and the endian.h
and byteswap.h macros. Every port below now takes its copy from the library (`nm -u` shows
`_xios_*`, the deb depends on libxios-compat1):

| Port | Taken from libxios-compat | Kept local |
|---|---|---|
| foot 1.27.0+ios8 | pipe2, reallocarray, timers struct, socket, semaphore, threads/uchar | SIGRTMAX, SO_DOMAIN |
| fcft 3.3.3+ios2 | threads (fixes mtx_recursive, thrd_error) | |
| tofi +ios3 | pipe2, threads (fixes mtx_recursive) | |
| basu 0.2.1+ios4 | socket flags, accept4, strchrnul, memrchr, endian, ppoll | MSG_CMSG_CLOEXEC 0, mempcpy |
| wayland 1.24.0+ios3 | timers struct, ppoll | `SOCK_CLOEXEC 0`: `wl_socket = socket` is a function pointer the macro can't reach |
| swayimg 5.4+ios6 | timers struct, pipe2 | |
| waybar 0.15.0+ios4 | pipe2, wordexp (config paths expand `$VAR` and `~` again, not glob) | |
| luciole 1.1.0+ios5 | explicit_bzero, getrandom | statx, xattr, syncfs, fdatasync, copy_file_range... |
| gnome-terminal 3.52.4+ios3 | strchrnul | |
| networkmanager (libnm0) 1.58.1+ios3 | endian, strchrnul, ppoll | CLOCK_BOOTTIME, SOCK_CLOEXEC 0 (daemon-only) |
| sdl2 2.32.10+ios7, sdl3 3.2.30+ios5 | pipe2 | |
| mpv 0.36.0+ios9 | pipe2 (`build_info/mpv-compat.h` no longer used) | |
| kwin 6.7.5+ios22 | pipe2, socketpair, accept4 (`socket` macro undefined: QSocketNotifier::socket) | |
| xdg-desktop-portal-kde 6.7.5+ios3 | pipe2 | |
| firefox 162.0.1+ios4 | socket flags, accept4 in wayland-proxy | MSG_CMSG_CLOEXEC 0 |

Not migrated: apt (security-critical Procursus takeover; its compile.diff copies of strchrnul,
memrchr and portable-endian stay until apt's next planned rebuild), pipewire (its endian block is
in a public SPA header, which must not depend on xios-compat), alacritty (Rust), and the call-site
pipe+fcntl edits in plasma-mobile, kwayland and gen-kf6-recipes.py, which are correct.
`recipes/xios-semaphore.h` was removed (no user left). `build_info/mpv-compat.h` is unused now;
it sits in `build_info/`, which only the owner cleans.

## Copies of what libxios-compat already has

Each port keeps its own copy until it is switched to the compat header and rebuilt.

- **pipe2, 12 copies:** foot 0005, `build_info/mpv-compat.h`, tofi 0001, sdl2 and sdl3 0003,
  `recipes/kwin-ios-fixes.sh` ~1079, `recipes/xdg-desktop-portal-kde-ios-fixes.sh` ~104, swayimg
  0004, waybar 0002, plasma-mobile 0001 (plus sed edits in plasma-workspace-ios-fixes.sh,
  kwayland.mk, gen-kf6-recipes.py), alacritty 0002 (Rust). kwin and swayimg ignore O_NONBLOCK;
  only tofi rejects unknown flags; several ignore fcntl errors.
- **SOCK_CLOEXEC, SOCK_NONBLOCK, accept4, 8 copies:** foot 0004/0005, firefox 0005, kwin-ios-fixes.sh,
  basu 0002, pipewire 0001, wayland 0001, networkmanager 0001, gir-build-mutter-ondevice.sh. basu,
  pipewire, wayland and NM define the flags as 0: descriptors stay inheritable.
- **C11 threads and uchar, 8 copies:** foot 0003, tofi 0004, fcft 0002, heredocs in
  build-wayland-apps.sh, build-wayland-extra-apps.sh, build-wayland-utils.sh. Bugs in installed
  ports: foot, tofi and fcft ignore `mtx_recursive` (a plain mutex instead); foot and tofi cast
  `int (*)(void *)` to a pthread start routine; fcft's `thrd_error` is 1 (glibc: 2).
- **Unnamed semaphores:** `recipes/xios-semaphore.h`, an older 4-function copy foot.mk still uses.
- **struct itimerspec:** foot 0005, wayland 0001, swayimg 0001.
- **memfd_create:** pipewire uses the compat header; luciole and alacritty use an unlinked file
  instead where the shm-based one can't be resized or read.

## Not in libxios-compat

- **strchrnul, 4 copies:** basu 0002, gnome-terminal 0001, networkmanager (libSystem has it only
  from iOS 18.4), apt compile.diff (musl-derived).
- **memrchr, 2:** basu 0002, apt compile.diff (OpenBSD).
- **ppoll, 3:** wayland 0002, networkmanager, basu 0002 (call site). All drop the signal mask; NM's
  can overflow its millisecond int.
- **endian.h and byteswap.h macros, 8+:** fcft 0002, pipewire, build-wayland-apps.sh (installs a
  byteswap.h into build_base), basu, networkmanager, apt (portable-endian). Header-only by nature.
- **pthread_setname_np(thread, name), 4:** foot 0002 and fuzzel 0001 rename it to Apple's one-argument
  form, which names the calling thread (wrong from another thread); pipewire renames inside a
  trampoline (right); openttd at the call site.
- **getrandom:** luciole 0003 (getentropy in 256-byte chunks).
- **statx, st_atim/st_mtim/st_ctim:** luciole (statx on fstatat); the field macros in luciole, dunst,
  apt, noctalia.
- **Linux xattr arity:** luciole (C++ overloads), vim 0001 (macros).
- **MSG_CMSG_CLOEXEC:** 0 in basu, firefox, pipewire, with fcntl on received descriptors.
- **eventfd:** pipewire 0001 (FIFO emulation that crosses processes); others use epoll-shim.
- **Single copies:** explicit_bzero, fdatasync (exists in libSystem, undeclared), sync_file_range,
  syncfs, sigtimedwait (zero timeout only), copy_file_range (ENOSYS) in luciole; getservbyport_r in
  apt; mempcpy in basu; sincos in gtk+3; gettid in wireplumber (call site); SO_PEERCRED stand-ins in
  basu, wayland, pipewire; SIGRTMAX, SO_DOMAIN in foot; CLOCK_BOOTTIME in networkmanager.

## Stubs for what iOS can't do (not candidates)

luciole's mntent and prctl, NetworkManager's libudev, the udev/gudev/gsound/pwquality stub
libraries, sd_* login stubs (libgdm, accountsservice, gnome-session), bluezqt rfkill.

## Not libc

C++ library gaps (luciole's atomic shared_ptr and move_only_function, libcxx-experimental tzdb,
xios-pmr-shim) and compiler-rt (`__muloti4` in webkitgtk).
