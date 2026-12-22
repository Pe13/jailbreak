# niri + Noctalia desktop (ROADMAP R29)

Status: **in construction** (started 2026-12-08). A third desktop next to KDE and GNOME: the niri
compositor (Rust, Smithay) with the Noctalia shell.
Session 2 (2026-12-08): niri runs nested in iosc on the iPad with GL and shm clients.
Session 3 (2026-12-08/09): niri 26.04+ios3 (keyboard incl. modifiers, opaque window, XDG config,
socket cleanup) installed and tested. PipeWire 1.6.12+ios3 with `module-xios` built, installed and
tested silently on the iPad (2026-12-09). Later the same day: WirePlumber 0.5.20+ios2,
pipewire-pulse (private socket) and the iPad volume bridge in module-xios (PipeWire 1.6.12+ios6),
all tested silently, then on the real speaker with the volume link end to end.
Session 4 (2026-12-09): libinotify-kqueue 20240724+ios1 (suite passes on the iPad), Noctalia
5.6.0+ios2 (bar, wallpaper, audio widget on PipeWire, on the iPad), Xios app 0.2.2+ios30
(desktop volume only from the open desktop), PipeWire 1.6.12+ios7, and the `niri` preset in
xios-session 1.0.86-42: `xios-session --slot t4 niri` comes up and stops cleanly; KDE and
GNOME re-tested unchanged. See "Session 4".
Session 5 (2026-12-09): the Xios app's New Desktop list now comes from `xios-session presets
--all` (no list in the app, no fallback), so niri shows up; uninstalled desktops get an Install
button that opens Sileo. New meta package `xios-niri`. See "Session 5".
Session 6 (2026-12-09): niri 26.04+ios5 redraws on client commits (no more frozen clock), uses
Super (Cmd) as Mod, ships an Xios default config, and no longer crashes on a stale kqueue fd;
Noctalia's power menu and niri's quit end the desktop like KDE's; PipeWire 1.6.12+ios8 starts the
sink at the iPad volume without the 3 s window. Designs for Wi-Fi/Bluetooth and Noctalia's
default apps (Luciole). See "Session 6".
Session 7 (2026-12-09): the Xios app sends the iPad volume when a desktop's link connects
(0.2.2+ios32), sysintd drops its own volume echo (stubs +ios10), the Wi-Fi/Bluetooth probe
(everything needed works as mobile with two entitlements), and Luciole 1.1.0+ios1 (browse, rename
and trash work; copy does not yet). See "Session 7".
Session 8 (2026-12-09/10): Luciole 1.1.0+ios2 works (copy/paste, folder trees, APFS clones, folder
totals, Open, thumbnails, previews, 7z, drag and drop); the shared fixes landed in GLib
2.78.0+ios3 (sub-second file times) and a new desktop-file-utils 0.29+ios1 (mimeinfo.cache);
xios-session 1.0.86-46 keeps the shared volume link on KDE (answer 25); xios-niri 0.1.3
recommends luciole (29); three wiki facts added (27). See "Session 8".
Session 9 (2026-12-10): niri 26.04+ios6 gives the iPad output scale 2 by default (Noctalia's text
was half size) and draws the focus ring around windows, not behind them (the light-blue fill
behind translucent Luciole and foot); xios-desktop-defaults 1.1.20 depends on desktop-file-utils
and ships niri's default applications (swayimg, micro, Firefox for PDF); the Wi-Fi join/forget
probe ran on the owner's hotspot; two new probes and five wiki facts (answer 30). See "Session 9".
Session 10 (2026-12-10): the Xios app's "Desktop Scale" (renamed) now sets KDE, GNOME (Mutter
+ios25) and niri (+ios7); Papers is niri's PDF default; xios-nm-bridge (xios-session-stubs
+ios12) gives Noctalia the iPad's real Wi-Fi through NetworkManager's API (state, scan, power
on/off tested); KDE and GNOME need NM client builds first (question 38). A Wi-Fi power test left
the iPad offline for 15 minutes; the watchdog is fixed and dry-tested. See "Session 10".
Session 11 (2026-12-10): PDF and video thumbnails for Luciole (poppler-utils, ffmpeg,
ffmpegthumbnailer). Session 12 (2026-12-10): Noctalia's system monitor works on Darwin and its
blank icons are fixed (5.6.0+ios4); GLib finds the iOS time zone without TZ (+ios4); Luciole shows
a PDF's title and author (+ios4); the app names GNOME's whole scale (+ios36); wiki fact 40; the
NetworkManager clients turned out to need a libnm port and three more KDE packages (question 43).
After the owner's answers: the three wiki facts (45), Konsole's icon in Noctalia (Breeze via
NOCTALIA_ICON_THEME, Noctalia +ios6, xios-session -51), and libnm ported and working against
xios-nm-bridge (libnm0 1.58.1+ios1). GNOME's NM-1.0 typelib and gnome-shell, then KDE's packages,
are next. See "Session 12".
Session 13 (2026-12-10): xios-session -52 declares Breaks: noctalia (<< 5.6.0+ios6); KDE's missing
kinetic scrolling fixed in KWin (+ios20, ROADMAP R30); GNOME Quick Settings shows the iPad's Wi-Fi
(gnome-shell +ios6 with NetworkManager, NM-1.0 typelib in the new gir1.2-nm-1.0, GLib's GIR XML in
libgirepository-1.0-dev +ios2, all scanned on the iPad by `linux-build/gir-data/regen.sh`). KDE's
NetworkManager packages not started. See "Session 13".

This file is the working log for that track. It is written by the agent building it; read it before
touching any niri, Smithay, Noctalia (or Quickshell) recipe. Sources inspected for this file were
unpacked in a scratch dir; the recipes pin their own copies.

## Headline facts (2026-12-08)

- **Noctalia is no longer a Quickshell config.** Noctalia v5 (`noctalia-dev/noctalia`, v5.0 to
  v5.6.0, latest 2026-11-20) is a native C++23 program on Wayland + EGL/GLES, built with Meson, "no
  Qt or GTK dependency". The QML shell on Quickshell was v4 (`noctalia-shell`, which needed the
  `noctalia-qs` Quickshell fork, archived 2026-07). So R29 needs **no Quickshell and no Qt** for the
  shell. Plan targets v5.6.0 (owner confirmed v5, question 1).
- **niri** latest is v26.04 (2026-04-25, `niri-wm/niri`, Smithay at git rev `ff5fa7df`, MSRV 1.85).
  The release ships `niri-26.04-vendored-dependencies.tar.xz` (sha256 published in the GitHub
  release: `407c525c...beed6`), so the cargo build can run offline from a pinned tarball.
- **niri's winit backend can't be used on iOS as is.** winit 0.30 picks its platform by
  `target_os`: on `aarch64-apple-ios` it compiles the UIKit backend, not Wayland (the lock pulls
  `objc2-ui-kit`), and Smithay's `backend_winit` imports `winit::platform::wayland`. So "run niri
  nested like KWin" means writing a small **Wayland-client backend** for niri (see Backend below).
- niri hard-requires Linux backends in its `Cargo.toml` (not behind features): Smithay
  `backend_drm`, `backend_gbm`, `backend_libinput`, `backend_session_libseat`, `backend_udev`,
  plus crates `input` (libinput), `drm-ffi`, `libdisplay-info`, `smithay-drm-extras`. The tty
  backend (`src/backend/tty.rs`, 3.6k lines) and libinput device settings (`src/input/mod.rs`)
  use them. They have to be put behind a cargo feature by a port patch (plan below).

## Backend decision for niri (question 2)

Two reasonable approaches:

- **A. Nested in iosc, as a Wayland client (recommended, chosen for planning).** niri gets a new
  backend `src/backend/iosc.rs` (modelled on `winit.rs`, about 300 lines plus input translation)
  that opens an xdg_toplevel on iosc through libwayland-client, makes an EGL display with
  `eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR, wl_display)` through the iosc EGL shim, renders
  with Smithay's `GlesRenderer` into a `wl_egl_window` surface, and turns `wl_seat` events into
  Smithay input events. Same shape as KWin nested in iosc: iosc keeps the app link, input
  (keyboard, touch, pencil), clipboard bridge, slots and Xwayland. The shim's buffers are
  `iosc_iosurface` buffers, so iosc's direct-present path for a fullscreen opaque client (used by
  KWin) should apply and avoid a second composite. `IOSC_FULLSCREEN_TOPLEVELS=1` as for KDE.
- **B. Native backend, niri replaces iosc** (as Mutter's iOS backend does for GNOME): niri renders
  into IOSurfaces and talks to the Xios app over the `XiosProtocol.h` wire itself (reusing
  `xios_surface.c`, `xios_input_socket.c` through a small C crate). One composite less, but niri
  then has to own the app handshake, output queue, input socket, clipboard bridge, slots and the
  XWM, all of which iosc already does.

Common to both, and the largest piece: **niri must accept GPU clients**. Every GL client here (Qt,
GTK, SDL, Noctalia) draws through the shim, which only works when the compositor offers the
private `iosc_iosurface` global (`x11/wayland/iosc-iosurface.xml`): buffers are IOSurfaces named
by a Mach port in the client task plus a brokered MTLSharedEvent acquire fence. niri needs a
server side for it: import (task_for_pid + `mach_port_extract_right` +
`IOSurfaceLookupFromMachPort`), wrap as a GLES texture through ANGLE's
`EGL_ANGLE_iosurface_client_buffer`, wait on the fence, and hand it to Smithay as a texture
buffer. References: `x11/wayland/iosc_iosurface.c` (iosc), `x11/wayland/meta-wayland-iosurface.c`
(Mutter), `x11/linux-build/recipes/kwin-ios-gpu/` (KWin). Plan: a C helper compiled by niri's
`build.rs` (cc crate) registering the global on Smithay's `libwayland-server` display (Smithay's
`use_system_lib` gives the raw `wl_display`), plus Rust glue implementing Smithay's buffer
import. Without it, clients fall back to `wl_shm` at best (Noctalia has no software path).

## Inventory

### niri v26.04: crates with native or platform code (from `Cargo.lock`, 482 crates)

| Crate | Native lib | Here | Plan |
|---|---|---|---|
| `wayland-server`/`-backend`/`-sys` (`use_system_lib`) | libwayland-server | `wayland` 1.24 (ported) | link it |
| `wayland-egl`, `wayland-client` (for backend A) | libwayland-egl/client | yes | link (`client_system`) |
| Smithay `renderer_gl`/`backend_egl` | libEGL, GLESv2 (loaded at run time) | shim + ANGLE (`/var/jb/lib/angle`) | load the shim's `libEGL` |
| `renderer_pixman` (`pixman-sys`) | pixman | `libpixman` | link |
| `xkbcommon` | libxkbcommon | 1.7.0 | link |
| `pango`, `pangocairo`, `cairo-rs`, `glib`, `gio` (hotkey overlay, screenshot UI, exit dialog) | pango/cairo/glib | yes | link |
| `zbus`, `accesskit_unix` (feature `dbus`) | none (pure Rust D-Bus) | dbus 1.14 | keep `dbus` on: niri serves `org.gnome.Mutter.*` screen/display APIs, a11y tree |
| `pipewire`, `libspa-sys` (feature `xdp-gnome-screencast`) | libpipewire | **missing** | feature off |
| `sd-notify` (feature `systemd`) | none | | feature off (no systemd) |
| `input`, `input-sys` (libinput) | libinput | **missing** (Linux evdev) | cfg out with tty |
| `udev`, `libudev-sys` | libudev | stub only (`xios-desktop-stublibs`) | cfg out |
| `libseat`, `libseat-sys` | libseat | missing | cfg out |
| `drm`, `drm-ffi`, `gbm`, `smithay-drm-extras` | libdrm, libgbm | `libdrm`, `gbm` exist (KWin) | cfg out (no `/dev/dri`) |
| `libdisplay-info` 0.3 | libdisplay-info | 0.2.0 | cfg out (EDID only on tty) |
| `winit` 0.30 (`backend_winit`) | UIKit on iOS | n/a | off; replaced by backend A |
| `calloop`, `rustix`, `nix` | kqueue on Apple | | expect small cfg fixes |

Port patch plan (niri): add a `tty` cargo feature (default on, so upstream behaviour is kept) that
gates the tty backend, libinput settings and the Linux crates; add an `iosc` backend; build with
`--no-default-features --features dbus,iosc`. Expect further Linux-isms (`/proc`, `prctl`,
`SOCK_CLOEXEC`, `memfd`, `signalfd` via calloop) to surface at compile time.

Toolchain: host `rustc 1.97.0` has `aarch64-apple-ios` (rustup); recipes cross-build like
`librsvg.mk`/`papers.mk` (linker `aarch64-apple-ios-clang`, `-Clink-arg=` flags one by one, guide
8.6). niri needs `-Clink-arg=-rpath -Clink-arg=/var/jb/usr/lib`, and its executable must be
signed with `iosc-gpu-client-ent.xml` (it creates the EGL display) plus `task_for_pid` rights for
the `iosc_iosurface` import (check iosc's `iosc-ent.xml`).

### xwayland-satellite (for X11 apps under niri)

niri >= 25.08 starts `xwayland-satellite` on demand (if on `PATH`) to run X11 apps; v0.8.3
(2026-09-24, Rust, xcb). Needs Xwayland >= 23.1 (we have 24.1). Low priority: after niri runs.
Still not packaged (checked 2026-12-22): the niri preset has no X server at all (its iosc runs
no Xwayland), so X11 programs (ROOT's canvas, gl4es programs) can't run there, and nothing sets
`DISPLAY`. KDE and GNOME pass their Xwayland's `DISPLAY` to apps since xios-session 1.0.86-59 and
xios-session-stubs 0.2.14+ios17.

### Noctalia v5.6.0 (Meson, C++23)

Required build dependencies (`meson.build`, `lib/meson.build`; all hard `dependency()` calls):

| Dependency | In build_base | Plan |
|---|---|---|
| wayland-client/egl/scanner/protocols 1.49, egl, glesv2 | yes (shim, ANGLE) | |
| freetype2, fontconfig, cairo(+ft), pango >= 1.50, pangocairo, pangoft2, harfbuzz | yes | |
| xkbcommon, glib, gobject, gio | yes | |
| librsvg-2.0, libwebp(+demux), sndfile, libcurl, libxml-2.0, libical, libsecret-1 >= 0.20, libsodium >= 1.0.18 | yes | |
| polkit-agent-1, polkit-gobject-1 | yes (124) | |
| pam (`find_library`) | yes (`openpam`) | |
| nlohmann_json (header-only) | **built** | `nlohmann-json` 3.12.0 |
| tomlplusplus (header-only) | **built** | `tomlplusplus` 3.5.1 |
| md4c | **built** | `md4c` 0.6.0 |
| stb (`stb/stb_image_resize2.h`, `stb_image_write.h`) | **built** | `stb` (pinned commit) |
| sdbus-c++ (v2, on basu since there's no libsystemd) | **built** | `sdbus-cpp` 2.4.0 on basu |
| libqalculate (launcher calculator; gmp, mpfr) | **built** | `libqalculate` 5.13.2 |
| libjxl, libjxl_threads (needs highway, brotli, lcms2) | **built** | `highway` 1.4.0, `libjxl` 0.13.0 |
| **libpipewire-0.3, wireplumber-0.5** | missing | question 3 |
| jemalloc | optional, glibc only | `-Djemalloc=disabled` |
| Wuffs, Luau, fzy, Material Color Utilities | vendored | keep vendored (`system_libraries=false`) |

Wayland protocols it binds (compositor side must offer them for full function):
`wlr-layer-shell` (required for bar/dock/panels), xdg-shell, xdg-output, xdg-activation,
fractional-scale, viewporter, text-input-v3, cursor-shape, ext-session-lock, ext-idle-notify,
idle-inhibit, ext-workspace, ext-foreign-toplevel-list, wlr-foreign-toplevel, ext/wlr data-control
(clipboard history), wlr-screencopy / ext-image-copy-capture, wlr-gamma-control,
wlr-output-management, virtual-keyboard, ext-background-effect; compositor IPC for niri via the
`niri msg` socket. iosc already has layer-shell, foreign-toplevel, screencopy and session-lock, so
**Noctalia can be first tested on the existing iosc desktop before niri exists.**

Runtime calls (from the source): commands `git` (plugins), `niri` (IPC), `systemctl`/`loginctl`
(session actions; absent here, expect errors), `ddcutil`, `rfkill`, `upower`, `fc-list`,
`gsettings`, `sh`/`bash`, `setsid`. D-Bus: it **owns** `org.freedesktop.Notifications` and
`org.kde.StatusNotifierWatcher` (conflicts with `dunst`/`mako` in the same session); uses
`org.freedesktop.login1` (no logind here), UPower (packaged), NetworkManager and ModemManager
(absent), BlueZ (Xios has a stub, `xios-bluez-stub.m`), Secret Service (gnome-keyring packaged),
MPRIS, `org.freedesktop.FileManager1`, Accounts. Also V4L2 camera code (`src/system/v4l2_camera.cpp`,
Linux-only) and `/sys` backlight (`brightness_service.cpp`): expect compile fixes or guards.
Fonts: ships its own glyph font in `assets/`; needs fontconfig fonts for text.

### Quickshell (not needed for Noctalia v5)

Quickshell v0.3.2 (2026-10-08, C++/Qt 6, CMake). Only needed if the owner wants Noctalia v4 or
other Quickshell configs. Qt here is 6.10.3 (`qtbase`, `qtdeclarative`, `qtwayland`, `qtsvg`,
`qtshadertools` exist). Not inventoried further unless question 1 says so.

## Build order (plan)

1. Header-only and small leaves: `nlohmann-json`, `tomlplusplus`, `stb`, `md4c`.
2. `sdbus-cpp` (on basu), `libqalculate`, `highway` then `libjxl`.
3. PipeWire/WirePlumber or the Noctalia option to build without them (question 3).
4. `noctalia` (port patches for Linux-only code), test on the iosc desktop with layer-shell.
5. niri: port patch (`tty` feature, `iosc` backend, `iosc_iosurface` server), recipe with the
   vendored-deps tarball.
6. Session preset `niri` in `xios-session` (iosc + nested niri + noctalia), `xwayland-satellite`.

## Built (2026-12-08, host only, not device-tested)

All in `build_dist/iphoneos-arm64-rootless/1900/<recipe>/`, added to Procursus
`.xios_targets.txt`. Mach-O checked with cctools `otool`: install names `@rpath/...`, rpaths
`/var/jb/usr/lib` (plus `/var/jb/usr` from CMake's default), signed with `general.xml`. Nothing
consumes them yet, so there was nothing to run on the iPad.

| Recipe | Debs | Notes |
|---|---|---|
| `nlohmann-json` 3.12.0 | `nlohmann-json3-dev` | header-only, `nlohmann_json.pc` in `share/pkgconfig` |
| `tomlplusplus` 3.5.1 | `libtomlplusplus-dev` | header-only (meson `build_lib=false`) |
| `md4c` 0.6.0 | `libmd4c0`, `libmd4c-html0`, `libmd4c-dev`, `md4c-tools` | |
| `stb` git `6b5799ba` (2026-11-19) | `libstb-dev` | headers in `include/stb/` + a written `stb.pc`; upstream moved `stb_image_resize2.h` to `deprecated/` at this commit, installed from there |
| `sdbus-cpp` 2.4.0 | `libsdbus-c++2`, `libsdbus-c++-dev` | on `basu` (no sd-event support upstream for basu); patch 0001: the two wake-up eventfds become non-blocking pipes on `__APPLE__` (eventfd from epoll-shim only works with epoll-shim's own poll, and the fd goes to the caller's poll) |
| `highway` 1.4.0 | `libhwy1`, `libhwy-dev` | sha256 = upstream release digest |
| `libjxl` 0.13.0 | `libjxl0.13`, `libjxl-dev` | system Highway/Brotli/lcms2, skcms/tools/plugins off |
| `libqalculate` 5.13.2 | `libqalculate23`, `libqalculate-data`, `libqalculate-dev` | no `qalc` CLI, no NLS; ICU and libcurl on; sha256 = upstream digest |

Source hashes: upstream-published where they exist (highway, libqalculate, niri's vendored
tarball); otherwise the GitHub archive fetched 2026-12-08 is pinned in the recipe.

## Session 2 (2026-12-08): niri built and running nested in iosc

**niri 26.04+ios2 runs on the iPad nested in the KDE session's iosc** (`WAYLAND_DISPLAY=wayland-0`),
serving `wayland-1`. Seen in grim screenshots of iosc: niri's own UI (hotkey overlay, borders,
focus ring), foot (shm), `es2gears_wayland` and `gnome-calculator` (GTK4 on GL) drawing through
`iosc_iosurface`. `niri msg windows` works over IPC. Built with
`cargo build --release --target aarch64-apple-ios -p niri --no-default-features --features dbus,iosc`.

Port patches in `x11/ports/niri/patches/` (series 0001-0004; a fresh extract + series reproduces the
working tree byte for byte, checked 2026-12-08):

| Patch | What |
|---|---|
| 0001 | `target_os="macos"` -> `target_vendor="apple"` in vendored wayland-backend, calloop (0.14 and 0.13), zbus (NOSIGNAL only) |
| 0002 | `tty` and `winit` cargo features (default on, so Linux builds are unchanged); niri-config `libinput` feature; Linux crates optional |
| 0003 | Smithay: `foreign_buffers` feature (a `ForeignBufferHandler` the compositor installs; `BufferType::Foreign`; GLES import), EGL library from `SMITHAY_EGL_LIBRARY` at build time, EXTERNAL shader variant falls back to 2D (ANGLE has no `GL_OES_EGL_image_external`) |
| 0004 | niri: `iosc` feature: `src/backend/iosc.rs` (wayland-client backend, EGL through the iosc shim, input), `src/protocols/iosc_iosurface.rs` (server), IPC socket in `XDG_RUNTIME_DIR` |

Recipe `x11/linux-build/recipes/niri.mk` (vendored tarball, offline, checksums emptied for the
five patched crates, signed `iosc-gl-ent.xml` nogeneral like kwin_wayland), control and changelog
in `build_info/`. Added to Procursus `.xios_targets.txt`. The deb is ~18 MB (`/var/jb/usr/bin/niri`
+ `share/niri/default-config.kdl`).

Bugs found on the device and fixed:

1. **EGL shim (angle +xios6, rebuilt for this):** Smithay resolves every EGL entry point through
   `eglGetProcAddress`, starting with `eglGetProcAddress` itself; the shim forwarded that one to
   ANGLE, so every later lookup bypassed the shim and niri saw no Wayland platform. Fix in
   `x11/wayland/iosc_egl_shim.c`: return the shim's own `eglGetProcAddress`. Other GL clients
   (GTK, Qt) resolve through dlsym and were not affected. Installed on the iPad; KDE kept working.
2. Smithay's renderer failed at start: the EXTERNAL texture shader does not compile on ANGLE.
   Fallback in 0003.
3. Every GL window was transparent: Smithay flips a y-inverted texture by negating t, which
   relies on GL_REPEAT; the import set CLAMP_TO_EDGE and sampled the (transparent) edge row.
   Fixed in 0004. Diagnosed by instrumenting `render_texture_from_to` (texture drawn, content
   right at import), then the wrap mode.
4. IPC socket went to `/var/tmp` (outside `/var/jb`): `directories` has no runtime dir on Apple.
   Fixed in 0004 (XDG_RUNTIME_DIR first). Stray sockets from the first runs were deleted.

How it was run (as mobile, over ssh; restart-safe, KDE untouched):
`HOME=CFFIXED_USER_HOME=/var/jb/var/mobile XDG_CONFIG_HOME/DATA/CACHE/STATE under it,
XDG_RUNTIME_DIR=/var/jb/tmp/xios-kde-runtime WAYLAND_DISPLAY=wayland-0 TMPDIR=/var/jb/var/mobile/tmp
niri`. niri reads its config from `~/Library/Application Support/niri/config.kdl` (the
`directories` crate's Apple config dir), not `~/.config/niri`; worth a patch or a symlink in the
session preset.

Known niri issues from session 2, **fixed in 26.04+ios3 (session 3, 2026-12-08)** unless noted:

- **Keymap (fixed):** Smithay's sealed keymap file used `shm_open`; Darwin refuses `write(2)` on a
  shm object (ENXIO) and cannot map one `MAP_PRIVATE` (EINVAL; probe `shm-map-private`), which
  clients use for keymaps. With a first `ftruncate`+`mmap` fix foot received key events and typed
  nothing. Now an unlinked regular file behind a read-only descriptor on Apple (0003).
- **Modifiers (fixed):** iosc sends Ctrl/Alt/Super only as a `wl_keyboard.modifiers` mask; niri
  builds modifiers from key events, so Alt bindings did nothing. The backend now synthesizes the
  modifier key events (0004). Tested with `iosc-input-test --iosc`: typing (incl. Shift) into
  foot, Alt+Right moves focus, clicks focus windows. (`icli input hid` keys did not reach iosc
  at all in this test, not looked into; `iosc-input-test` writes the same input socket the app
  uses.)
- **es2gears showing the desktop (fixed, real bug):** gears clears to alpha 0 under its own opaque
  region, so Smithay wrote alpha 0 into niri's frame and iosc blended niri's window over KDE.
  niri's host surface now declares a full opaque region (0004): gears shows black, as on a tty.
- **Config path (fixed):** `$XDG_CONFIG_HOME/niri/config.kdl` (else `~/.config/niri`) on Apple;
  system config `/var/jb/etc/niri/config.kdl`. The default config niri had written to
  `~/Library/Application Support/niri/` (identical to the shipped default) was deleted.
- **Socket cleanup (fixed):** the calloop event loop is never dropped (its sources hold handles
  to it), so `ListeningSocketSource`'s Drop never ran; niri now removes the source after the loop
  ends. `niri msg action quit --skip-confirmation` leaves nothing in XDG_RUNTIME_DIR (the client
  still prints "EOF while parsing": niri exits before replying). SIGTERM still leaves both
  sockets (no handler): the session script should quit through IPC.
- Not run yet: xwayland-satellite (not built), screenshots inside niri, output resize/rotation,
  the session preset.
- The packaged 26.04+ios2 was installed from the LAN repo and re-tested (gears + calculator +
  IPC). 26.04+ios3 is built and installed from the LAN repo (2026-12-09); every ios3 fix was
  tested on the device as an unpackaged build of the same source (fresh-extract reproduction
  checked). The packaged ios3 was then run in a KDE session (2026-12-09; I restarted KDE, which
  had been stopped at 07:50): foot typing, Alt+Right, opaque gears, and a clean quit with no
  sockets left.
- `objc` warns that `XiosBrokerReply` is in both libEGL (shim) and libxios_glue; harmless so far
  (same class code), but a duplicate class is undefined behaviour. One of them should drop it.

## PipeWire: inventory (session 2, 2026-12-08; nothing written or built yet)

Sources (GitLab archives, fetched 2026-12-08, to be pinned in the recipes):
`pipewire-1.6.12.tar.gz` sha256 `73dd5d5c7e67993d33de0930df5189bd5cb8883d8e3c81ab7866b1370f029eb3`,
`wireplumber-0.5.20.tar.gz` sha256 `60382562b4968713d04d314c914db3b2f95f2151e7ca19635b4dd4eddd538cc4`.

PipeWire 1.6 already carries FreeBSD branches for most Linux calls (epoll-shim for
epoll/eventfd/timerfd/signalfd, `LOCAL_PEERCRED`, `SHM_ANON`); the Darwin port mostly extends them
to `__APPLE__`. Linux-only uses in the parts we need (core, protocol-native, pulse server,
client-node, adapter, audioconvert, support plugins):

| Use | Where | Darwin answer |
|---|---|---|
| `eventfd` (node activation, loop wakeups) **passed to other processes** | `spa/plugins/support/system.c`, client-node | see question 4: epoll-shim's eventfd is a kqueue, and a kqueue fd **cannot be sent** (`sendmsg` EINVAL, probe below) |
| `timerfd`, `signalfd` | `system.c` | epoll-shim (process-local, fine) |
| `epoll` | `system.c`, loop | epoll-shim |
| `memfd_create` + seals, `MAP_LOCKED` | `src/pipewire/mem.c` | question 5; seals off (FreeBSD branch does the same) |
| `SO_PEERCRED` | `module-protocol-native.c`, pulse `utils.c` | `LOCAL_PEERCRED` + `LOCAL_PEERPID` (FreeBSD branch) |
| `accept4`, `SOCK_CLOEXEC/NONBLOCK`, `MSG_NOSIGNAL`, `pipe2` | ~10 files | `accept`/`socket` + `fcntl`, `SO_NOSIGPIPE`; `xios-pipe2.h` exists in xios-compat |
| `<sys/prctl.h>`, `<sys/vfs.h>`, `linux/ethtool`, `O_PATH`, `getrandom` | `pipewire.c`, pulse `utils.c`, `node-driver.c`, `conf.c`, `utils.c` | `#ifdef` out / `getentropy` / `O_RDONLY` |
| RT scheduling (`module-rt`, rtkit) | `module-rt.c` | off; later: Mach thread time-constraint policy |

Meson options to turn off: `alsa`, `udev`, `v4l2`, `bluez5`, `libcamera`, `jack`, `systemd`,
`pipewire-jack`, `pipewire-v4l2`, `vulkan`, `avahi`, `roc`, `libffado`, `x11`, `selinux`,
`gstreamer`, `snap`, `examples`, `tests`, `man`, `docs`. Keep: `pipewire-pulse` (module
protocol-pulse), `spa-plugins` support/audioconvert/audiomixer/control, `dbus`, `sndfile`,
`opus`. Already in build_base: libepoll-shim, dbus-1, sndfile, opus, openssl, readline, a libudev
stub, luajit. Missing: **lua 5.4** for WirePlumber (stock Procursus `lua5.4.mk`, 5.4.2, not in
the Xios targets yet; WirePlumber needs Lua >= 5.3, LuaJIT does not qualify) and ALSA (not needed).

The xios sink/source: a PipeWire module (`module-xios`, modelled on `module-example-sink` /
`module-pipe-tunnel`: a `pw_stream` per direction, `PW_KEY_MEDIA_CLASS` Audio/Sink and
Audio/Source) using `linux-build/audio/xios_audio_client.c` for playback and the xios-mediad
mic socket for capture, as `module-xios-sink.c` / `module-xios-source.c` do for PulseAudio. One
source file shared with the Pulse modules where possible.

Probe `x11/linux-build/probes-ios-platform/eventfd-xproc.c` (results file dated 2026-12-08, iOS 16.6):
an unlinked FIFO opened `O_RDWR|O_NONBLOCK` works as a one-descriptor eventfd that crosses
processes: write 8 / read 8, `poll` and kqueue `EVFILT_READ` see it, a child given the fd over
`SCM_RIGHTS` writes and the parent's kqueue wakes; 1024 writes (8 KB) fit before `EAGAIN`.
A kqueue descriptor cannot be sent over `SCM_RIGHTS` (`EINVAL`). A second `ftruncate` on a
`shm_open` descriptor fails `EINVAL`. Wiki facts proposed for `ios-wiki/processes-and-ipc.md`
(not added: wiki edits need the owner's approval): the three findings above.

## PipeWire built and tested (session 3, 2026-12-09)

Packages (recipe `linux-build/recipes/pipewire.mk`, in `.xios_targets.txt`): `pipewire`,
`pipewire-pulse`, `libpipewire-0.3-0`, `libpipewire-0.3-dev`, `libspa-0.2-dev`,
`libspa-0.2-modules`, all **1.6.12+ios3**. Built from a fresh extract with the two patches in
`x11/ports/pipewire/patches/` (reproduction check done by the `rebuild-pipewire-package` run).
Installed on the iPad from the LAN repo: `pipewire`, `libpipewire-0.3-0`, `libspa-0.2-modules`
(not running; nothing starts it). `pipewire-pulse` is built but not installed or tested.
Supporting packages this session: `xios-compat-dev` 1.1.0-1 (`xios-socket.h`, `xios-memfd.h`,
each with its own test, owner answer 6; 270 checks pass on the iPad and glibc; `mlock` works as
`mobile`), `lua5.4` 5.4.2-2 (recipe override with `lua5.4.pc`, in the targets, for WirePlumber).

- `0001-darwin-port.patch`: FreeBSD branches extended to `__APPLE__`; eventfd = unlinked FIFO in
  `spa/plugins/support/system.c` (answer 4); memfd from xios-compat, `mlock()` for `MAP_LOCKED`,
  read-only `MAP_PRIVATE` maps become `MAP_SHARED` (answer 5); Mach-O sections for log topics and
  the pulse module table; `.dylib` module/plugin names; `%m` expanded in the logger; thread names
  through a trampoline; peer credentials via `LOCAL_PEERCRED`/`LOCAL_PEERPID`. Not built on
  Darwin: `module-rt`, the network transports (netjack2, rtp, sap, vban), spa tests. Full list in
  the patch header. The recipe force-includes `xios-timers.h`, `xios-socket.h`, `xios-pipe2.h`.
- `0002-build-module-xios.patch`: meson entry. The source is `linux-build/audio/module-xios.c`
  (copied in by the recipe with `xios_audio_protocol.h` and `media/xios_media_protocol.h`) and is
  loaded by `share/pipewire/pipewire.conf.d/50-xios.conf` (`linux-build/audio/pipewire-config/`).
  Sink `xios` (48 kHz stereo f32 to xios-audiod) and source `xios_mic` (48 kHz mono f32 from
  xios-mediad), both graph followers clocked by the driver; sockets are opened only while a node
  streams (2 s retry), so an idle desktop holds no audiod client and no microphone. The iOS
  hardware-volume bridge came in ios4-ios6 (next section).

Test, 2026-12-09, **silent** (owner rule: nothing may come out of the speakers): a private
PipeWire (own `XDG_RUNTIME_DIR` under `/var/jb/var/mobile/tmp`, own minimal config with
`audio.socket` pointing at a fake xios-audiod, a Python listener that saved the bytes; the
packaged `50-xios.conf` is not read with `-c /abs/path`). The log shows the sink connecting only to
the fake socket. `pw-play` of a 3 s 1 kHz tone into `xios`, `pw-record` of `xios:monitor_*`, and
`pw-record` of `xios_mic` for 3 s. On the host: the socket stream parsed cleanly (1 OPEN
48000/2/F32LE, 198 DATA messages), 1000.0 Hz, 3.00 s, peak 0.366 (= the file's 12000/32768); the
monitor recording 999.9 Hz, 2.96 s, same peak; the mic recording 3.16 s of real signal (rms
0.118). PulseAudio, KDE and xios-audiod were untouched. Device scratch deleted.

Found on the way (fixed): ios1 looked for modules as `.so` and could not start; ios2 packaged the
modules into `lib/` instead of `lib/pipewire-0.3/`; a config without `module-access` leaves every
client "busy" forever (hangs `pw-cli`), the shipped configs have it.

**Without a session manager nothing gets ports or links**: stream and adapter nodes stay at zero
ports until someone sets `PortConfig`. The test did it by hand
(`pw-cli s <id> PortConfig '{ direction: Input, mode: dsp, monitor: true, format: { mediaType:
audio, mediaSubtype: raw, format: F32P, rate: 48000, channels: 2, position: [ FL FR ] } }'`, then
`pw-link`). WirePlumber is what does this in a session; it is the next step.

Cosmetic: `spa.cpu` warns "Can't read cpuinfo" (no `/proc`); `spa_strerror(0)` reads "Undefined
error: 0" in debug logs.

## WirePlumber, pipewire-pulse, volume bridge (session 3, 2026-12-09)

Versions now: PipeWire **1.6.12+ios6**, WirePlumber **0.5.20+ios2** (`recipes/wireplumber.mk`,
patch `x11/ports/wireplumber/patches/0001-darwin-port.patch`: `.dylib` modules, `gettid` from
`pthread_threadid_np`, a `g_variant_builder_init_static` fallback because the host's
gdbus-codegen emits it unconditionally and the target GLib is 2.78; system lua5.4; systemd,
elogind, introspection, docs and tests off). WirePlumber ships `wireplumber.conf.d/50-xios.conf`
(`linux-build/audio/wireplumber-config/`) that turns the ALSA, BlueZ, V4L2 and libcamera monitors
off. Installed on the iPad from the LAN repo: `pipewire`, `pipewire-pulse`, `libpipewire-0.3-0`,
`libspa-0.2-modules` (ios6), `wireplumber`, `libwireplumber-0.5-0` (ios2), `liblua5.4-0`. Nothing
starts them; no session preset yet.

Tests, all silent (sink on a fake xios-audiod socket, as in the first test):
- **WirePlumber**: with only `pipewire` + `wireplumber` running, `wpctl status` lists "iPad
  Speaker" and "iPad Microphone" as the defaults; `pw-play` and `pw-record --target xios
  stream.capture.sink=true` were linked automatically (no manual PortConfig or `pw-link`). Socket
  stream 1000.0 Hz, 3.00 s, peak 0.366; monitor the same; `pw-record` from the default source
  recorded the mic (4.2 s). WirePlumber's only complaints are the D-Bus pieces (no session bus in
  the test; optional) and, before ios2, the missing device monitors.
- **pipewire-pulse** on `$T/pulse/native` in the private runtime dir (`PULSE_SERVER` set
  explicitly; PulseAudio's `/var/jb/tmp/pulse/native` untouched): `pactl info` reports "PulseAudio
  (on PipeWire 1.6.12)", default sink `xios`, default source `xios_mic`; `pactl list short` shows
  `xios`, `xios.monitor`, `xios_mic`; `parec -d xios.monitor` during `pw-play` captured the tone
  (1000.2 Hz, peak 0.366). parec's file held 2.4 s of a 4 s window, likely its buffer lost at
  `kill`; not chased.
- **Volume bridge** (module-xios, `sink.hw-volume` default true, `sysint.socket` default
  `/var/jb/tmp/xios-sysint.sock`; tested against a fake sysintd that answers HELLO and logs the
  records): `wpctl set-volume 0.5` -> `XIOS_IN_VOLUME` state 1 (TO_DEVICE) code 32768;
  `pactl set-sink-volume xios 30%` -> 19660; 0 -> 0; 1.0 -> 65535. The software volume stays at
  1.0 (the tone reached the socket at full peak 0.366 with the sink at 0.5), as module-xios-sink
  does. Volume changes in the first 3 s after module load are not sent: that is WirePlumber
  restoring (seen: the previous run's 0.5) or defaulting (1.0) the volume, and sending it would
  turn the iPad up at every session start (ios4 did send it; ios5 skipped "the first event",
  which swallowed a real change when no restore came; ios6 uses the time window). Mute stays a
  PipeWire software mute. The reverse path (volume buttons -> sink) is xios-sysintd's `pactl
  set-sink-volume`, which needs `PULSE_SERVER` pointing at pipewire-pulse in the niri session.

**Real speaker and volume link (2026-12-09, after the owner allowed noisy tests).** Private
PipeWire + WirePlumber (+ pipewire-pulse on its own socket) with module-xios on the real
`/var/jb/tmp/xios-audio.sock` and `/var/jb/tmp/xios-sysint.sock`; PulseAudio kept running
(xios-audiod mixes clients, so KDE's PulseAudio did not have to stop) and its socket was only
queried (`pactl get-sink-volume xios`, the iPad-volume mirror sysintd maintains).
- iPad volume before: 15% (mirror 9830/65535; the app's own log said `outputVolume=0.150000`).
- 3 s 1 kHz tone at 0.25 FS through `pw-play`: xios-audiod started its unit on the Speaker
  route. Monitor recording: 1000.0 Hz, 3.00 s, tone/other 84.9 dB, peak 0.250 (same as the
  PulseAudio path's 84 dB in the loopback notes). Mic recording (over the air, iPad at 15%):
  the 1 kHz band rises from about -25 dB to +1..+9 dB relative to the rest for about 2.9 s, then
  falls back.
- Volume link end to end: `wpctl set-volume 0.30` -> module-xios -> xios-sysintd -> Xios app
  (`setDeviceVolume request=0.299992`, then `KVO outputVolume=0.300000`) -> sysintd -> the
  PulseAudio mirror read 30%; `wpctl set-volume 0.15` put it back (app KVO 0.150000, mirror 15%).
  Restored to the 15% it was before.
- **Found:** the Xios app applies `TO_DEVICE` volume only while a desktop is attached. On the
  Desktops launcher it holds the sysint connection (sysintd counts "1 client") but does not act;
  the first attempts were lost that way. The test attached "Main" with `icli screen tap`, and
  afterwards brought back the app that was in front before (iGhostVT).
- Before the owner lifted the rule, every test used a fake xios-audiod; those results are above.

## niri: what the iOS cross-check showed (2026-12-08)

A scratch crate depending on Smithay at niri's rev with `backend_egl`, `renderer_gl`,
`renderer_pixman`, `desktop`, `use_system_lib`, `wayland_frontend`, plus `wayland-client`
(`system`), `wayland-egl`, `pango`, `pangocairo`, `calloop`, `zbus`, `xcursor`, **type-checks for
`aarch64-apple-ios`** (`cargo check`, host rustc 1.97, niri's `Cargo.lock` and vendored tarball)
after three small fixes in vendored crates, all "iOS is missing from a macOS cfg":

- `wayland-backend` 0.3.15 (`src/rs/socket.rs`, `server_impl/common_poll.rs`, `handle.rs`):
  `target_os = "macos"` -> `target_vendor = "apple"` (kqueue path, no `MSG_NOSIGNAL`/`CMSG_CLOEXEC`).
- `calloop` 0.14.4 and 0.13.0 (`src/sources/ping/pipe.rs`): same (pipe without `pipe2` flags).
- `zbus` 5.13.2 (`src/connection/socket/unix.rs`, the `SendFlags::NOSIGNAL` cfg only). A blanket
  replace in zbus is wrong: its other macOS cfgs are launchd address support with macOS-only deps.

Vendored crates are checksummed: an edited crate needs its `.cargo-checksum.json` `"files"` emptied
(or the crate moved to a `[patch.crates-io]` path). In the recipe these become port patches over
the extracted vendor tree. `renderer_multi` has to go: it pulls `backend_drm`, whose `drm_syncobj`
uses `eventfd`. Linking was not tried (check only).

Size of the niri port patch, counted from the source: about 110 references outside
`src/backend/{tty,winit}.rs` to the tty backend, libinput, DRM, `MultiRenderer` or winit
(`backend/mod.rs` 39, `input/mod.rs` 18, `niri.rs` 16, `render_helpers/*` ~20, `handlers/mod.rs`
6, `input/backend_ext.rs` 6, a few more). `render_helpers` mostly use `MultiRenderer` through the
`NiriRenderer` trait, so gating `TtyRenderer` impls is enough there.

Probe setup to reproduce (it was in `~/.cache/xios-niri-probe`, deleted at the end of the
session): extract `niri-26.04.tar.gz` and the vendored tarball beside it, write
`.cargo/config.toml` replacing crates-io and the Smithay git source with `directory = "vendor"`;
env `PKG_CONFIG=$P/build_tools/cross-pkg-config`, `PKG_CONFIG_ALLOW_CROSS=1`,
`BUILD_BASE=$P/build_base/iphoneos-arm64-rootless/1900`, `MEMO_PREFIX=/var/jb`,
`MEMO_SUB_PREFIX=/usr`, `IPHONEOS_DEPLOYMENT_TARGET=16.0`; `cargo check --offline --target
aarch64-apple-ios`. **Don't put a cargo target dir in the scratchpad**: `/tmp` is a 12 GB tmpfs
shared by every session and filled up once on 2026-12-08.

## Noctalia: port work expected (from the source, not compiled yet)

Blocked on question 3 (PipeWire). Linux-isms counted in `src/` and `lib/`: `eventfd` (24 uses,
6 files), `SOCK_CLOEXEC` (24), `MSG_NOSIGNAL` (13), `inotify` (4 files), `pipe2` (10),
`memfd_create` (8), `accept4` (2), `epoll` (1 file), `malloc_trim`/`mallopt`, `<sys/vfs.h>` +
`<linux/magic.h>`, `<linux/rfkill.h>`, V4L2 camera. Available help: `epoll-shim` (epoll, eventfd,
timerfd; its fds need its poll wrapper, so check how Noctalia's main loop polls),
`xios-compat` (`xios-pipe2.h` and others, force-included per FIX_STRATEGIES 8.79). Missing:
an inotify replacement (kqueue `EVFILT_VNODE`, or polling) and `memfd_create` (`shm_open`
or an unlinked temp file). Plan: one compat header per missing call in `xios-compat` where it
is generic (memfd, accept4, SOCK_CLOEXEC), port patches for the rest.

## Noctalia: first build attempt (session 3, 2026-12-09)

Recipe `linux-build/recipes/noctalia.mk` (v5.6.0, GitHub tag archive, sha256
`c2f0fcc30bae289ecc39ab495ae68120c5882902371cde14f4f08b8bf14210a1`, built with the private libc++
23 headers through `$(WEBKIT_LIBCXX_DIR)/bin/cxx`; tests and jemalloc off; not in the targets yet,
no patches yet). Meson configures once the glibc probe is guarded (`features.h` is missing on
Darwin, and `get_define` on a missing header is an error); every dependency is found, including
libpipewire-0.3 1.6.12 and wireplumber-0.5 0.5.20. Pristine source:
`~/.cache/xios-noctalia-work/src/noctalia-5.6.0`; the build tree in Procursus has that one
meson.build edit.

At the 16.0 deployment target almost every file stops on `<format>`: `'to_chars' is unavailable:
introduced in iOS 16.3` (the float formatter; ios-wiki `c-and-cxx-libraries.md`). Noctalia uses
`std::format` in 99 files (388 uses), `std::println`/`std::print` 118 times in 15 files, float
`std::from_chars` (marked iOS 26.0) in a handful of places. That is question 9.

To see what else is in the way, the tree was compiled once at `-miphoneos-version-min=16.3`
(exploration only, `ninja -k 0`, build.ninja restored afterwards). Remaining errors by cause:
- `sys/inotify.h` (125 of the failures: `lib/core/inotify` is included by the config, calendar,
  launcher, desktop-entry, icon-theme, brightness and camera code). Question 10.
- C++ time zones: `std::chrono::locate_zone`/`current_zone`/`time_zone` (11 uses in 5 files:
  clock widget, time format, calendar). The libc++ 23 headers are configured without the tz
  database, and iOS 16's libc++ has none. Plan: a small helper in a port patch on
  `localtime_r`/`tzset` (current zone) and `TZ`-scoped conversions for named zones.
  **Dropped in 5.6.0+ios7 (2026-12-13):** noctalia now uses libc++'s own time zone database
  (`libc++experimental1`, `-fexperimental-library`; `ipad-toolchain-issues.md` T14), with the
  libc++ 23 headers of `cxx-modern-libcxx.mk` turned on for it (`setup-webkit-libcxx.sh`). The
  one Darwin fix 0003 also carried (`tm_zone` is `char *`) is patch 0012. Tested on the iPad: a
  niri slot started over ssh, Noctalia's bar clock showed the local time (06:49 CET, same as
  `date`), the control center opened; no tz errors in the session log.
- The generic shims (owner answer 6): `SOCK_CLOEXEC`/`SOCK_NONBLOCK`/`accept4` (about 20 sites;
  `xios-socket.h`), `pipe2` (`xios-pipe2.h`), `MFD_CLOEXEC`/`memfd_create` (`xios-memfd.h`), all
  force-included as for PipeWire.
- Per-file Darwin fixes for a port patch: `SO_PEERCRED`/`ucred`, `MSG_CMSG_CLOEXEC` and memfd
  seals (`F_GET_SEALS`, `F_SEAL_SHRINK`) in `ipc/pixel_stream_client.cpp`; `statx`/`STATX_BTIME`
  in `system/distro_info.cpp` (Darwin's `stat` has `st_birthtimespec`); `linux/rfkill.h`
  (`rfkill_helper.cpp`, compile out); `environ` (`process.cpp`, `crt_externs`/`extern char
  **environ`); `intel_gpu.cpp` (a Linux-only branch hides its types: compile out);
  `pam_authenticator.cpp` (OpenPAM vs Linux-PAM API, three errors); float `from_chars` in
  `render/core/color.cpp`, `util/string_utils.h`, `scripting/ui/ui_tree_reconciler.cpp`
  (`strtod_l`/`strtof_l` with the C locale).
Links were not reached, so `<print>`'s `std::__is_posix_terminal` (absent from iOS 16's libc++,
wiki) and `bad_expected_access<void>` have not been checked yet; `-lc++experimental` (added by
Noctalia's meson for libc++) does not exist in this toolchain and will need dropping.

## Session 4 (2026-12-09): libinotify-kqueue, Noctalia port, app volume rule, niri preset

### libinotify-kqueue 20240724+ios1 (done, tested on the iPad)

Recipe `linux-build/recipes/libinotify-kqueue.mk` (release tarball, sha256 `5cc3fb7a...c599c`),
debs `libinotify0` and `libinotify-dev`, in `.xios_targets.txt`. Patch
`x11/ports/libinotify-kqueue/patches/0001`: configure's `AC_RUN_IFELSE` checks get cache
variables when cross-compiling (`ik_cv_note_extend_on_move_to/_from`, `ik_cv_o_path`,
`ik_cv_o_empty_path`, `ik_cv_at_empty_path`), answered from the iPad. The header goes to
`include/libinotify/sys/inotify.h` (pkg-config `libinotify` points there), so a plain
`<sys/inotify.h>` never appears in the sysroot and other packages' configure checks (glib,
KDE) keep their current backends.

- Probe `probes-ios-platform/inotify-kqueue.c` (results 2026-12-09): both NOTE_EXTEND checks
  "no"; `O_EVTONLY` and `O_SYMLINK` work; EVFILT_VNODE gives WRITE|EXTEND for a write,
  nothing for open/read/close, ATTRIB for chmod/truncate, RENAME, DELETE|LINK; a watched
  directory gets WRITE for create, delete and rename inside it.
- The library's own suite (`check_libinotify`) on the iPad as mobile, installed
  `libinotify0` from the LAN repo: **239 passed, 0 failed, 20 skipped** (the skips are the
  open/close/read events and NOTE_EXTEND on moves, which XNU does not have). Two
  harness-only changes were needed: `-include libiosexec.h` (the tests run `system("touch
  ...")` and there is no `/bin/sh`), and a 1000 ms receive window instead of 100 ms (a
  shell takes ~70 ms here). Results: `libinotify-kqueue-tests-results-2026-12-09.txt`.
- A small direct test (create, write, chmod, rename, atomic replace, unlink in a watched
  dir) gave IN_CREATE, IN_MODIFY, IN_ATTRIB, IN_MOVED_FROM/TO, IN_DELETE as on Linux;
  IN_CLOSE_WRITE never comes, as expected.

### Noctalia 5.6.0+ios1 (in progress)

Deployment target 16.3 for Noctalia alone (recipe substitutes `-miphoneos-version-min`
in CFLAGS/CXXFLAGS/CPPFLAGS/LDFLAGS); control `Depends: firmware (>= 16.3)`. xios-compat
`xios-socket.h`, `xios-pipe2.h`, `xios-memfd.h` force-included. Port patches in
`x11/ports/noctalia/patches/` (scratch git tree with one commit per patch:
`~/.cache/xios-noctalia-work/work`, `mkpatches.sh` regenerates the series, headers in
`hdr/`):

| Patch | What |
|---|---|
| 0001 | meson on Darwin: `features.h` probe, no `-lc++experimental`/`-fexperimental-library`, `-dead_strip`, `libinotify` dependency outside Linux |
| 0002 | float `from_chars` through `lib/util/float_from_chars.h` (`strtod_l` etc. in the C locale) at the six float sites. `std::print` needs nothing: libc++ 23's `<print>` is header-only on POSIX (no `__is_posix_terminal`) |
| 0003 | *Dropped in +ios7* (kept in the directory, out of the series): `src/time/tz_compat.h`, `current_zone`/`locate_zone`/`time_zone`/`choose` on `localtime_r`/`mktime`; libc++'s time zone database replaces it (see the time zone note above) |
| 0004 | per-file Darwin fixes (rfkill compiled out, statx -> `st_birthtimespec`, `st_mtimespec`, `environ`, `CLOCK_MONOTONIC`, statfs/FUSE, `malloc.h`, PAM SIGPIPE via `F_SETNOSIGPIPE`, pixel streams off: no AF_UNIX SOCK_SEQPACKET, epoll-shim macro clash with `ofstream::write/close`) |
| 0005 | `Inotify` class: on non-Linux, IN_CLOSE_WRITE watches also watch IN_MODIFY and get it reported as IN_CLOSE_WRITE |

Cost note for 0005 (owner answer 14, keep as is): XNU has no close events, so a watcher gets one
`IN_CLOSE_WRITE` per `write(2)` instead of one per close (wiki `filesystem-and-users.md`, "File
watching"). The config reload debounces, so this is free today. If Noctalia's reloads ever show up
as CPU (a program writing a watched file in many small writes, or a heavy reload), this is the
first suspect: the fix is a short quiet-time coalescing inside the `Inotify` class (option (b) of
question 14).

Two more found on the iPad and fixed: 0006, the EGL display via
`eglGetPlatformDisplayEXT(EGL_PLATFORM_WAYLAND_KHR)` (ios1 died at start: the iosc shim
refuses `eglGetDisplay` with a Wayland pointer); 0007, the shell path (`NOCTALIA_SHELL_PATH`,
the recipe passes `/var/jb/bin/sh`). Link: needs `epoll-shim` (folded into 0001). Signed
`iosc-gpu-client-ent.xml` nogeneral; links ANGLE's shim at `/var/jb/lib/angle/libEGL.dylib`
directly (no `DYLD_LIBRARY_PATH` needed); `LC_BUILD_VERSION minos 16.3`; imports no
`from_chars`, `__is_posix_terminal`, `pipe2`, `accept4` or `memfd_create`. Depends checked
with `scan-deb-links.py --only noctalia` and `apt-get install -s` on the iPad.

**Tested on the iPad (2026-12-09)**: 5.6.0+ios1 installed from the LAN repo; a binary of the
same tree plus 0006 run as mobile inside the niri slot below: bar (clock, workspaces, media,
notifications, volume, power), wallpaper and the first-run welcome dialog drawn through
`iosc_iosurface` (grim of the slot's iosc), PipeWire "connected to daemon 1.6.12", WirePlumber
"mixer-api ready", and the bar's volume read 30% after `wpctl set-volume @DEFAULT_AUDIO_SINK@
0.30` in that session. It cloned its plugin catalogues with git over the network on first
start (upstream behaviour). Not looked at yet: launcher, notifications, lock screen, settings.

eventfd: Noctalia's six eventfd users get epoll-shim's (its include dir is on the path through
a dependency); each reads/writes/closes its eventfd in the same file that includes
`<sys/eventfd.h>`, so the wrapper macros apply, and the main loop's plain `poll()` on the
kqueue descriptor works (probe `kqueue-select`).

### Xios app volume rule (com.max.xios 0.2.2+ios30, installed)

What the app did before (read from `x11/apps/Xios/Sources`): only the presented desktop gets a
full `SysIntLink` (`SessionConnection.openSysInt` on attach, closed on detach); the other
running desktops get appearance-only links whose events are dropped (`{ _ in }`), and on the
Desktops launcher nothing is attached. So the owner's rule held already, with two gaps: a batch
of events the link drained just before its desktop was detached was still handed to main and
applied, and `handleSysIntEvent` did not check which connection the event came from (an event
from a connection whose open was not attached because it was not presented would still apply).
ios30: events carry their connection; `SessionManager.handleSysIntEvent` drops anything not from
the presented connection's current link, and `SystemIntegration.handle` drops volume and
brightness from any link other than the attached one (haptics unchanged). Logged as `XIOS
dropped desktop ... not open`. Tested on the iPad: installed; on the Desktops launcher a
`pactl set-sink-volume xios 25%` in the running KDE session produced no `setDeviceVolume`
or KVO line in a 12 s `icli log syslog --message-contains XIOS` capture (weak evidence: the
capture held no XIOS lines at all; sink restored to its previous 0%). **Not tested**:
the attached-desktop path and a hidden desktop while another is attached. Attaching needs a
tap on a desktop card found from an iOS screenshot, and taking iOS screenshots was refused by
the permission system this session (they can show the owner's private notifications).

### `niri` preset in xios-session (1.0.86-41/-42)

`xios-session niri` (and `--slot NAME niri`): `xios_session_niri` in `xios-session-lib.sh`
plus the bring-up `x11/wayland/run-niri-session.sh` (installed in `libexec/xios-session`).
Root part: iosc (`IOSC_FULLSCREEN_TOPLEVELS=1`) in the runtime dir
`$XS_TMP/xios-niri-runtime[-slot]`. Mobile part, one `setsid` group under
`dbus-run-session` (its pid is recorded as the slot's pgid, so `stop` reaps it):
pipewire, wireplumber, pipewire-pulse with `PULSE_RUNTIME_PATH=$RT/pulse` (socket
`$RT/pulse/native`), xios-hwbridged/sensord/sysintd with `PULSE_SERVER` pointed there, niri
(its wayland name read from its IPC socket `niri.wayland-N.<pid>.sock`), then noctalia on
niri. Logs in `$RT/*.log` and `niri-session[-slot].log`. Other changes: the preset in
`XS_PRESETS`, preflight (iosc, niri, noctalia, pipewire, pipewire-pulse, wireplumber), the
help text, and the teardown patterns also match `niri`, `noctalia`, `pipewire*`,
`wireplumber`, `run-niri-session.sh`. PipeWire 1.6.12+ios7: module-xios takes the sysintd
socket from `XIOS_SYSINT_SOCK` when no `sysint.socket` argument is given (a slot's own
sysintd; checked: the slot's PipeWire log names `/var/jb/tmp/xios-nr-sysint.sock`).

**Packaged run (2026-12-09, noctalia ios2, xios-session -42, slot `t4`, KDE kept
running):** `xios-session --slot t4 niri` returned 0 and logged "niri up: niri on wayland-1";
the slot's sysintd listened on `/var/jb/tmp/xios-t4-sysint.sock`; a grim of the slot's iosc
showed the Noctalia bar (volume 30%, restored by WirePlumber from the previous run and, as
intended, not sent to the iPad inside module-xios' startup window), wallpaper and welcome
dialog over niri. `--slot t4 stop` returned 0 and left no niri, noctalia or PipeWire process.
Then, to check the other presets with the new lib: `xios-session kde` (non-slot restart) came
up with panel drawn (grim), and `xios-session --slot g4 gnome` reported "up GNOME Shell
started" and stopped cleanly, KDE untouched. Noctalia logs missing sounds of the
`freedesktop` sound theme (package not installed; harmless).

First run (slot `nr`, KDE kept running): iosc, PipeWire, WirePlumber, pipewire-pulse and
niri came up; noctalia ios1 died on the EGL display (fixed in ios2) and the helpers were not
started (-41 looked in the wrong libexec, fixed in -42). `xios-session --slot nr stop`
reaped both process groups and removed the slot's files; KDE kept running throughout.
**Gotcha:** a slot stop kills every process whose argv names the slot (`wayland-nr`), which
includes an ssh shell whose command line mentions it.

## Session 5 (2026-12-09): the Xios app lists desktops from xios-session (niri shows up)

Owner request: the app did not offer niri. Cause: the app filtered ioscd's `PRESETS` answer
(which already contained `niri`) through its own `allPresets` and showed only its built-in
`DesktopCatalog.primary` (KDE, GNOME, Shell).

What changed (all installed from the LAN repo on the iPad):

- **xios-session 1.0.86-43**: `xios-session presets --all` prints every preset, one line each,
  tab separated: `id`, `installed|missing`, title, the package that installs it, and
  `desktop|extra|alias` (where the app offers it). `presets --json` prints the same as a JSON
  array. Both come from `xs_preset_check`, which now also sets `XS_PRESET_TITLE`,
  `XS_PRESET_INSTALL`, `XS_PRESET_KIND`; plain `presets` is unchanged. Installed means the
  bring-up script and key binaries are there (file tests, no dpkg): 0.19 s on the iPad.
  niri's install hint is now `xios-niri`. Host test: `test-session-preflight.sh` (new --all/--json
  cases) passes, as do `test-session-slots.sh` and `test-session-state.sh`.
- **xios-launcher-tools 0.1.15-12** (ioscd): `PRESETS\tall` runs `xios-session presets --all`
  and relays only whole listing lines (a preset name and exactly four more fields, no control
  characters). An older ioscd answers `PRESETS\tall` like bare `PRESETS` (names only).
  `tests/test-ioscd-helpers.c` has new cases but needs a macOS host (Darwin headers); not run here.
- **xios-niri 0.1.0** (new meta package, `recipes/xios-niri.mk`, added to `.xios_targets.txt`):
  depends on xios-core, iosc, xios-session (>= -43), xios-session-stubs, niri, noctalia, pipewire,
  pipewire-pulse, wireplumber, so one Install button covers niri like xios-kde/xios-gnome do.
- **com.max.xios 0.2.2+ios31**: the New Desktop sheet shows the `desktop` entries of that
  listing (decorated presets first in the app's order: KDE, GNOME, niri, Shell; an unknown preset
  appears with xios-session's title and a generic symbol); Settings > Developer shows the `extra`
  ones. Missing desktops are listed under Not Installed with an **Install <package>** button that
  opens `sileo://package/<pkg>`, or `zbra://packages/<pkg>` if Sileo does not open. **No fallback**
  (owner): if ioscd or xios-session fails, or answers bare names (too old), the sheet says
  "The desktop list is broken: <reason>" with a Try Again button and offers nothing. The app's
  file probe (`PresetProbe`) is gone. The list is re-asked when the sheet opens and when the app
  returns to the foreground (back from Sileo). The app writes its view of the list to
  `/var/jb/tmp/xios-presets.txt`. Control: `Depends: xios-launcher-tools (>= 0.1.15-12),
  xios-session (>= 1.0.86-43)`. `Tests/main.swift` updated (parser, ordering, URLs, the real
  `xs_preset_list` output parsed); it needs a host Swift with Foundation for Linux or macOS, not
  available here, so it was not run; the app itself builds.

**Tested on the iPad (2026-12-09, icli screenshots, deleted afterwards):**
- `xios-session presets --all` and `--json`: all seven presets `installed`.
- The app (through ioscd as mobile) loaded the list: `xios-presets.txt` = `state=loaded`, seven
  entries. New Desktop showed KDE Plasma, GNOME, niri, Shell as installed.
- Uninstalled case, simulated by `chmod a-x /var/jb/usr/bin/noctalia` (restored afterwards):
  niri moved to Not Installed with "Needs the package xios-niri" and an **Install xios-niri**
  button. Tapping it logged `XIOS install xios-niri: open sileo://package/xios-niri -> 1` and
  Sileo opened. The first two tries got Sileo's "could not find the package in installed sources"
  (Sileo's index predated xios-niri); after the owner refreshed Sileo it showed the xios-niri page
  (0.1.0, source LAN Procursus). Get was not tapped. Back in Xios, niri was listed installed again
  without reopening the sheet (foreground refresh). Zebra was not tried (Sileo opened first).
- Start niri from the sheet: slot `niri-<hex>`, "niri up: niri on wayland-1", and the app attached
  to it on its own: Noctalia bar, wallpaper and niri's hotkey overlay on the iPad screen. A tap was
  delivered (the overlay closed, the welcome dialog was dismissed by a later drag). Stopped with
  `xios-session stop all` (nothing else was running); no niri, noctalia or PipeWire process left.

**grim on the niri slot (owner question):** `XDG_RUNTIME_DIR=/var/jb/tmp/xios-niri-runtime-<slot>`
with `WAYLAND_DISPLAY=wayland-<slot>` (the iosc socket; `wayland-1` in the same directory is niri's
own display, which grim also accepts) works while the desktop is attached **and with the Xios app
in the background** (SpringBoard frontmost): a full 2360x1640 frame each time. But the frame's
content was stale in both cases, for a reason that has nothing to do with the background: see the
next item. So "grim works in the background" is confirmed for getting iosc's current composed
frame; whether that frame keeps updating in the background is not proven yet.

**New problem found: niri repaints only on input.** Noctalia's bar clock stayed at 14:38 at
14:40-14:41 in grim and on the iPad screen, foreground or background, while noctalia kept
importing new IOSurfaces (`niri.log`) and niri sat at 0.0% CPU. One tap on the desktop and niri
redrew (clock 14:41). So a client commit does not make niri's nested iosc backend schedule a
redraw; input does. Not fixed in this session (question 19).

Scratch on the host: `~/.cache/xios-launcher-list` (build logs, unpacked debs, helper scripts;
no screenshots). Safe to delete.

## Session 6 (2026-12-09): repaint, Super, power menu, startup volume

All built with the Procursus loop, installed from the LAN repo and tested on the iPad.

| Package | Version | What |
|---|---|---|
| niri | 26.04+ios4, **+ios5** | redraw on client commits; Mod = Super; Xios default config (patch 0005, also `/var/jb/etc/niri/config.kdl`); ios5: calloop crash fix (patch 0006) |
| noctalia | 5.6.0+ios3 | `/var/jb/etc/xdg/noctalia/50-xios.toml`: shutdown and reboot quit niri; DDC off |
| pipewire (and its sub-debs) | 1.6.12+ios8 | module-xios: sink starts at the iPad volume, no 3 s window, `state.restore-props=false` |
| xios-session-stubs | 0.2.14+ios9 | xios-sysintd answers `XIOS_IN_VOLUME_QUERY` |
| xios-session | 1.0.86-44, **-45** | `run-niri-session.sh`: niri's exit ends the desktop; sysintd before PipeWire; -45: a crashed niri ends it too, log kept |
| xios-niri | 0.1.1, **0.1.2** | minimum versions of the above |

Sources changed: `x11/ports/niri/patches/0004` (regenerated, header updated), new `0005`, `0006`;
`x11/linux-build/audio/module-xios.c`; `x11/wayland/xios-sysintd.c`, `xios_input_socket.c/.h`
(new `xios_input_socket_reply`, `XIOS_IN_VOLUME_QUERY` accepted); `x11/apps/shared/XiosProtocol.h`
(`XIOS_IN_VOLUME_QUERY = 0x110`, `XIOS_VOLUME_QUERY_KNOWN/MUTED`); `x11/wayland/run-niri-session.sh`;
new `x11/linux-build/noctalia-config/50-xios.toml`; recipes `niri.mk`, `noctalia.mk`, `pipewire.mk`,
`xios-session.mk`, `xios-session-stubs.mk`, `xios-niri.mk`; changelogs (new
`build_info/xios-session-stubs.changelog`; pipewire's sub-debs got "rebuilt" entries). libxios_glue
and iosc also compile `xios_input_socket.c`; the change is additive and reaches them at their next
rebuild (not rebuilt now). Patch 0004 is regenerated by `~/.cache/xios-niri-work/s6/mk0004.sh` from
`~/.cache/xios-niri-work/src` (checked byte-identical against the old 0004 before editing).

### 1. niri repainted only on input (question 19): fixed

Cause: the iosc EGL shim waits for a `wl_buffer.release` inside `eglSwapBuffers`
(`win_wait_queue` in `x11/wayland/iosc_egl_shim.c`) with `wl_display_read_events`, which reads the
socket shared with niri's own event queue. iosc's frame-callback `done` for niri's last frame was
moved into niri's queue there, the socket was left unreadable, and niri's level-triggered fd source
never woke up for it. `frame_pending` stayed true, so every client commit queued a redraw that
waited for that callback, until input made the socket readable again. Fix in the iosc backend
(0004): a calloop ping after every swap dispatches niri's queue. Any other nested Wayland client
that draws through the shim on a shared connection with its own queue can hit the same thing.

Tested (ios4, slot started from the app; and ios5, unattached slot): grim of the slot's iosc
showed Noctalia's clock moving 15:16 -> 15:18 with no input, app in front, and 15:18 -> 15:20 with
the app in the background (SpringBoard in front; iosc reported `event-loop` pacing); the iPad
screen (icli) showed the same clock. ios5, slot started over ssh and never attached: 18:06 ->
18:07 with no input. Idle CPU (top, app in front): niri 0.3 %, iosc 0.2 %,
Noctalia 0.2 %, Xios 1.3 %; in the background niri and iosc 0.0 %, Noctalia 0.2 %.

### 2. Mod is Super (the Cmd key); terminal and launcher binds

The app sends Cmd as the Super bit, iosc as Mod4 in `wl_keyboard.modifiers`, and the backend
turns it into KEY_LEFTMETA (0004, session 3); iosc has no shortcuts of its own. niri chose Alt
because it treated iosc like winit (nested); the iosc backend now uses `input.mod-key`, default
Super. Default config (patch 0005; niri reads `/var/jb/etc/niri/config.kdl` when the user has
none, and then writes none): Mod+Return and Mod+T run a terminal the way Noctalia picks one
(`$TERMINAL`, then its list; see "Noctalia default apps": foot here, a **temporary stand-in**),
Mod+D and Mod+Space Noctalia's launcher, Mod+S its control center, Super+Alt+L its lock screen,
no waybar. The user config on the iPad, `/var/jb/var/mobile/.config/niri/config.kdl`, was niri's
own copy of the upstream default (byte-identical, written by a test run on 2026-12-08) and would
have hidden the new system config: it was renamed to `config.kdl.niri-generated-2026-12-08`.
`niri validate` passes on the iPad.

Tested through the slot's iosc input socket with `iosc-input-test -k <keysym> <mods>` (the same
records the app sends; mod 8 = Super): Super+Return opened foot (`niri msg windows`), Alt+Return
opened nothing, Super+D opened Noctalia's launcher (grim), Escape closed it, Super+Q closed foot,
Super+Shift+E then Enter quit niri. The hotkey overlay lists the Super binds. **Not tested with the
real Cmd key** (icli cannot send modifiers): owner check below.

### 3. Noctalia's power menu ends the desktop

KDE: plasma-workspace's session backend (`plasma-workspace-ios-fixes.sh`) runs `xios-session -d
stop || xios-session stop` for shutdown, reboot and logout, i.e. the slot is stopped through ioscd.
niri: `run-niri-session.sh` now waits on niri and, when niri quits by itself, runs the same
command for its slot (`XIOS_SESSION_SLOT` now reaches the session). So everything that quits niri
ends the desktop: niri's quit action, Noctalia's logout (it already quits niri over IPC), and
Noctalia's shutdown and reboot, which the new `50-xios.toml` maps to `niri msg action quit
--skip-confirmation` (`[shell.session.power]`). Without the override Noctalia would have tried its
Linux list, and on the iPad `/var/jb/usr/sbin/reboot` and `sudo` exist. Lock stays Noctalia's lock
screen; suspend is unchanged (its commands do not exist here, it logs "no supported command").
From -45 a niri that dies abnormally (not killed by a stop) also ends the desktop, after copying
its log to `/var/jb/tmp/niri-exit-<slot>.log`.

Tested (slot started over ssh, KDE slot of the owner running throughout and untouched): `noctalia
msg session logout`, `... shutdown`, `... reboot` (the same runner as the menu's buttons) and
Super+Shift+E + Enter each gave "niri exited (0)", "ending the desktop", "slot stopped", no
niri/Noctalia/iosc left and the runtime dir removed. `kill -ABRT` on niri: "niri exited (134)", log
kept, slot stopped. **Not tapped**: the power menu's own buttons.

### Found and fixed on the way: niri crashed with AlreadyExists (ios4)

A few minutes into the first ios4 session (foot and the launcher open, several `niri msg`) niri
panicked at `src/utils/transaction.rs:119` (`insert_source(...).unwrap()`:
`IoError(Kind(AlreadyExists))`), and IPC clients had logged "error making IPC stream async:
AlreadyExists" from the first seconds. Cause: `calloop::io::Async` (niri's IPC streams) never
deregistered its fd; polling's kqueue backend keeps a user-space set of registered fds (epoll has
none), so a closed stream's fd number stayed "registered". Upstream calloop fixed it for the same
niri crash on FreeBSD (PR #245, commit 49c1f045, merged 2026-10-01, not in a release yet): backported
as patch 0006 (niri +ios5). Not a consequence of the repaint fix; earlier sessions just never ran
long enough with IPC traffic. Test on ios5: five rounds of Super+Return, Super+D, Escape, ten `niri
msg windows`, Super+Q: niri alive, no AlreadyExists, no panic.

### 4. Startup volume (question 17): the 3 s window is gone

- Protocol: new record `XIOS_IN_VOLUME_QUERY` (0x110). module-xios asks; sysintd answers that
  client only (`xios_input_socket_reply`) with the volume the app last reported, or "unknown". A
  new type rather than a state bit on `XIOS_IN_VOLUME`: an old sysintd would have applied a bit it
  does not know as volume 0, while it drops a client that sends an unknown type, which the module
  reads as "unknown".
- module-xios: asks at load (bounded by the 150 ms reply timeout); if known, the sink starts at
  that level (channelVolumes on the cubic scale, software volume 1.0) without sending it back. The
  sink is created with `state.restore-props=false`, so WirePlumber's `node/state-stream.lua`
  neither restores a stored volume nor applies its default; that, not the query, is what keeps a
  session start from changing the iPad volume, so the window could go. Every later change is sent
  (changes of one step out of 65535, the float round trip, are dropped). Side effect: the sink's
  mute is no longer restored across sessions.
- run-niri-session.sh starts the helpers (sysintd) before PipeWire so the query finds sysintd.

Tested (iPad volume was 0; set to 0.15 for the test with `icli device volume set`): starting
niri from the app left it at 0.15; sysintd logged "volume query -> unknown (no report from the
app yet)" and the sink stayed at 1.00. A volume-up press (`icli button volume-up`): app KVO 0.2 ->
sysintd "volume -> 20%" -> sink 0.20. `wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.30` -> sysintd
"desktop volume -> device 19660" -> iPad 0.30. Restored to 0 at the end.

Found: **the sink does not learn the iPad volume on attach.** The app sends the volume when it
attaches a desktop, but the attached link connects lazily, and `SysIntClient.c` deliberately does
not replay volume on (re)connect (a stale value once moved the iPad volume back). So in a fresh
session the query answers "unknown" and the sink shows 100 % until the first iPad volume change or
until the app becomes active again (question 23). Also seen: module-xios echoes the value sysintd
just applied back to the iPad (`desktop volume -> device 13107` after a button press), rounded to
sysintd's whole percent; the iPad stayed at its value here, and PulseAudio's module does the
same (question 24).

### 5-7. Docs

- Wiki: "File watching: kqueue has no open, close or read events" in
  `ios-wiki/filesystem-and-users.md` (question 12), with the probe results and XNU's `event.h` and
  `vnode.h` at xnu-8796.141.3 re-checked online, plus a README symptom line.
- Question 14's cost note is in the Noctalia section (after the patch table).
- Question 15: pixel streams (screen-sharing helpers) are compiled out (patch 0004) and DDC
  brightness is off (Noctalia's default, now also stated in `50-xios.toml`; `ddcutil` is not
  installed). Wi-Fi and Bluetooth: design below, question 22.

### Design: Noctalia's Wi-Fi and Bluetooth on the iPad's own radios (question 15, not built)

Owner answer 15: Wi-Fi and Bluetooth **on, integrated with iOS**, so Noctalia's widgets show and
toggle the iPad's own radios. Nothing below is built yet; it is the plan for question 22.

**What Noctalia calls (v5.6.0 source).** Both go over the D-Bus *system* bus. In the niri
session that is the session bus (`run-niri-session.sh` sets `DBUS_SYSTEM_BUS_ADDRESS` to it), so
a bridge only has to own a name on the session's bus.
- Network: `src/dbus/network/`, one `INetworkService` interface with three backends picked at
  start (`application_services.cpp`): NetworkManager (`org.freedesktop.NetworkManager`), else a
  standalone wpa_supplicant (`fi.w1.wpa_supplicant1`), else iwd (`net.connman.iwd`). The
  widget uses: wireless on/off, the access-point list with signal and security, scan,
  connect (with a PSK through Noctalia's own secret agent), disconnect, forget, "has saved
  connection". VPN, wired, cellular and 802.1X are optional per backend.
- Bluetooth: `src/dbus/bluetooth/`, BlueZ (`org.bluez`): `ObjectManager.GetManagedObjects` and
  `InterfacesAdded/Removed`, `Adapter1` (`Powered`, `Discovering`, `Discoverable`, `Pairable`,
  `Alias`, `StartDiscovery`, `StopDiscovery`, `RemoveDevice`), `Device1` (`Name`, `Alias`,
  `Icon`, `Class`, `RSSI`, `Paired`, `Trusted`, `Connected`, `Connect`, `Disconnect`, `Pair`),
  `Battery1.Percentage`, and an `AgentManager1` agent for pairing.

**What iOS offers a jailbroken helper.**
- Bluetooth: the private `BluetoothManager.framework` (XPC to `bluetoothd`): power, scanning,
  paired and connected devices, connect, disconnect, pair. We already have a BlueZ bridge on
  it, `xios-bluez-stub` (package `xios-session-stubs`, `x11/wayland/xios-bluez-stub.m`, written
  for GNOME's Bluetooth panel): it owns `org.bluez` and maps `Adapter1`/`Device1` onto
  BluetoothManager, signed with `com.apple.bluetooth.system` (its entitlement file says that
  without it bluetoothd reports nothing; verified by the original author on an A10 with iOS
  17.6.1, **not yet on this iPad**). Missing for Noctalia: `Battery1`, and whatever the agent
  path needs. So Bluetooth is mostly "start the existing stub in the niri session and fill the
  gaps".
- Wi-Fi: the private `MobileWiFi.framework` C API (`WiFiManagerClientCreate`, power get/set,
  `WiFiDeviceClient` scan and associate, the known-networks list), gated by the entitlement
  `com.apple.wifi.manager-access`; SpringBoard holds it (newosxbook's 80211 article) and Apple's
  configd entitlement lists name it. On Dopamine a fakesigned helper can carry it, the same way
  `xios-bluez-stub` carries the Bluetooth one. `SBWiFiManager` is the same thing inside
  SpringBoard and would need a SpringBoard tweak; not preferred. **Unverified:** that the
  entitlement is enough on iOS 16.6, which calls need more (`com.apple.wifi.*` private ones),
  and whether a `mobile` process may use them. A small probe answers this first.
- Neither needs the Xios app: the app cannot toggle radios either.

**Where the bridge lives.** Not in `xios-sysintd`: sysintd is a per-session relay between the
desktop and the Xios app over the 24-byte sysint records, and Wi-Fi and Bluetooth need neither
the app nor that wire. Proposal: one helper next to the BlueZ stub, `xios-wifi-bridge`, that
implements **iwd's D-Bus API**, the smallest of Noctalia's three backends (`Adapter`/`Device`
`Powered`, `Station` `Scan`/`State`/`ConnectedNetwork`/`GetOrderedNetworks`, `Network.Connect`,
`KnownNetwork.Forget`, plus iwd's agent for the PSK), backed by MobileWiFi. iwd's API also
serves other clients (GNOME uses NetworkManager, KDE NetworkManager too, so they would not
benefit; an NM bridge would be several times larger). Both helpers run in the niri session,
started by `run-niri-session.sh` next to sysintd, on the session bus. Steps: (1) probe
MobileWiFi on the iPad (power state read and toggle, scan, the known-network list) with the
entitlement; (2) run `xios-bluez-stub` in a niri slot and see what Noctalia's Bluetooth panel
shows; (3) write the iwd bridge; (4) Battery1 and pairing in the BlueZ stub.

### Noctalia default apps (owner request 2026-12-09; nothing built)

What Noctalia v5.6.0 itself uses (from its source and docs):
- **Terminal: none of its own.** For `Terminal=true` apps and plugins it runs `$TERMINAL`, else
  the first of `x-terminal-emulator, ghostty, kitty, alacritty, wezterm, foot, konsole,
  gnome-terminal, kgx, ptyxis, xterm` on `PATH` (`src/system/terminal_launch.cpp`; docs
  `configuration/shell.mdx`). On the iPad that is **foot** (installed: foot, konsole, kgx,
  xterm). The niri binds now follow the same order (patch 0005), so foot is a temporary
  stand-in until one of the earlier terminals is packaged.
- **Launcher, lock screen, control center, notifications, OSD, wallpaper:** built into
  Noctalia (`noctalia msg panel-toggle launcher`, `noctalia msg session lock`, ...).
- **File manager: Luciole**, the Noctalia project's own, released 2026-12-03 (1.0.0) and
  2026-12-08 (1.1.0). Noctalia has a theme template for it and its dock docs use its app id.
  Files are opened through `org.freedesktop.FileManager1`/`xdg-open`, so any file manager
  works; dolphin and nautilus are installed on the iPad but are not part of `xios-niri`.
- Other Noctalia-project programs (`noctalia-dev` on GitHub): `noctalia-greeter` (greetd
  login screen, not applicable), `umbriel` (their own compositor, instead of niri), plugins.

| App | Upstream, version, license | Build, language | Dependencies (have / missing) | Linux-only parts seen | Effort |
|---|---|---|---|---|---|
| **Luciole** (file manager) | github.com/noctalia-dev/luciole, v1.1.0 (2026-12-08), MIT | Meson, C++23 (upstream verifies GCC/libstdc++ only; libc++ "not established") | Have: wayland-client/egl/cursor, wayland-protocols, EGL/GLES (shim), GLib/GIO 2.90, curl, libxml2, freetype, fontconfig, cairo, pango, harfbuzz, xkbcommon, gdk-pixbuf 2.44, librsvg, libpng, libarchive, liblzma, libacl 2.4.0 (in build_base), tomlplusplus, nlohmann-json, stb. Runtime: GVfs (trash, SFTP/SMB/WebDAV), shared-mime-info, an icon theme, gsettings schemas, xdg-desktop-portal for the file chooser; optional ffmpeg, poppler-utils, bat, 7-Zip | Shares Noctalia's `lib/` (UI toolkit, `lib/core/inotify`), so Noctalia patches 0001-0007 mostly carry over (float `from_chars` in 20 files, `std::format` in 75, inotify via libinotify-kqueue, eventfd/memfd/pipe2/SOCK_CLOEXEC shims). New: `statx` (11 files), `renameat2` (5, Darwin `renamex_np`), `FICLONE`/`copy_file_range` (Darwin `clonefile`/`copyfile`), `<linux/fs.h>`/`<linux/magic.h>` (5 each), `/proc/self/...` (process fds, 31 files mention `/proc/`), `sys/acl.h` POSIX.1e ACL editor (Darwin's ACL model differs: compile out), Linux xattr signatures, `prctl`, UDisks2 device mounting (no UDisks on iOS: off) | Medium-high: about Noctalia's size of port (838 source files), most of it already solved there; a week of sessions. GVfs is the open question for trash and remote places |
| **ghostty** (first terminal in Noctalia's list after `x-terminal-emulator`) | github.com/ghostty-org/ghostty, v1.4.0, MIT | Zig build, Zig + GTK4/libadwaita on Linux | Zig toolchain for an iOS target (none here); GTK4/libadwaita we have | **To check:** its OpenGL renderer's minimum (desktop GL, not GLES, from memory) against ANGLE's GLES 3 | High, possibly blocked by the GL requirement |
| **kitty** | github.com/kovidgoyal/kitty, v0.51.1, GPL-3.0 | setup.py, C + Python (+ Go for kittens) | Python 3, its own GLFW Wayland backend, fontconfig, harfbuzz | **To check:** it requires desktop OpenGL 3.1+ (from memory), ANGLE offers GLES | High, possibly blocked like ghostty |
| **alacritty** | github.com/alacritty/alacritty, v0.17.0, Apache-2.0 | Cargo, Rust | winit + glutin; GLES 2 renderer | | **packaged** (`alacritty 0.17.0+ios1`, session 14) |
| **wezterm** | github.com/wezterm/wezterm, release 20240203 (old; nightlies since), MIT | Cargo, Rust | its own `window` crate with a Wayland backend, OpenGL or WebGPU | large dependency tree; **to check** | High |
| foot (now) | packaged (`foot 1.27.0+ios5`) | | | | done |

Notes: the GL claims for ghostty and kitty are from memory and marked **to check** before any
work; everything else in the table was read from the sources (Luciole v1.1.0 tarball and
`PACKAGING.md`, the Noctalia v5.6.0 tree) or GitHub's API on 2026-12-09. Build order is
question 21.

## Session 7 (2026-12-09): app volume on connect, sysintd echo, Wi-Fi/Bluetooth probe, Luciole

Owner answers acted on: 13 (nothing to do), 23, 24, 22 (probe only), 21 (Luciole first).

| Package | Version | What |
|---|---|---|
| com.max.xios | 0.2.2+ios32 | sends the current iPad volume when the attached desktop's sysintd link (re)connects (23) |
| xios-session-stubs | 0.2.14+ios10 | xios-sysintd drops a desktop volume request that repeats the percent it applied in the last second (24) |
| luciole | 1.1.0+ios1 (new) | Noctalia's file manager; see below |

### 23. Volume on connect (com.max.xios 0.2.2+ios32, installed)

`SysIntClient.c` sets a flag when the sysintd link connects; `sysint_poll_connected` reports it
once (and also drives the lazy connect). `SysIntLink` turns it into a `.connected` event, and
`SystemIntegration.handle` answers it, for the attached link only and only while the app is
active, with `sendVolume` of `AVAudioSession.outputVolume` read at that moment. Nothing stored is
replayed, so the old stale-replay bug stays fixed.

Tested on the iPad: a relaunch of the app that re-attached the owner's KDE desktop logged
`XIOS sysint connected: sending outputVolume=0.000000 muted=0`, and KDE's sysintd applied it.
**Not tested:** the case the fix is for, a fresh niri slot attached in the app (the sink
should start at the iPad volume instead of 100 %). The owner was using KDE in the app, so I did
not attach a niri slot over it. Before the fix, in an unattached niri slot, the reproduction
was as described: sink 1.00, iPad 0.25.

### 24. sysintd drops its own echo (xios-session-stubs 0.2.14+ios10, installed)

`apply_volume` records the percent it set with `pactl` and when. A `TO_DEVICE` request for that
same percent within `VOLUME_ECHO_MS` (1000 ms) is logged and dropped; anything else is
relayed as before.

Tested end to end in a niri test slot (KDE untouched): a Python client sent the slot's sysintd an
app-style volume record of 25 %; sysintd ran `pactl` on pipewire-pulse, module-xios echoed
16384/65535 back after 82 ms, and sysintd logged `desktop volume 16384/65535 is the echo of 25%
applied 82 ms ago, dropped`. A real desktop change (`wpctl set-volume 0.40`) went through:
`desktop volume -> device 26214/65535`. The owner's KDE slot still runs the old sysintd, from
before the install; it picks up ios10 at its next start.

### Found: the shared PulseAudio's volume requests go to the newest slot (question 25)

KDE's PulseAudio is one shared daemon, and its `module-xios-sink` sends desktop volume requests
to `/var/jb/tmp/xios-sysint.sock`. `xs_publish_default_sysint_link` (xios-session-lib.sh)
points that link at the slot that came up last, replacing a link that already points at a live
slot. While my niri test slot ran, every KDE echo went to the niri slot's sysintd (seen: an iPad
volume change made the niri slot's sysintd relay `desktop volume -> device 9830`), so the KDE
volume slider could not reach the iPad. Stopping the niri slot moved the link back to KDE's
sysintd. Not changed; question 25.

### 22. Wi-Fi and Bluetooth: what a jailbroken process can do (probe, nothing built)

Probe `x11/linux-build/probes-ios-platform/wifi-bt.c`, results
`wifi-bt-results-2026-12-09.txt` (network and device names masked). Private APIs reached with
`dlsym` (MobileWiFi's C API) and the ObjC runtime (BluetoothManager). The entitlement sets came
from the iPad's own Settings app and SpringBoard (`ldid -e`): both hold
`com.apple.wifi.manager-access`, `com.apple.private.corewifi.internal` and
`com.apple.bluetooth.system`.

| What | Result |
|---|---|
| No entitlements, even as root | MobileWiFi: no devices, power 0; BluetoothManager: available 0, nothing listed |
| Wi-Fi power state | `WiFiManagerClientGetPower`/`WiFiDeviceClientGetPower`, and the manager property `AllowEnable` (CFNumber) |
| Wi-Fi on/off | **`WiFiManagerClientSetProperty(AllowEnable, 0/1)`** works (both getters follow). `WiFiManagerClientSetPower` and `WiFiDeviceClientSetPower` are accepted and do nothing, even as root with the full set |
| Current network | `WiFiDeviceClientCopyCurrentNetwork`: a 68-key record (SSID, BSSID, RSSI, NOISE, CHANNEL, RSN_IE, ...) |
| Known networks | `WiFiManagerClientCopyNetworks`: 35 |
| Scan | `WiFiDeviceClientScanAsync`: 11-16 networks in a few seconds, 29-key records incl. `ScaledRSSI`, `Strength` |
| Join | `WiFiDeviceClientDisassociate`, then `WiFiDeviceClientAssociateAsync` on the scanned known network: callback error 0, connected again |
| Bluetooth | power read and `setPowered:`/`setEnabled:` off and on; 9 paired devices (name, paired, connected, major class); discovery (`setDeviceScanningEnabled:`, 1 device in 8 s); `batteryLevel` exists but read -1 (nothing connected) |
| Who | all of the above works **as mobile** with only `com.apple.wifi.manager-access` (Wi-Fi) and `com.apple.bluetooth.system` (Bluetooth) |
| Not tried | joining an unknown network with a password, forgetting a network, pairing a new Bluetooth device |

The Wi-Fi power and join runs cut SSH, so they ran detached (`nohup`, the iPad has no `setsid`)
and turned Wi-Fi back on themselves; every run ended with Wi-Fi on and connected. Bluetooth was
toggled off and on with nothing connected. The proposal built on this is question 26.

### 21. Luciole 1.1.0+ios1

Recipe `x11/linux-build/recipes/luciole.mk` (GitHub tag archive, sha256 `cb87975e...665cb`
fetched 2026-12-09; added to Procursus `.xios_targets.txt`), control and changelog in
`build_info/`, patches `x11/ports/luciole/patches/` (scratch git tree with one commit per patch:
`~/.cache/xios-luciole-work/work`, `mkpatches.sh` regenerates the series from it with the headers
in `hdr/`, `nj.sh` syncs the tree into build_work and runs `ninja -k 0` with the environment
cross-pkg-config needs). Built like Noctalia: libc++ 23 headers, deployment target 16.3, control
`Depends: firmware (>= 16.3), ...`; xios-compat socket/pipe2/memfd headers force-included;
`-Dwerror=false` (upstream builds with `-Werror` on GCC only). `make rebuild-luciole-package`
from a fresh extract and the series builds it (checked); `scan-deb-links.py --only luciole`
reports no gaps. Installed on the iPad from the LAN repo.

| Patch | What |
|---|---|
| 0001 | the `lib/` parts of Noctalia 0001, 0002, 0004, 0005, 0006 (Luciole carries Noctalia's UI library), unchanged |
| 0002 | Darwin link flags; meson options `posix_acl` and `udisks` (default on): off, the ACL editors report every item unsupported and no ACL is read or written; a busy unmount goes straight to pkexec |
| 0003 | `compat/luciole-compat.h` (force-included) and `compat/darwin/` stand-in headers, plus per-file fixes: details in the patch header |

What the owner asked for, and what was done:
- **UDisks2 and the POSIX.1e ACL editor**: compiled out (0002).
- **renameat2 -> renamex_np**: `renameatx_np` (the `*at` form of `renamex_np`) with `RENAME_EXCL`
  and `RENAME_SWAP`; both work on the iPad's APFS (probe `darwin-fd-handles.c`).
- **FICLONE / copy_file_range -> clonefile / copyfile: not mapped as asked.** Luciole clones into
  an output file it has already opened (`ioctl(out, FICLONE, in)`), and Darwin can only clone into
  a new name (`clonefile`, `fclonefileat`; the probe confirms it refuses an existing name). So the
  ioctl answers ENOTTY and `copy_file_range` ENOSYS, and the copy uses Luciole's own chunked loop
  (progress, pacing and cancel kept). `fcopyfile` was not used: it copies the whole file in one
  call, without progress or cancel. A real APFS clone needs the copy to create the file by
  `fclonefileat` at its staging name: question 28.
- **GVfs**: not built and not installed. Luciole's trash is its own freedesktop trash (no GVfs
  needed: tested below). Remote places (SFTP, SMB, WebDAV) would need GVfs; not asked about yet,
  since copying does not work locally either.
- Beyond the list: libc++ 23 has neither `std::move_only_function` nor
  `std::atomic<std::shared_ptr>` (stand-ins, inert once libc++ has them); `O_PATH` (stand-in
  from the probe: `O_RDONLY|O_SYMLINK` for items, `O_RDONLY` for directories; items without read
  permission cannot be pinned); `/proc/self/fd/N` paths at ten sites (`fcntl(F_GETPATH)` on
  Darwin; **iOS has no `/dev/fd` either**, probe and online check below); `getdents64`
  (`__getdirentries64`, checked on the iPad); `statx` on `fstatat`; xattr arity; CPU affinity and
  `PR_SET_PDEATHSIG` dropped (helpers keep running if Luciole crashes).

**Tested on the iPad (2026-12-09, a niri slot started over ssh and never attached; the screen
was off; driven with `iosc-input-test` on the slot's iosc socket, checked with grim and `ls`):**
- Starts as mobile on niri's display, draws through the iosc shim (ANGLE Metal, OpenGL ES 3.0):
  places (Home, Desktop, Trash), the File System drive, the folder listing with types, sizes and
  dates, the preview pane.
- **Browse**: Down + Return opened `docs`, Alt+Up went back. Works.
- **Rename**: F2, Ctrl+A, typing, Return renamed `alpha.txt` to `gamma.txt` on disk. Works.
- **Delete to trash**: Delete moved `gamma.txt` to `~/.local/share/Trash/files` with a correct
  `info/gamma.txt.trashinfo` (Path, DeletionDate). Works.
- **Copy**: **fails.** Ctrl+C on `docs/inner.txt`, Alt+Up, Ctrl+V created nothing, and the log
  says nothing. A warning icon appeared in the toolbar (not opened). Not diagnosed: it may be
  the clipboard (Luciole copies through the Wayland selection; niri's data device with a
  nested backend is untested) or the transfer job (it pins items through the new `O_PATH`
  stand-in and `procFdPath`). Next step: the same paste from the context menu, and the job's
  error text from the warning icon.
- **Folder totals fail**: the details pane says "Partial result · Size unknown · 0 files" for
  `docs`, and folders show "≥ 0 bytes". `__getdirentries64` itself lists the folder correctly
  (checked with a small program on the iPad), so the failure is elsewhere in the totals walk.
- **Open**: not tested (Return on a file runs its default application).
- Not looked at: thumbnails and previews (their helpers still use `/proc/self/exe` and hand
  `/proc/self/fd/3` to child processes), archives, bookmarks, the file-chooser portal.
- `xios-niri` is **not** changed yet: question 29.
- Both Luciole and Noctalia carry two `LC_RPATH`s pointing into the build host's `build_base`
  (PACK warns); harmless on the device (the paths don't exist there) but worth a recipe fix.

**alacritty and ghostty: not started** (stopped at a clean point after Luciole).

Scratch (safe to delete when done): `~/.cache/xios-s7` (device scripts, probe binaries and their
raw output, no screenshots), `~/.cache/xios-luciole-work` (source, the patch tree, build logs).

## Session 8 (2026-12-09/10): Luciole fixed, APFS clones, the shared volume link, wiki facts

Owner answers acted on: 25 (a), 27, 28, 29, and the request to fix Luciole.

| Package | Version | What |
|---|---|---|
| luciole | 1.1.0+ios2 | copy/paste, clones, helpers, archives, settings saves (patches 0003 amended, 0004 new) |
| libglib2.0-0 (+ -bin, -dev, -dev-bin) | 2.78.0+ios3 | sub-second file times on Darwin (backport of GLib 9222f717); new port dir `x11/ports/glib2.0` |
| desktop-file-utils | 0.29+ios1 (new) | `update-desktop-database` + a dpkg file trigger on share/applications |
| xios-session | 1.0.86-46 | the default sysint link stays on a running KDE/GNOME; niri never publishes it (25) |
| xios-niri | 0.1.3 | `Recommends: luciole (>= 1.1.0+ios2)` (29); needs xios-session 1.0.86-46 |

All installed on the iPad from the LAN repo. Wiki: three facts added (27, below).

### Luciole: what was broken, and why

Tested each time in my own niri slot started over ssh (never attached; the owner's KDE ran in the app),
driven with `iosc-input-test` on the slot's input socket, checked with grim and on disk.

1. **Copy did nothing: the FICLONE stand-in.** The clipboard was fine (Wayland selection on niri
   works); the status bar said `inner.txt: Could not clone source: Bad address`. Session 7's
   `compat/darwin/linux/fs.h` defined `FICLONE` with Darwin's `_IOW`, which on Darwin is `IOC_IN`:
   XNU copied 4 bytes in from the address given (the input descriptor's number) and failed EFAULT
   before any driver saw the request, and EFAULT is not one of Luciole's "unsupported" errors. Fix
   (0003): no `FICLONE` on Darwin; `transfer_copy.cpp` skips the clone step `#ifndef FICLONE`.
2. **APFS clones (answer 28, new patch 0004).** `copyFile` first tries `fclonefileat()` of the pinned
   source at the staging name (the name it would create with `O_CREAT|O_EXCL`), sets it 0600 like a
   created file, opens it for the metadata and close steps, and counts its size as copied. EXDEV
   (another volume), ENOTSUP (not APFS; not retried in that job) and the other "does not apply" errors
   fall back to the chunked copy. On the iPad: 1 GiB and 512 MiB files cloned at once, free space
   unchanged (0 and 36 KiB), mode 0444 kept, contents identical; a 1 GiB copy from `/var/jb` (preboot
   volume, disk1s5) to `/var/jb/tmp` (= `/private/var/tmp`, data volume, disk1s2) took the chunked path,
   about 2 s, identical.
3. **Folder totals "Partial result · 0 files": GLib.** Properties said "A selected item changed".
   Luciole compares the folder's etag and change time from its own stat-based listing with a fresh
   `g_file_query_info()`; on iOS GLib reported every time with 0 ns (`1796854976:0:0` against
   `1796854976:236660:236660707`). GLib 2.78 reads nanoseconds from `st_mtim.tv_nsec` or
   `st_mtimensec`; Darwin has `st_mtimespec`, so all of GLib's `time::*-nsec` and etags lost the
   sub-second part. Fixed at that layer: backport of GLib commit 9222f717 (first in 2.87.0),
   `x11/ports/glib2.0/patches/0001-glocalfileinfo-macos-nsec.patch`. The series also lists
   Procursus's own `paths.diff`: creating the port directory made `sync-procursus.py` delete it from
   `build_patch/glib2.0` as unlisted (restored with `git checkout` in Procursus, then kept by listing
   it). This GLib build also picked up the pending `-Dlibelf=disabled` recipe edit of 2026-12-07
   (same effect as the old `sed` on config.h; the four debs ship the same files as +ios2).
4. **Open found no application: no mimeinfo.cache.** `file-launch ... GIO completion (handler lookup
   failed)`. GLib's GDesktopAppInfo maps MIME types to applications only through
   `share/applications/mimeinfo.cache` (and mimeapps.list), never by reading `MimeType=` itself, and
   nothing on the iPad wrote that cache: desktop-file-utils was not packaged, and the `command -v
   update-desktop-database` lines in other postinsts were silently skipped. New recipe
   `desktop-file-utils.mk` (0.29, freedesktop.org tarball), with a postinst and a file trigger
   (`interest-noawait /var/jb/usr/share/applications`) as on Debian; the trigger fired on the next
   installs. Now `text/plain` opens `micro` in foot (first in the cache: question 31).
5. **Thumbnails, image metadata, highlighting and 7z: helpers.** Every helper got `/proc/self/exe` or
   `/proc/self/fd/3` (neither exists on iOS) and, for thumbnails, a `RLIMIT_DATA` cap that iOS
   refuses with EINVAL for every finite value (measured with `ulimit -d` as mobile: soft, hard, 768 MiB,
   8 GB), so `childSetup` exited 1 before exec. Fixes (0003): `childProcPaths()` in `fs/posix_fd`
   names both arguments on Darwin (`_NSGetExecutablePath`, `F_GETPATH`) in both launchers; no
   `RLIMIT_DATA` cap on Darwin (lost: helpers are not memory-capped); the metadata worker names its
   own fd 3 the same way.
6. **Highlighted previews and 7z output: memfd.** xios-compat's `memfd_create` is POSIX shm, which
   Darwin can't `read`/`write`/`pread` or `ftruncate` twice; Luciole used it for bat's input and
   output and 7z's output. New `luciole_file_memfd()` (compat header): an unlinked file in
   `$XDG_RUNTIME_DIR` (else `$TMPDIR`, else `@MEMO_PREFIX@/tmp`); bat's input is a named private file
   there while bat runs. The drag icon keeps shm (mmap only).
7. **Archives: "A UTF-8 archive locale is unavailable".** iOS has one UTF-8 ctype locale, named
   `UTF-8`; `C.UTF-8` and `en_US.UTF-8` fail (probe `~/.cache/xios-s8/probe/loc.c`, not in the repo
   yet: question 30). Fallback to `UTF-8`, and `LC_ALL=UTF-8` for the 7z child on Darwin.
8. **Settings saves failed** ("settings.toml: cannot inspect base configuration"): libc++'s
   `std::filesystem::equivalent` reports a missing file as `errc::not_supported` (libc++
   `operations.cpp` `__equivalent`), libstdc++ as `no_such_file_or_directory`, which is all Luciole
   accepted; without a config.toml every save failed. Both are now accepted.

**Passed on the iPad (installed 1.1.0+ios2, final run in a fresh slot):** copy/paste of a file
(Ctrl+C / Ctrl+V), of a folder tree, and of 300 MiB (byte-identical), conflict dialog (Keep Both);
APFS clone and the cross-volume fallback (above); folder totals (`docs`: "11 bytes · 2 files · 1
folder", sizes in the list); Open (Return on a .txt runs micro in foot); JPEG and PNG thumbnails, the
image preview with format and pixel size; text and C previews with bat colours; a 7z listing ("2
files · 2 folders") and Extract Here; drag and drop onto a folder (drop menu, Copy Here); settings
saved (`view_mode`).
**Not tested:** video, audio and PDF thumbnails (ffmpeg and pdftoppm are not installed); installed
`.thumbnailer` entries (need bubblewrap, absent on iOS; Luciole says so); dragging to or from
another application; cut/paste (move) by keyboard; the trash restore; the file-chooser portal.
**Seen, not fixed:** after the drag test the drop-target row kept its pink highlight; the
build-host `LC_RPATH`s are still in Luciole and Noctalia (PACK warns).

### 25. The shared volume link (xios-session 1.0.86-46)

`xs_publish_default_sysint_link` now takes the preset: a niri slot returns at once; any other slot
replaces `/var/jb/tmp/xios-sysint.sock` only if it is missing, dangling, or names a socket that no
registry entry in state `up`/`compositor-only` owns (`xs_sysint_socket_live`). When a slot stops,
`xs_relink_default_sysint` skips niri entries. Host test of six cases (KDE first, niri after, GNOME
while KDE live, KDE stopped, only niri left, dead link) as expected; the existing session shell tests
pass.

On the iPad (the owner allowed restarting KDE): before the install the link pointed at my niri test
slot (the bug). I stopped my niri slot (the link went back to KDE), stopped and restarted the KDE slot
`kde-473f` through xios-session with ioscd's parameters (1180x820, dpi 176, same slot name), so KDE
now runs xios-session 1.0.86-46 and the sysintd of stubs +ios10. Then a niri slot next to it: the link
stayed on KDE; `pactl set-sink-volume xios 37%` on KDE's PulseAudio reached KDE's sysintd (`desktop
volume -> device 24248/65535`) and nothing reached niri's. **Not checked:** the last hop to the iPad's
own volume: the iPad was locked, the app had no link (`0 clients`), and `icli` answers
`device_locked`. The sink was put back to 0 % (its value before).

### 27. Wiki facts added

- `filesystem-and-users.md`: "No `/dev/fd`, no `/dev/stdin`, no `/proc`" (probe
  `darwin-fd-handles`, `ls` as root, Synacktiv's Hexacon 2023 slides);
  "No `O_PATH`: pinning an item without reading it" (probe; XNU `bsd/sys/fcntl.h` at
  xnu-8796.141.3; Apple's open(2)).
- `libsystem-and-frameworks.md`: "Private frameworks: MobileWiFi and BluetoothManager need one
  entitlement each" (probe `wifi-bt`; a 2024 jailbreak write-up using the same two entitlements and
  `AllowEnable`, and rpcclient's Wi-Fi module using `AllowEnable`; `SetPower` being ignored rests on the
  probe alone, and the page says so).
- README: two symptom rows and the page descriptions.

Scratch (safe to delete when done): `~/.cache/xios-s8` (device scripts, probe, web copies, build
logs), `~/.cache/xios-luciole-work` (the Luciole patch tree; `hdr/0004-darwin-apfs-clone.txt` added).

## Session 9 (2026-12-10): output scale, translucent windows, default apps, Wi-Fi join, wiki facts

Owner answers acted on: 30, 31, 32, 33 (nothing to do), 26 (the probe), and three new bugs. The
answers themselves are under "Answers of 2026-12-10".

| Package | Version | What |
|---|---|---|
| niri | 26.04+ios6 | output "iosc" defaults to the host's buffer scale (2); window rule `draw-border-with-background false` in the Xios default config |
| xios-desktop-defaults | 1.1.20 | `Depends: desktop-file-utils` (32); `/var/jb/etc/xdg/niri-mimeapps.list` (31) |

Both installed on the iPad from the LAN repo. Sources: `x11/ports/niri/patches/0004` (regenerated
with `~/.cache/xios-niri-work/s6/mk0004.sh`, header extended) and `0005` (regenerated against
pristine, header extended), `recipes/niri.mk`, `build_info/niri.changelog`;
`recipes/xios-desktop-defaults.mk`, `build_info/xios-desktop-defaults.{control,changelog}`, new
`x11/packages/xios-desktop-defaults/var/jb/etc/xdg/niri-mimeapps.list`. Probes: `wifi-bt.c`
(new modes), new `rlimit-data.c`, `utf8-locale.c` and their results. Wiki: five facts (below).

Testing was in my own niri slot `q9`, started over ssh and never attached. The owner was in their own
niri slot when I started, and switched to KDE (with Firefox) during the session; neither was touched.
Installing niri +ios6 replaced `/var/jb/etc/niri/config.kdl`, which a running niri reloads: the
window-rule fix reaches a running niri at once, the scale fix only after a restart of the desktop.

### 1. Text in Noctalia too small: niri ran the iPad at scale 1

`niri msg outputs` in the owner's slot: `Logical size: 2360x1640`, `Scale: 1`, physical size
624x434 mm. KDE runs the same screen at 2 (`run-kde-plasma.sh`: the Xios app's Desktop Scale, or
auto = short edge / 820 = 2). niri took no scale from its host: with nothing in the config it
guesses from the physical size, and iosc reports millimetres computed at 96 dpi of framebuffer
pixels (`output_px_to_mm` in `iosc_internal.h`), so niri saw a 30-inch 96-dpi monitor and chose 1.
Noctalia (which does follow fractional scale: its log shows `wl_scale=1
detected_fractional_scale=1.000 logical=2360x1640`) then drew everything at half the size KDE does.

- Checked first by hand: `niri msg output iosc scale 2` in my slot made the bar, the hotkey
  overlay and later windows twice as large, sharp (grim).
- **Fix (patch 0004):** the iosc backend stores the host window's buffer scale in the output
  (`IoscDefaultScale`), and niri's two places that guess a scale (`add_output`,
  `reload_output_config`) take it through a new `default_output_scale()` when the config sets
  none; a change of the host's scale reapplies it. A scale in the config still wins (niri
  reloads it live). I did not change iosc's millimetres: KWin, Mutter and every client read them
  too.
- **Tested with the package:** after installing +ios6, a fresh slot reports `Logical size:
  1180x820`, `Scale: 2` (grim: bar and windows at KDE's size).
- **"Changing the setting doesn't help":** Noctalia's settings do work. In my slot, with a private
  config and state directory (a second Noctalia instance, so the owner's settings were never
  touched): Settings > Appearance > Accessibility > Font Scale moved by dragging its slider to 1.5
  wrote `[accessibility] font_scale = 1.5` to `settings.toml`, Noctalia logged `shell font ...
  text scale 1.50` and the bar text grew at once (grim). Writing the file by hand reloads too.
  Two things probably made it look broken: at scale 1 everything is so small that a change is
  hard to see, and **UI Scale** (`ui_scale`) scales panels, dialogs, the OSD, notifications and
  the settings window but not the bar, while **Font Scale** is the one that reaches the bar's
  text. The owner's own `settings.toml` (dated 2026-12-09 16:16) has no `[accessibility]` entry,
  so whatever was changed was not saved there: if it was the Xios app's "KDE Desktop Scale", that
  setting is KDE's only (question 34).

### 2. Luciole at 50% opacity showed light blue: niri's focus ring behind the window

Reproduced in my slot with the owner's Luciole settings (`background_opacity = 0.51`), and with
`foot -o colors.alpha=0.5`: whichever of the two was **focused** showed a flat light-blue fill;
the unfocused one showed the wallpaper through it correctly. So alpha, premultiplication, the
IOSurface format and iosc's clear colour were all fine. niri draws the focus ring (and border) of
a window with client-side decorations as a solid rectangle **behind** the window (upstream
behaviour, documented in its default config: "they will show up through semitransparent
windows"), and the default active ring colour is light blue. Noctalia's panels are layer-shell
surfaces with no focus ring, and were not affected.

**Fix (patch 0005):** a global window rule `draw-border-with-background false` in the Xios default
config, so the ring is drawn around the window. Tested with the package: focused Luciole and
focused translucent foot both show the wallpaper (grim). A user config that sets the rule back
to `true` restores upstream's look. The owner has no `~/.config/niri/config.kdl`, so the shipped
config applies.

### 3. Default applications (answers 31 and 32)

Before: `gio mime image/png` answered `dev.noctalia.Noctalia.Annotator.desktop` (Noctalia's
screenshot annotator comes first alphabetically), so double-clicking a PNG or JPEG did **not**
open swayimg; `application/pdf` had no application at all. Text opened micro.

- **PDF viewers checked:** installed on the iPad: only **Firefox 161** (pdf.js); its
  `firefox.desktop` does not list `application/pdf`. Packaged in the LAN repo but not installed:
  **Papers** 46.2+ios2 (GNOME, GTK4), **zathura** 0.5.12+ios1 with **zathura-pdf-poppler**
  0.3.3+ios1, **Okular** 26.08.1+ios3 (KDE, large). Not packaged: Evince, mupdf.
- **Choice: Firefox**, the one that needs nothing new. Tested: `firefox file.pdf` in my niri slot
  rendered a test PDF in pdf.js (grim); then `gio open file.pdf` started Firefox with it. **Caveat
  found:** when Firefox is already running in another desktop (here the owner's KDE), the new one
  can't reach it and shows "Firefox is already running, but is not responding" (one profile; the
  two desktops have different session buses, so remote-open fails). Inside the desktop where Firefox
  runs, remote-open should hand the PDF to the running window; not tested, to stay out of the
  owner's session. Question 35.
- **`/var/jb/etc/xdg/niri-mimeapps.list`** (xios-desktop-defaults 1.1.20): GLib reads
  `$XDG_CONFIG_DIRS/<desktop>-mimeapps.list` only while `XDG_CURRENT_DESKTOP` is that desktop
  (`run-niri-session.sh` sets `niri` and puts `/var/jb/etc/xdg` first), so KDE and GNOME are
  unchanged. Defaults: images (png, jpeg, gif, webp, bmp, tiff, avif, heif, jxl, svg) -> swayimg,
  `text/plain` -> micro, `application/pdf` -> firefox. A desktop-specific list may not carry
  `[Added Associations]` (GLib warns and ignores it; the spec forbids it), and the default works
  without it. Checked with `gio mime` under `XDG_CURRENT_DESKTOP=niri` (swayimg, micro, firefox)
  and `=KDE` (unchanged: Annotator, micro, none); then in my slot `gio open test.png` ran
  `swayimg`, `gio open test.pdf` ran Firefox. Luciole's Open uses the same GIO lookup. A user's
  "Always use" choice goes to `~/.config/mimeapps.list` and wins.
- **32:** xios-desktop-defaults now `Depends: desktop-file-utils`; its postinst already ran
  `update-desktop-database` when present. Installed: both upgraded together, no other change.

### 4. Wi-Fi: joining a new WPA network and forgetting it (question 26)

New modes in `probes-ios-platform/wifi-bt.c`: `wifi-find`, `wifi-forget`, `wifi-join`,
`wifi-home` (Wi-Fi on, then rejoin the strongest known network that is not the test one, only
if the current network is the test one or none), `wifi-sequence`. The test network's name and
password come only from the environment (`XIOS_PROBE_SSID`, `XIOS_PROBE_PSK`; the probe unsets
the password at start); the output prints the test network as `[test]` and never the password.
The sequence first checks that the network is in range and stops before changing anything if not
(two earlier checks that night did not see the hotspot). Each run went detached (`nohup`, as
mobile) with a second detached watchdog running `wifi-home` at +4 and +6 minutes, so the iPad would
go back to its usual network even if ssh died. Results: `wifi-join-results-2026-12-10.txt`
(checked to contain neither the network's name nor its password).

| Step | Result |
|---|---|
| Forget the owner's saved entry (`WiFiManagerClientRemoveNetwork`) | **works**: known networks 35 -> 34, no entry left. The function's return value is garbage (treat it as void) |
| Join with a password (`WiFiNetworkSetPassword` on the scanned network, then `WiFiDeviceClientAssociateAsync`) | **works**: callback error 0, current network = the hotspot within seconds |
| Is that join remembered? | **No**: the known list still had no entry for it, 5 s later and after 15 s connected |
| Remember it (`WiFiManagerClientAddNetwork` after the join, run 2) | **works**: known 34 -> 35 |
| Forget it while connected to it | **works** (35 -> 34), and iOS moved back to the usual network by itself; `wifi-home` found nothing to do |
| Back home | Both runs ended on the usual network; the watchdogs (four runs) all reported "nothing to do"; ssh over Tailscale reached the iPad throughout and after |

The whole sequence takes under a minute. Not tested: whether an entry added with
`WiFiManagerClientAddNetwork` auto-joins later (password stored in the keychain), an open network,
a wrong password (what the callback reports), and enterprise (802.1X) networks.

**The owner's hotspot entry is gone from the iPad's known networks** (run 1 forgot it, run 2 added
and forgot it again, as asked). Re-add it in Settings > Wi-Fi when you next use it.

### 5. Wiki facts (answer 30)

Probes and results in `probes-ios-platform/` (README rows added): `rlimit-data.c` and
`utf8-locale.c` (results 2026-12-10, as mobile and as root). Facts added, each checked online:

- `platform-basics.md`: "`RLIMIT_DATA` and `RLIMIT_AS` can't be set below what is already mapped".
  The online check changed the fact: XNU's `dosetrlimit` returns EINVAL when the VM map is already
  larger than the requested limit, and the probe shows why every ordinary cap fails: an iOS
  process starts with a 434,846 MiB virtual size. 1 TiB and 64 TiB caps are accepted.
  `RLIMIT_RSS` is an alias of `RLIMIT_AS` on Darwin. Root changes nothing.
- `c-and-cxx-libraries.md`: "The only UTF-8 locale is named `UTF-8`" (probe; Apple Libc
  `setrunelocale.c`/`setlocale.c`); "`std::filesystem::equivalent` reports a missing file as
  `not_supported`" (libc++ `operations.cpp`).
- `filesystem-and-users.md`: "File times have nanoseconds, in `st_mtimespec`; GLib before 2.87
  drops them" (GLib commit 9222f717; the iOS 16 SDK has no `st_mtim` at all).
- `platform-basics.md`: "Default applications need `mimeinfo.cache`" (GLib `gdesktopappinfo.c`,
  the freedesktop MIME Applications spec; includes the desktop-specific list rule found above).
- README: five symptom rows, page descriptions.

### Notes

- Sync script: the lead fixed `x11/tools/sync-procursus.py` (2026-12-10): it no longer deletes
  Procursus's own git-tracked `build_patch` files that a port's `series` doesn't list; it warns
  instead (the GLib `paths.diff` case of Session 8). Nothing to do here.
- niri shows its hotkey overlay at every start, and in my slot keys sent with `iosc-input-test`
  (Escape, Shift) did not dismiss it while another surface had focus. Not looked into.
- Test files on the iPad (`/var/jb/var/mobile/tmp`: probes, test PDF/PNG, the private Noctalia
  config, the test mimeapps list) were deleted; screenshots deleted on both sides.

Scratch (safe to delete when done): `~/.cache/xios-s9` (device scripts, patch drafts, build logs;
no screenshots kept).

## Session 10 (2026-12-10): one Desktop Scale for every desktop, Papers, the NetworkManager bridge

Owner answers acted on: 34 (Desktop Scale for all desktops, renamed), 35 (Papers, decided by the
owner through the lead), 26 and 36 (build the Wi-Fi/Bluetooth bridge for KDE, GNOME and niri;
remember joined networks).

| Package | Version | What |
|---|---|---|
| com.max.xios | 0.2.2+ios33..35 | Settings > "Desktop Scale" (was "KDE Desktop Scale"); restart rows for KDE, GNOME and niri; notes fit on one line (+ios34, +ios35) |
| niri | 26.04+ios7 | `XIOS_DESKTOP_SCALE` (1-4) is the "iosc" output's default scale; a scale in the niri config still wins |
| libmutter-14-0 | 46.0+ios25 | iOS backend: `XIOS_DESKTOP_SCALE` is the logical monitor scale, snapped to a scale Mutter supports (whole scales in its physical layout mode: 1.5 -> 2) |
| xios-session | 1.0.86-47, -48 | run-niri-session.sh passes the setting to niri (-47); `resize` (the app's "Restart ... to Apply") accepts niri (-48) |
| xios-session-stubs | 0.2.14+ios11 | launch-gnome-session.sh passes the setting to GNOME |
| xios-desktop-defaults | 1.1.21 | niri default for PDFs: Papers |
| xios-niri | 0.1.4 | Recommends papers; Depends niri >= +ios7, xios-session >= -48 |

All installed on the iPad from the LAN repo (Papers 46.2+ios2 too).

### 1. Desktop Scale for every desktop (answer 34)

The setting was already stored outside anything KDE-named: `/var/jb/var/mobile/.config/xios/scale`
(`scale=auto` or `scale=<1..4>`), written by the app (`DesktopScale.swift`) and read by
`run-kde-plasma.sh` (`kde_resolve_output_scale`). So the "migration" is keeping that file: the
owner's 1.5 carried over untouched (checked before and after). What changed:

- **App:** the section is "Desktop Scale"; one "Restart <desktop> to Apply" row per running KDE,
  GNOME or niri desktop (`DesktopScale.scaledPresets`). The size in the note is still KDE's (KDE
  keeps an 80-point inset). Form notes show one line on the iPad (the label is not wrapping), so
  the text is split into two short notes; the first one can still lose its last words at some
  widths.
- **niri:** `run-niri-session.sh` reads the file and exports `XIOS_DESKTOP_SCALE`; patch 0004's
  iosc backend uses it for `IoscDefaultScale` (the default when the config sets none), else the
  host's buffer scale (2) as before. Auto gives 2 on this iPad, like KDE's auto.
- **GNOME:** `launch-gnome-session.sh` exports `XIOS_DESKTOP_SCALE`;
  `meta-monitor-manager-ios.c` returns it from `calculate_monitor_mode_scale`, snapped to the
  closest of `meta_monitor_calculate_supported_scales` (ties go up). Mutter runs in its physical
  layout mode (the `scale-monitor-framebuffer` experimental feature is off), where only whole
  scales exist, so 1.5 becomes 2 and 2.5 becomes 3. Question 37.
- **Found on the way:** `xios-session resize` (what the app's restart rows call) refused niri
  ("cannot resize unknown active session 'niri'") and left the slot's status at "resize failed";
  fixed in -48.

Tested on the iPad (my slots `r10` niri and `g10` GNOME, the owner's KDE `kde-0fbf` untouched):
- niri at the owner's 1.5: `niri msg outputs` Logical size 1573x1093, Scale 1.5; grim showed the
  smaller UI. In the app (icli taps), chose 2, then "Restart niri to Apply" (after -48): Scale 2,
  1180x820, grim at KDE's size. Chose 1.5 again and restarted from the app: Scale 1.5. The file
  ends at the owner's `scale=1.5`.
- GNOME with `scale=3` written for the start (the owner's value restored right after):
  `org.gnome.Mutter.DisplayConfig.GetCurrentState` reports the logical monitor at scale 3.0;
  the attached desktop's top bar was at 3x (icli). Mutter has no wlr-screencopy, so grim does not
  work on GNOME.

### 2. Papers for PDFs (answer 35)

Installed papers 46.2+ios2 (with libpoppler-glib8 and libexempi8). In my niri slot `papers t.pdf`
rendered a test PDF (grim). Then `niri-mimeapps.list` got `application/pdf=org.gnome.Papers.desktop`
(xios-desktop-defaults 1.1.21), xios-niri 0.1.4 Recommends papers; after installing both,
`gio mime application/pdf` under `XDG_CURRENT_DESKTOP=niri` answers Papers and `gio open t.pdf`
started Papers with the file (grim). Test files deleted.

### 3. Wi-Fi and Bluetooth bridge: design (answers 26, 36)

**Buses.** All three desktops run their clients against a private session bus and point the
system bus at it (`DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"`): KDE in
`run-kde-plasma.sh` (inner `dbus-run-session`), GNOME in `launch-gnome-session.sh`, niri in
`run-niri-session.sh --inner`. There is no system bus on the iPad. So each desktop needs its own
bridge instance on its own bus, started next to sysintd, as mobile. Today `xios-bluez-stub` is
started only by the GNOME launcher; KDE and niri start none.

**Which clients exist on the iPad today.** None for KDE or GNOME: plasma-nm, networkmanager-qt,
bluedevil and libnm are not built; gnome-shell is built `-Dnetworkmanager=false`,
gnome-settings-daemon `-Dnetwork_manager=false`, gnome-control-center without its network and
Bluetooth panels (`GCC_WITH_BLUETOOTH=0`). bluez-qt and gnome-bluetooth are built. So "Wi-Fi in
KDE and GNOME" is the bridge **plus** new client builds: networkmanager-qt + plasma-nm (KDE), libnm
with its `NM-1.0` typelib + gnome-shell rebuilt with NetworkManager (GNOME Shell's quick settings),
and later the control-center network panel; bluedevil for KDE Bluetooth.

**One Wi-Fi bridge speaking NetworkManager's D-Bus API, not iwd's.** All three clients talk NM:
- **Noctalia 5.6.0** (`src/dbus/network/network_manager_service.cpp`, read): preferred backend
  whenever `org.freedesktop.NetworkManager` has an owner, and it follows `NameOwnerChanged`, so a
  bridge started after Noctalia is picked up. Calls: `Properties.GetAll/Get` on the root
  (`WirelessEnabled`, `State`, `Connectivity`, `PrimaryConnection`, `ActiveConnections`,
  `Devices`), `GetDevices`; per device `GetAll` of `Device` (`DeviceType`, `Interface`, `State`,
  `ActiveConnection`, `Ip4Config`) and `Device.Wireless` (`ActiveAccessPoint`, `LastScan`,
  `AccessPoints`), `GetAccessPoints`, `RequestScan(a{sv})`, `Disconnect`, signal `StateChanged`;
  per AP `GetAll` (`Ssid`, `Strength`, `Frequency`, `Flags`, `WpaFlags`, `RsnFlags`, `Mode`);
  `Settings.ListConnections`, `Settings.Connection.GetSettings/GetAll/Delete/Update2` (to-disk
  after a successful join); `ActivateConnection("/", device, ap)` when a saved profile matches
  the SSID, else `AddAndActivateConnection2(settings with key-mgmt and psk, device, ap,
  {persist: memory})` (fallback `AddAndActivateConnection`), then it watches the active
  connection's `State` and the device's `StateChanged(…, reason)`; `DeactivateConnection`;
  writes `WirelessEnabled`; `IP4Config.AddressData`. It also registers a secret agent.
- **GNOME Shell 46** (`js/ui/status/network.js`, read), through libnm's `NMClient`: libnm reads
  everything through `org.freedesktop.DBus.ObjectManager.GetManagedObjects` on `/org/freedesktop`
  plus `PropertiesChanged`, so every object must be exported there with full property sets.
  Actions: `activate_connection_async`, `add_and_activate_connection_async` with an **empty**
  connection and the AP path (NM completes it, then asks the shell's secret agent,
  `ShellNetworkAgent`, for the password through `SecretAgent.GetSecrets`),
  `deactivate_connection_async`, `request_scan_async`, `check_connectivity_async`, the
  `wireless-enabled` property, `connection.delete`. Security per AP is computed with
  `NM.utils_security_valid(type, device WirelessCapabilities, flags, wpaFlags, rsnFlags)`, so
  `WirelessCapabilities` and the AP flags must be right or the network looks unusable.
- **plasma-nm** (through networkmanager-qt): also ObjectManager-based; it activates, adds and
  activates with the PSK typed in the applet, deactivates, deletes and updates connections,
  requests scans, writes `WirelessEnabled`, reads `GetPermissions`, and its kded module
  registers a secret agent. Not built yet, so its call list is to be confirmed from its source
  when it is built.

So the bridge implements one consistent NM object tree, generated with `gdbus-codegen` from
NetworkManager 1.58.1's own introspection XML (so libnm and networkmanager-qt see every property,
with defaults for the ones we don't fill) and exported through a `GDBusObjectManagerServer` at
`/org/freedesktop`:

| NM object | Backed by (MobileWiFi, as mobile, `com.apple.wifi.manager-access`) |
|---|---|
| `/org/freedesktop/NetworkManager`: `WirelessEnabled` (rw), `State`, `Connectivity`, `PrimaryConnection`, `ActiveConnections`, `Devices`; `GetDevices`, `ActivateConnection`, `AddAndActivateConnection[2]`, `DeactivateConnection`, `GetPermissions` (all "yes"), `CheckConnectivity`, `state` | `AllowEnable` get/set; current network |
| `Devices/1` (`Device` + `Device.Wireless`): type 2, `en0`, `State` 20/30/40-90/100/120 with reason, `AccessPoints`, `ActiveAccessPoint`, `LastScan`, `WirelessCapabilities`, `RequestScan`, `Disconnect` | `WiFiDeviceClientScanAsync`, `CopyCurrentNetwork` (polled every 2 s), `Disassociate`; addresses from `getifaddrs` |
| `AccessPoint/N` (one per BSSID): `Ssid`, `Strength`, `Frequency`, `HwAddress`, `Flags`/`WpaFlags`/`RsnFlags`, `LastSeen` | scan records (`SSID`, `BSSID`, `RSSI`/`ScaledRSSI`, `CHANNEL`, `CHANNEL_FLAGS`, `RSN_IE`/`WPA_IE`, `CAPABILITIES`) |
| `Settings` + `Settings/N` (one per known network): `GetSettings` (id, uuid from the SSID, `802-11-wireless`, `802-11-wireless-security` key-mgmt, no secrets), `Delete`, `Update`/`Update2` (accepted, nothing to store) | `WiFiManagerClientCopyNetworks`; `Delete` -> `WiFiManagerClientRemoveNetwork` |
| `ActiveConnection/N`, `IP4Config/1` | the current association |
| `AgentManager`: `Register[WithCapabilities]`, `Unregister` | remembers each agent's bus name; the bridge calls `SecretAgent.GetSecrets` on it when a secured network has no password |

Joins: a known network -> `WiFiDeviceClientAssociateAsync` on the strongest scan entry with that
SSID. A new network -> the password from the settings (`psk`) or from a secret agent, then
`WiFiNetworkSetPassword` + `AssociateAsync`, and on success `WiFiManagerClientAddNetwork` (answer
36: every join is remembered, whatever `persist` says). A failed join reports device state 120
(failed) with reason 7 (no secrets / wrong password) or 53 (SSID not found), and its unsaved
connection object goes away. Not covered: 802.1X (enterprise) joins, hidden networks, open
networks with captive portals beyond what iOS does itself, VPN, wired, hotspot sharing; the
bridge answers `NotSupported` for those.

Limits to know: iOS auto-joins known networks by itself, so `Disconnect`/`Deactivate` may be
undone at once by iOS (as on the iPad's own Control Centre). Turning Wi-Fi off from a desktop cuts
SSH over the LAN. Every program on the desktop's bus can read the network list (all run as
mobile anyway).

**Bluetooth** (next session unless time allows): extend `xios-bluez-stub` (already BlueZ's
ObjectManager on BluetoothManager): `Battery1` from `batteryLevel`, pairing through the
`AgentManager1` agent, start it in the KDE and niri sessions too, and check bluedevil's,
gnome-bluetooth's and Noctalia's calls against it.

**Packaging.** `xios-nm-bridge` in `xios-session-stubs` (built by `build-session-stubs.sh`, the
generated code from `x11/wayland/nm-introspection/*.xml`), signed with
`com.apple.wifi.manager-access` only, started by all three session scripts next to sysintd.

### 4. Wi-Fi bridge: built, first device runs (answers 26, 36)

Built and installed: `x11/wayland/xios-nm-bridge.c` (C, GDBus, CoreFoundation; MobileWiFi through `dlsym`),
objects generated at build time by `build-session-stubs.sh` from `x11/wayland/nm-introspection/`
(ten XML files copied unchanged from NetworkManager 1.58.1; `Settings.Connection` gets the C name
`SettingsConnection` through `gdbus-codegen --annotate`, because its `Removed` signal and
Settings' `ConnectionRemoved` generated the same enum), entitlements
`x11/wayland/xios-nm-bridge-ent.xml` (`com.apple.wifi.manager-access` only). Packaged in
xios-session-stubs 0.2.14+ios12, started by `launch-gnome-session.sh` (+ios12),
`run-niri-session.sh` and `run-kde-plasma.sh` (xios-session 1.0.86-49); both installed. A fresh
niri slot started the packaged bridge as mobile on its own bus and Noctalia registered with it.
The owner's running KDE gets it at its next start (and has no NM client yet, see the design).

On the iPad (test binary in `/var/jb/var/mobile/tmp`, as mobile, on my niri slot `r10`'s bus):
- `xios-nm-bridge --dump`: 34 known networks with key management (wpa-psk, one wpa-eap, one
  open); a scan's records carry `RSN_IE = { IE_KEY_RSN_AUTHSELS=[2], IE_KEY_RSN_UCIPHERS=[4],
  IE_KEY_RSN_MCIPHER=4, ... }`, as the parser assumed (PSK, CCMP); frequencies from `CHANNEL`
  match the bands.
- Started on the slot's bus, it owned `org.freedesktop.NetworkManager`; Noctalia logged
  "NetworkManager appeared on the bus" and registered its secret agent with the bridge.
  `GetAll` on the root: `WirelessEnabled` true, `State` 70, `Connectivity` 4, one active
  connection. **Noctalia's Network tab** (opened with `noctalia msg panel-open control-center
  network`, grim) showed the iPad's real state: the current network with its IP address,
  signal and band, the Wi-Fi switch on, and the scanned networks with lock icons and signal.
- **Wi-Fi off and on through Noctalia's switch** (taps injected with `iosc-input-test` from a
  detached script): first run 07:33, off worked but on did not, and the iPad stayed offline
  until the owner turned Wi-Fi on by hand at 07:48 (incident below). Second run 07:51, with the
  fixed watchdog armed: off -> `WirelessEnabled` false, `State` 20, device 20, Noctalia "Wi-Fi is
  off"; on -> the bridge logged "client turns Wi-Fi on", rejoined in 2 s, `State` 70, device
  100, Noctalia showed the current network again and rescanned (grim). The bridge also
  followed the owner's manual switch-on at 07:48 (wifid's change, not a client's).

**Incident (2026-12-10 07:33-07:48): Wi-Fi left off, watchdog did nothing.** Two of my mistakes:
1. The watchdog ran (both timers fired, as root, the probe binary had the entitlement), but it
   called `wifi-bt wifi-home`, and the probe refuses every `wifi-*` mode except power/allow/
   devpower/rejoin unless `XIOS_PROBE_SSID` is set: it printed "set XIOS_PROBE_SSID" and exited.
   Session 9 always set that variable; I did not check, and did not dry-run the watchdog.
2. The "on" tap missed: with Wi-Fi off, Noctalia's Wi-Fi card is shorter and its switch sits 11
   points higher, so the second tap at the first tap's position hit nothing.
The owner turned Wi-Fi on by hand. **Fix:** the guard is now `xios-nm-bridge --wifi-home`
(signed with the Wi-Fi entitlement, needs no environment): Wi-Fi on (`AllowEnable` 1), wait up
to 15 s for iOS to rejoin, else scan and join the strongest known network, up to four rounds;
it logs every step with the time and en0's address. The watchdog script runs it at given delays,
started with `xios-setsid nohup` (own session, survives the ssh session), logs to
`/var/jb/var/mobile/tmp/wd.log` and checks after each run that en0 has the home address
(192.168.1.8). Dry test first (Wi-Fi on): it ran detached at +5 s and +15 s and reported "OK:
back on the usual network". That dry test also caught a third trap: a signed binary
overwritten in place by scp (same inode) is killed at exec (`Killed: 9`); delete it before
copying. Then the real toggle ran with the watchdog at +45, +90 and +150 s (all "OK", nothing
to do, since the switch itself brought Wi-Fi back). **Not yet exercised:** the guard's own
re-enable branch with Wi-Fi really off (it uses the same `AllowEnable` call the Session 7 and 9
probes proved). The watchdog script is `~/.cache/xios-s10/dev/watchdog.sh`; copy it into the
repo with the next power test if it should be kept.

Not done this session (next, in this order): joining a known network other than the current one
and Disconnect (both take the iPad off its home network; the guard has to learn to rejoin the
*usual* network, not just any), a password join (question 39), forget, then the KDE and GNOME
clients (question 38), then Bluetooth.

#### Crash after hours, fixed (2026-12-13; owner answers in the session: yes to both)

`xios-nm-bridge` died every few hours (five crash reports 2026-12-10 to 12-13, all in
`scan_cb` → `CFErrorGetCode`): MobileWiFi's scan and associate callbacks pass the error as an
integer, and the first failed periodic scan (error 16 or 0xe00002eb) was dereferenced. Fixed in
`xios-session-stubs` 0.2.14+ios13 (a failed scan is now logged, and a waiting join ends as not
found). The probe `wifi-scan-error.c` showed failures as the raw integer 37 and that MobileWiFi
silently drops a scan started within 0.1 s of the previous one; +ios15 resets a scan with no
callback after 30 s. Owner questions asked and answered the same day:
1. Restart the bridge when it dies? **Yes.** New `xios-respawn` (+ios14) restarts a helper
   that ends with a non-zero status, 2 s later and into the same log (exit 0 = bus gone or a
   real daemon, final; five deaths under 60 s each = give up; TERM/INT/HUP passed on). niri and
   KDE (`xios-session` 1.0.86-56) and GNOME (`launch-gnome-session.sh`) run the bridge under
   it. Tested on the iPad: SIGSEGV in niri and in a KDE test slot restarted it; TERM to the
   wrapper stops both; an unreachable bus exits 0 with no restart; stopping the KDE slot ended
   its wrapper. GNOME only syntax-checked. Not exercised: the bridge's own failed-scan path (a
   second process's scan does not make the bridge's fail).
2. Add the callback fact to the iOS wiki? **Yes:** `libsystem-and-frameworks.md`, with
   `wifi-scan-error-results-2026-12-13.txt`. `wifi-bt.c` had the same wrong prototype; fixed.

## Session 11 (2026-12-10): PDF and video thumbnails (question 41)

| Package | Version | What |
|---|---|---|
| poppler (libpoppler154, -glib8, -dev) | 25.11.0+ios2 | `-DENABLE_UTILS=ON`; libraries otherwise as +ios1 |
| poppler-utils (new) | 25.11.0+ios2 | pdftoppm, pdfinfo, pdftocairo, pdftotext and the other utils, man pages |
| ffmpeg (new deb) + 14 lib debs | 7.1.5+ios3 | `--disable-programs` -> `--disable-ffplay`: ships ffmpeg and ffprobe; own `build_info/ffmpeg.control` replaces Procursus's stock one |
| ffmpegthumbnailer, libffmpegthumbnailer5, -dev (new) | 2.4.2+ios1 | new recipe `ffmpegthumbnailer.mk` (CMake, GitHub tag, PNG+JPEG, no GIO) |
| luciole | 1.1.0+ios3 | `Recommends: poppler-utils, ffmpeg, ffmpegthumbnailer` (control only) |

How Luciole uses them (source, `src/thumbnails/`): PDF thumbnails `pdftoppm -f 1 -singlefile -scale-to N -png`,
PDF details `pdfinfo -enc UTF-8`; video thumbnails `ffprobe` (duration, cover) then `ffmpeg` (one keyframe);
media details `ffprobe -of json`; `ffmpegthumbnailer` is optional and only draws the film strip on the frame
ffmpeg already took. So ffmpeg alone gives video thumbnails; ffmpegthumbnailer was built as PACKAGING.md recommends.

All debs built (`scan-deb-links.py`: no gaps for them); `ffmpegthumbnailer-package` added to `.xios_targets.txt`.
All installed on the iPad from the LAN repo (libavcodec61 etc. +ios3, libpoppler154 +ios2). ssh dropped for
long stretches between 08:15 and 08:29; the install was finished detached on the device.

**Passed on the iPad (08:30), as mobile with HOME/XDG under /var/jb:** a 2-page A4 test PDF made with cairo,
an H.264/AAC MP4 (640x360, 6 s) and a VP9 WebM (320x240, 4 s).
- `pdfinfo` (title, author, 2 pages, A4); `pdftoppm -png -r 50 -f 1 -l 1` and Luciole's own
  `pdftoppm -f 1 -singlefile -scale-to 256 -png -q`: correct page images.
- `ffprobe` (codecs, size, duration for both), `ffmpeg` frame grabs from both, `ffmpegthumbnailer -f -c png`
  (frame with the film strip); images checked on the host.
- Luciole 1.1.0+ios3 in my own niri slot (started over ssh, never attached; grim): the list shows thumbnails
  for clip.mp4, clip.webm and report.pdf; the preview pane shows the frame or page, and Details shows
  container, duration, video codec, frame size, frame rate, audio codec, sample rate and channels for the MP4,
  the same (no audio) for the WebM, and pages and page size for the PDF.

**Seen, not looked into:** the PDF's Details pane lists no title or author although `pdfinfo` reports them
(maybe Luciole shows only some pdfinfo fields); "Modified" read 07:30 for files written at 08:30 local time
(the test Luciole ran without `TZ`, so probably UTC).

Cleanup: my Luciole and the slot stopped, no helper or swayimg left (`ps`); test files and screenshots deleted
on both sides. Owner answer 42: keep ffmpegthumbnailer as a Recommends of luciole (done).

## Session 12 (2026-12-10): system monitor, blank icons, time zone, GNOME scale note, NM clients

| Package | Version | What |
|---|---|---|
| noctalia | 5.6.0+ios4 | patch 0008: system monitor and System card on Darwin; patch 0009: icons no longer rasterize empty |
| libglib2.0-0, -bin, -dev, -dev-bin | 2.78.0+ios4 | patch 0002: the local time zone from `/var/db/timezone/localtime` when TZ is unset |
| luciole | 1.1.0+ios4 | patch 0005: PDF title and author in the preview pane's Details; patch 0006: the icon fix |
| com.max.xios | 0.2.2+ios36 | Desktop Scale note and GNOME's restart row say which whole scale GNOME uses |
| noctalia | 5.6.0+ios5, then +ios6 | patch 0010: `NOCTALIA_ICON_THEME`; patch 0011: no inotify watch per icon directory on Darwin |
| noctalia | 5.6.0+ios7 (2026-12-13) | libc++'s time zone database (`libc++experimental1`) instead of patch 0003, dropped; patch 0012: Darwin `tm_zone` |
| xios-session | 1.0.86-50, -51 | niri session: Noctalia on KDE's icon theme (-50); soft open-files limit 4096 (-51) |
| libnm0, libnm-dev | 1.58.1+ios1 (new) | NetworkManager's client library alone, ported to Darwin (recipe `networkmanager.mk`) |

All four installed on the iPad from the LAN repo (apt detached through `xios-setsid nohup`). Tests
ran in my own niri slot `q12`, started over ssh and never attached; the owner's niri slot and KDE
were not touched. Installing com.max.xios restarts the Xios app.

### 1. Noctalia's system monitor (owner bug, 2026-12-10)

Every reader was Linux-only: `/proc/stat`, `/proc/meminfo`, `/proc/net/dev`, `/proc/loadavg`,
`/proc/mounts`, `/proc/cpuinfo`, `/proc/uptime`, `/etc/os-release`, hwmon and thermal zones, DRM
sysfs. On the iPad the System tab read CPU 0%, a fixed "40°C" placeholder, memory 0.0 GiB, no GPU
card, and "Unknown CPU/GPU/distro, Up unknown". The new probe `probes-ios-platform/sysmon-darwin.c`
(results file of 2026-12-10) found a Darwin source for each, all working as mobile with no
entitlements: `host_processor_info`, `host_statistics64` + `hw.memsize`, `vm.swapusage`,
`getloadavg`, sysctl `NET_RT_IFLIST2` (64-bit counters), `getmntinfo`, 40 IOHID temperature
sensors (Apple usage page 0xff00/5, event type 15; the "PMU tdieN" die sensors read 35 °C idle and
55 °C under six `yes` loops), and the GPU's `PerformanceStatistics` on the `IOGPU` service
(utilization %, memory in use; matching `IOAccelerator` finds nothing on iOS 16). There is no CPU
frequency sysctl (`hw.cpufrequency` is ENOENT) and no separate GPU temperature.

Noctalia patch 0008 (`src/system/darwin_sysinfo.{h,cpp}`, used under `__APPLE__` where the Linux
readers are; meson links CoreFoundation and IOKit): CPU aggregate and per core; memory used = app
memory + wired + compressed; swap; load; network (enN and pdp_ipN count as physical, utun/awdl
and lo0 not); disks, one per APFS container (`/` and `/private/var` share one, so the card shows
`/`); CPU temperature = the hottest PMU die sensor; GPU usage and memory in use out of the RAM;
System card: "Apple processor (4P + 4E cores)", "Apple G13G GPU (8 cores)", "iPadOS 16.6 (20G75)",
uptime from `kern.boottime`. CPU frequency and GPU temperature stay hidden, as Noctalia does when a
source is missing.

Passed (grim, my slot, packaged +ios4): idle CPU 5%, 40-43 °C, memory 4.6 GiB (62%), GPU card
present; with six `yes` loops CPU 78-85%, temperature rising to 49-54 °C within 25 s, graphs
moving; network, load averages, swap 0.1/0.2 GiB, disk `/` 155.3/256.0 GB (61%) and the System card
as above. Noctalia's log: `detected stats sources: cpu=host_processor_info memory=host_statistics64
network=NET_RT_IFLIST2 (9 active) load=getloadavg`, `CPU temperature source: IOHID PMU tdie7`.

### 2. Plugin store: blank icon buttons (owner bug relayed by the lead, 2026-12-10)

The two buttons next to the X in an opened plugin are "open page" (glyph `external-link`) and
"open source" (`brand-git`), Tabler icon-font glyphs (`lib/assets/fonts/noctalia-tabler.ttf` +
`tabler.json`, drawn by `CairoGlyphRenderer`). The font and the name map were fine (both glyphs in
the font, no "missing glyph" warning, assets under `/var/jb/usr/share/noctalia`). Other icons were
blank the same way: the back chevron, the thumb-up, the sort button, the Categories chevron.
A debug build logged each rasterized glyph: the blank ones had all-zero bitmaps
(`external-link` came out 3x3 with empty ink extents), while the same glyphs rendered fine in a
standalone cairo-ft test on the iPad in the same order and sizes. Cause: `lookupOrRasterize` calls
`FT_Set_Pixel_Sizes` on the FT_Face it gave to `cairo_ft_font_face_create_for_ft_face`; cairo-ft
remembers the scale it last set on that face and skips setting it again, so with the iPad's cairo
1.16 some glyphs came out at the wrong size or empty, depending on the order icons were first
drawn. Removing the call (the size is not needed for the glyph index) fixed every icon: 0 empty
rasters of 50 in the store, and grim shows all of them (patch 0009, same fix in Luciole 0006,
which carries Noctalia's lib). Upstream v5.7.0 still has the call. Any icon anywhere could be hit,
so this is not store-specific.

### 3. Luciole: PDF title and author, "Modified" time

- **Title/author:** upstream marks them `preview = false` (Properties dialog only, like PDF version
  and Encrypted). Patch 0005 shows Title and Author in the preview pane too (question 44).
  Passed: a test PDF's Details list Pages, Page size, Title, Author.
- **Time zone:** the sessions already export TZ from `/var/db/timezone/localtime`
  (`xios-session-lib.sh`, `launch-gnome-session.sh`); a child spawned by niri gets
  `TZ=Europe/Rome`. Session 11's UTC came from running Luciole over ssh without TZ. Without TZ,
  libc, Qt (CFTimeZone), Python and Noctalia's own tz helper already use local time; **GLib** did
  not: it reads only `/etc/localtime`, which iOS lacks (Apple's libc uses TZDEFAULT
  `/var/db/timezone/localtime` on devices, Libc `stdtime/FreeBSD/tzfile.h`). That hits GLib
  programs started without TZ, e.g. ioscd's LAUNCH (the iosc desktop's icons and dock), whose
  environment has no TZ. GLib patch 0002 reads that link on iOS devices and takes the zone name
  after its last `/zoneinfo/`. Passed (as mobile): TZ unset -> `Europe/Rome`, CET +0100;
  `TZ=America/New_York` and `TZ=UTC` still win. Luciole started with `env -u TZ` shows
  Modified 09:24 for a file touched at 09:24 CET.

### 4. GNOME's whole scale in the app (answer 37)

+ios35 already said "GNOME rounds to a whole scale." +ios36 says what GNOME will use: the second
Desktop Scale note ends "GNOME uses 2." when the chosen scale is fractional (1.5), and the "Restart
GNOME to Apply" row's detail says "Uses 2 (whole scales only)". `DesktopScale.gnomeScale` mirrors
Mutter: the closest whole scale the screen supports (logical area at least 800x480, so 1-3 on this
iPad), ties going up. Built and installed; **not looked at on the screen** (the owner was using the
iPad).

### 5. Wiki fact 40

Measured before writing it (`probes-ios-platform/inplace-overwrite.sh`, results 2026-12-10): an
in-place overwrite only killed the next exec (`Killed: 9`) **while a process still ran the old
file**; after it exited, and in every other case (different sizes, entitlements, never run), the
overwritten file ran; `rm` then copy always worked. That fits session 10 (the old bridge was still
running). Added to `ios-wiki/platform-basics.md` with that narrower wording, Apple's "Updating Mac
Software" (the kernel caches signature information and does not flush it on in-place writes),
Quinn on the Apple forums and Go issue 54132; symptom index entry in the wiki README.

### 6. NetworkManager clients (answer 38): stopped at the scope check

Not built. What I found:
- **networkmanager-qt 6.30** includes libnm's headers (`NetworkManager.h`, `nm-version.h`,
  `nm-setting-*.h`) and links `PkgConfig::NetworkManager`, so it needs libnm installed, not just
  Qt D-Bus (question 38 assumed otherwise).
- **plasma-nm 6.7.5** calls libnm itself (`nm_client_new`, `nm_client_add_connection2`, the VPN
  plugin loader) and hard-requires KF6 **ModemManagerQt** (which needs ModemManager's headers) and
  **Qt6Keychain**, none of them packaged; qcoro, kquickcharts, prison, kcmutils exist.
- **libnm** (NetworkManager 1.58.1) has no library-only build switch. Draft in scratch: a
  `libnm_only` meson option that skips the daemon, tools, data files and the Linux-only static
  libraries and drops `--version-script` on Darwin (`~/.cache/xios-s12/nm/0001-libnm-only-meson.draft.patch`,
  work tree `~/.cache/xios-s12/nm/work`, configure helper `cfg.sh`). It configures; compiling the
  libnm target fails in 263 files (`~/.cache/xios-s12/nm/errors-census.txt`): glibc's
  `__assert_fail` (Darwin: `__assert_rtn`), Linux UAPI headers used for constants
  (`linux/if_ether.h`, `pkt_sched.h`, `rtnetlink.h`, `fib_rules.h`, `if_infiniband.h`...),
  `ETH_ALEN`, `CLOCK_BOOTTIME`, `s6_addr32`, `ENONET`, and the systemd helpers libnm links whole
  (`malloc.h`, `sys/sysmacros.h`, `sys/statfs.h`, `threads.h`, `linux/*`). A real port, several
  hours, before any client.
So KDE Wi-Fi needs six packages (libnm, networkmanager-qt, ModemManager headers, modemmanager-qt,
qtkeychain, plasma-nm) and GNOME two (libnm with its typelib, gnome-shell). Question 43.

**Owner's answer (43): libnm first, then GNOME, then KDE. libnm is done:**
- Port patch `x11/ports/networkmanager/patches/0001-libnm-only-darwin.patch` (new recipe
  `networkmanager.mk`, packages libnm0 and libnm-dev 1.58.1+ios1). A `libnm_only` meson option
  skips the daemon, tools, data and the daemon-only static libraries (n-acd, n-dhcp4,
  platform, systemd-core...). libnm used exactly one function of NM's systemd copy
  (`nm_sd_http_url_is_valid_https`), so libnm_only builds get a one-file replacement instead of
  52 systemd sources. Darwin: the Linux UAPI headers libnm reads constants from are vendored in
  `src/linux-headers-darwin` (unchanged copies, a stand-in `linux/types.h`; the three that
  `NetworkManager.h` includes are installed in `include/libnm/linux` for clients), a no-op
  `libudev.h` (libnm's existing no-udev path; the sysroot's libudev is a stub), and a
  force-included compat header (ETH_ALEN, CLOCK_BOOTTIME, s6_addr32, endian macros,
  strchrnul, ppoll...). `__assert_rtn` for glibc's `__assert_fail`; no ELF `.symver`; the public
  symbols of `libnm.ver` become an `-exported_symbols_list` (1891, same as Linux).
- Passed on the iPad (read-only test client linked to the installed libnm0, in my slot, on the
  session bus where xios-nm-bridge is): NM running, version 1.58.1, state 70 (connected),
  connectivity full, Wi-Fi enabled, `en0` Wi-Fi device activated (driver apple80211) with its
  active access point, a scan list of 8-10 access points with strength and frequency, 1 active
  802-11-wireless connection, 35 saved connections. No joins, no power changes.
- Not done yet: **GNOME** needs `NM-1.0.typelib`. The typelibs are generated on the iPad
  (FIX_STRATEGIES, typelibs), but the iPad has no GLib/GObject/Gio `.gir` files
  (`/var/jb/usr/share/gir-1.0` holds only GCalc and GCi), which g-ir-scanner needs to include.
  Next: get the GIR XML for GLib 2.78 onto the iPad (a data package, or the gobject-introspection
  recipe's), run g-ir-scanner there against libnm-dev, add the typelib to the typelib package,
  then rebuild gnome-shell with `-Dnetworkmanager=true` (it also links libsecret, which is
  installed) and test Quick Settings Wi-Fi in a GNOME slot. **KDE** after that:
  networkmanager-qt (needs only libnm-dev now), ModemManager headers, modemmanager-qt,
  qtkeychain, plasma-nm.
- Also: libnm0 has a build-host LC_RPATH like every meson package (port-review/RPATH.md); it
  loads fine.

### 7. Wiki facts 45 (owner said yes)

Each checked online first, then added:
- `ios-wiki/libsystem-and-frameworks.md`, "Hardware sensors": IOHID temperatures (matching
  0xff00/5, event type 15; freedomtan/sensors uses the same values) and the GPU's
  `PerformanceStatistics` / `Device Utilization %` (Flutter's iOS profiler reads the same keys;
  the `IOGPU` class name rests on our probe); Apple DTS says there is no supported way, which
  matters only for the App Store; no CPU frequency.
- `ios-wiki/c-and-cxx-libraries.md`, "cairo-ft: never resize an FT_Face you gave to cairo":
  cairo 1.16's `_cairo_ft_unscaled_font_set_scale` skips `FT_Set_Char_Size` when the scale is
  unchanged (source lines 858-863); the cairo manual's only sanctioned access is
  `cairo_ft_scaled_font_lock_face`.
- Two symptom rows in the wiki README.

### 8. Konsole's icon in Noctalia (owner report, 2026-12-10)

- **What Noctalia used:** its icon lookup takes GSettings `org.gnome.desktop.interface
  icon-theme`, then `gtk-3.0`/`gtk-4.0` `settings.ini`, then hicolor. The key is unset on the iPad
  (dconf has no value), so it was GSettings' default **Adwaita**, which has no colour icons for
  `utilities-terminal` (Konsole's `Icon=`) or `preferences-system`; Konsole and KDE System
  Settings fell back to the generic application icon. KDE uses **breeze-dark** (kdeglobals
  `[Icons] Theme`, in `~/Library/Preferences` on iOS). Dolphin, Calculator, Firefox, Files and
  Luciole have hicolor icons and looked the same either way.
- **Fix:** GSettings is shared with the GNOME desktop, which should stay on Adwaita, so the
  change is Noctalia's own: patch 0010 reads `NOCTALIA_ICON_THEME` before GSettings, and
  `run-niri-session.sh` (xios-session -50) sets it from KDE's kdeglobals (default breeze). Apps
  started in niri keep their own toolkit's theme.
- **Regression found on the way and fixed:** with Breeze, Noctalia ran out of open files at
  start and aborted (libsodium could not open `/dev/urandom`; before that D-Bus failed with
  EMFILE). Its icon-theme watcher puts an inotify watch on every icon directory, and on Darwin
  libinotify-kqueue holds an fd for every *file* in a watched directory; Breeze has thousands.
  Raising the soft limit (xios-session -51, 4096, as the KDE session does) was not enough.
  Noctalia patch 0011 (+ios6): no per-icon-directory watches on Darwin; the 60 s theme check
  still sees changes. **xios-session -50/-51 with Noctalia +ios5 crash Noctalia at start**:
  install +ios6 with them (Depends is not expressed; the owner's running niri slot was not
  restarted and is unaffected until it is).
- **Passed** (grim, my slot, Noctalia +ios6, xios-session -51): the session log says
  `noctalia icon theme: breeze-dark`; no "failed to watch" or EMFILE lines; the launcher shows
  Breeze's `utilities-terminal` for Konsole and `preferences-system` for KDE System Settings,
  Breeze's folder for Dolphin; Calculator, Mixxx, Files, Luciole and Firefox unchanged (their
  own hicolor icons).

### Notes

- Scratch: `~/.cache/xios-s12` (probes' build dirs removed; `nm/` and `nmqt/` hold the NM work).
  Noctalia's git tree `~/.cache/xios-noctalia-work/work` and Luciole's have the new commits;
  `mkpatches.sh` regenerated both patch series (earlier patches byte-identical).
- My slot's Noctalia was replaced by a debug build for a while (instrumented, run from
  `/var/jb/var/mobile/tmp`); deleted, and the slot restarted on the packaged +ios4 before the final
  tests.

## Session 13 (2026-12-10): xios-session Breaks, KDE kinetic scrolling, GNOME Wi-Fi

| Package | Version | What |
|---|---|---|
| xios-session | 1.0.86-52 | `Breaks: noctalia (<< 5.6.0+ios6)`; changelog corrects -51 |
| kwin, kwin-dev | 6.7.5+ios20 | patch 0005: the nested backend passes axis_source and axis_stop on (ROADMAP R30) |
| gobject-introspection, libgirepository-1.0-1, libgirepository-1.0-dev | 1.78.0+ios2 | -dev ships GLib/GObject/GModule/Gio GIR and g-i's freedesktop GIR files |
| libnm0, libnm-dev, gir1.2-nm-1.0 (new) | 1.58.1+ios2 | NM-1.0.typelib (gir1.2-nm-1.0), NM-1.0.gir (libnm-dev); libnm unchanged |
| gnome-shell | 46.0+ios6 | `-Dnetworkmanager=true`; patch 0002: NMA4 optional, network agent only when the Shell typelib has it |

All installed on the iPad from the LAN repo (apt detached through `xios-setsid nohup`). Tests ran in
my own slots, KDE `k13` and GNOME `g13`, started over ssh, never attached, stopped afterwards; the
owner's niri slot was not touched. No crash reports in the window.

### 0. xios-session and Noctalia +ios5

`Breaks` in xios-session rather than a versioned Depends in xios-niri: the incompatible pair is
xios-session -50 and later (Noctalia on Breeze icons) with Noctalia +ios5 and earlier, whatever
installed them, and xios-session does not depend on noctalia. Checked on the iPad: with -52
installed, `apt-get install -s noctalia=5.6.0+ios5` wants to remove xios-session. The -52 changelog
says that -51's open-files limit did not fix the crash, Noctalia patch 0011 did.

### 1. Kinetic scrolling in KDE (ROADMAP R30)

Fixed in kwin +ios20; details, before/after evidence and what is untested are in ROADMAP R30.
`x11/tools/xios-inject-axis.py` injects the app's AXIS records into a slot.

### 2. GNOME: NM-1.0 typelib and Quick Settings Wi-Fi (answer 43)

- **The on-device scanner did not run.** `g-ir-scanner` from gobject-introspection 1.78.0+ios1
  fails at import: its `_giscanner` extension is an arm64 bundle built against the build host's
  Python 3.14 and named `.cpython-314-x86_64-linux-gnu.so`, and the script runs `python3` (3.9 on
  the iPad). Under the iPad's Python 3.14 it fails on `import distutils` (removed in 3.12; g-i 1.78's
  `ccompiler.py` is built on it). So the typelibs on the iPad all came from the creator's on-device
  bootstrap build (`gir-ondevice.sh`), and no GIR XML of GLib was left anywhere (the sysroot has none
  either). Question 50.
- **`x11/linux-build/gir-data/regen.sh`** (host script, runs the work on the iPad over ssh):
  builds that one extension for Python 3.9 in a scratch dir (needs `libpython3.9-dev`, stock
  Procursus; installed for the run and removed afterwards, with `libcrypt-dev` it pulled in), uses
  the installed giscanner Python files, the `SLJIT_UPDATE_WX_FLAGS` shim and an iOS-target clang
  wrapper as `gir-ondevice.sh` did, and scans:
  - GLib, GObject, GModule, Gio, as g-i 1.78's `gir/meson.build` does for an installed GLib
    (headers plus g-i's annotation files `gir/*-2.0.c`). **Their typelibs are byte-identical to the
    installed gir1.2-glib-2.0 1.78.0+ios1 ones**, so the GIR matches what GNOME already runs on.
  - NM-1.0, as NetworkManager's `gnome.generate_gir()` does: the 128 installed libnm headers plus
    libnm's 130 `.c` files (the annotations, e.g. `get_access_points` returns a `GPtrArray` of
    `AccessPoint`), `-DNETWORKMANAGER_COMPILATION`. No warnings. `shared-library="libnm.0.dylib"`,
    the same bare-name form as the working typelibs.
  The outputs are kept xz-compressed in `gir-data/` and pinned by `gir-data/SHA256SUMS`, which both
  recipes check before packaging (question 53).
- **Packaging, as Debian bookworm does for g-i 1.7x:** `libgirepository-1.0-dev` has
  `share/gir-1.0/{GLib,GObject,GModule,Gio}-2.0.gir` and g-i's hand-written GIR files (cairo,
  DBus, fontconfig, freetype2, GL, libxml2, Vulkan, xlib...). Its control moved into jailbreak's
  `build_info` (it was stock Procursus) because it required `gir1.2-glib-2.0 (=` its own version`)`,
  which the pinned 1.78.0+ios1 data package can't follow; now `>= 1.78.0`. GIRepository-2.0.gir is
  not generated (no library needs it yet). `NM-1.0.gir` is in `libnm-dev`, `NM-1.0.typelib` in the
  new `gir1.2-nm-1.0` (Debian names).
- **gnome-shell +ios6** (`-Dnetworkmanager=true`, links libnm and libsecret). With NetworkManager
  on, gnome-shell 46 requires the **NMA4** typelib (libnma-gtk4) at start, only for the mobile
  broadband provider database (`misc/modemManager.js`); libnma is not ported and the bridge has no
  modems, so patch 0002 loads it lazily and lives without it. The **network agent** (the component
  that answers NetworkManager's secret requests: Wi-Fi and VPN password prompts) needs
  `Shell.NetworkAgent`, which the on-device Shell-14 typelib (pinned xios-gnome-typelibs, made
  before NetworkManager was on) lacks; patch 0002 enables it only when the typelib has it
  (question 51).
- **Passed** (GNOME slot `g13`, screenshots through the Shell's own D-Bus screenshot API, see the
  note below): the top bar shows a Wi-Fi indicator; Quick Settings has the Wi-Fi tile **on**, with
  the connected network's name; its menu lists the scan (3 networks with signal and lock icons, the
  connected one ticked) and "All Networks". The bridge logged two scans; the Shell's log has no
  NM, NMA or JS errors (its "Failed to register AuthenticationAgent" is polkit and in every earlier
  GNOME log). Nothing was joined and Wi-Fi power was not touched.
- **Not tested:** switching Wi-Fi off and on from the tile (owner's rule), joins, "All Networks"
  (opens GNOME Settings' network panel, which is not built), the Shell after a network change
  (connect/disconnect events), airplane mode.

### Notes

- **Screenshots of GNOME:** grim fails ("compositor doesn't support wlr-screencopy-unstable-v1"):
  GNOME runs on Mutter, not iosc. `x11/tools/xios-gnome-shot.js` (gjs, as mobile, on the slot's
  session bus) claims `org.gnome.Screenshot`, one of the callers the Shell's
  `org.gnome.Shell.Screenshot` accepts, and asks it for a full screenshot (question 54).
- Input into a GNOME slot: the same XIOS records as iosc, sent to `mutter-<slot>-input.sock`
  (motion 0x100, button 0x101 with code 1).
- Scratch: `~/.cache/xios-s13` (helper scripts only; screenshots deleted).
- Removed on the iPad after the run: `libpython3.9-dev`, `libcrypt-dev`, my test files, and the
  test PDF's entry in mobile's `recently-used.xbel` (Papers added it). Dolphin was started with
  `--new-window` in my KDE slot and restored its saved tabs; it may have saved its tab state again
  when it was closed.

## Session 14 (2026-12-11): alacritty

`alacritty 0.17.0+ios1`: native recipe `recipes/alacritty.mk`, port patches
`x11/ports/alacritty/patches/0001-0003`, control and changelog in `build_info/`, in
`.xios_targets.txt`. Crates are vendored by `cargo vendor --locked` at setup (network; checked
against `Cargo.lock`), like niri's release tarball but without one to download.

- **The seam:** a port option `--cfg xios_wayland` in the target RUSTFLAGS. Cargo evaluates
  `[target.'cfg(...)']` tables with it and build scripts see `CARGO_CFG_XIOS_WAYLAND`, so winit,
  glutin (+ glutin_egl_sys) and copypasta treat iOS as a Wayland/EGL "free unix" only when it
  is set (patch 0001). Any future winit/glutin app (Rust) can reuse the patch and the flag.
- **dlopen by leaf name:** the loaders (wayland-sys, xkbcommon-dl, glutin) try Darwin names on
  Apple; dyld searches the binary's `LC_RPATH` for a leaf name (probe `dlopen-leaf`), and the
  recipe puts `/var/jb/lib/angle` (the iosc EGL shim) before `/var/jb/usr/lib`. No wrapper and
  no `DYLD_LIBRARY_PATH`.
- **shm pools:** sctk's and wayland-cursor's pools grow with `ftruncate`, which a Darwin POSIX
  shm object refuses after the first time, and their shm names were over 31 bytes (the first
  run panicked in `WinitState::new`, "File name too long"). On Apple they use an unlinked file
  in `$XDG_RUNTIME_DIR` (patch 0002), as Luciole does for its resizable descriptors.
- **pipe2:** the owner suggested xios-compat; not usable from Rust (its headers are `static
  inline` C, and rustix compiles `pipe_with` out on Apple before libc is reached), so the
  crates use pipe + fcntl under `target_vendor = "apple"` (patch 0002 header says so).
- **alacritty itself (patch 0003):** IUTF8 on the pty; the foreground cwd through
  `proc_pidinfo` (new probe `proc-pidinfo-cwd.c`, results 2026-12-11: works for same-user
  processes, EPERM for launchd); the shell and spawned programs exec through libiosexec
  (niri patch 0007's module).

Tested on the iPad, niri slot: a scratch build, then the installed deb launched by
`niri msg action spawn -- alacritty`: window with client-side title bar, `Using EGL 1.5`,
`ANGLE Metal Renderer: Apple M1 GPU`, GLES 3.0 context with the GLES 2 renderer, `iosc_egl: window
surface ... 3 IOSurface buffers`, zsh starts and draws (fastfetch output). **Keyboard input
works** (owner, 2026-12-11, with the desktop attached in the app). iosc-input-test into the
detached slot reached neither alacritty nor foot, so injected keys need the desktop attached.
**Not tested:** the clipboard, URL hints (no `xdg-open` on the iPad then; `xdg-utils` added 2026-12-20, hints still untested), resizing, the KDE desktop. The alacritty window I started is still
open in the niri slot (pid 18242 at the time).

Side effect: niri's Mod+Return list puts alacritty before foot, so with alacritty installed it
opens alacritty. Its overlay title was "foot for now" until niri +ios10 (question 63).

## Pending items in existing packages

(none yet)

## Open problems

- **NetworkManager clients for KDE and GNOME:** libnm is done (Session 12); GNOME's Quick
  Settings Wi-Fi works (Session 13) without password prompts (question 51); KDE's five packages
  (networkmanager-qt, ModemManager headers, modemmanager-qt, qtkeychain, plasma-nm) are next.
- ~~Noctalia's system monitor shows nothing~~ and ~~blank icon buttons~~: fixed in 5.6.0+ios4
  (Session 12).

- **swayimg spins at 100% CPU once its compositor is gone** (found by the owner, 2026-12-10). A swayimg
  started by a `gio open` test was left behind, still holding the deleted `xios-test.png`. It kept running for
  6 h 45 min, reparented to launchd, after its test niri slot was stopped, using one full core until the lead
  killed it. A Wayland client should exit when the display closes. Find why it busy-loops instead, probably
  hangup or EOF handling on the Wayland fd through epoll-shim/kqueue. Also check whether other clients (foot,
  Papers, Luciole) behave the same way. Agents must also kill every app they start before they stop a slot.

- ~~Session 10: Wi-Fi left off by a test whose watchdog did nothing~~ (owner restored it by hand;
  cause and fix in "Session 10", section 4).

- ~~Luciole: copy/paste creates nothing; folder totals read "partial result"~~ fixed (Session 8).
- ~~The shared PulseAudio's desktop volume requests go to the newest slot's sysintd~~ fixed in
  xios-session 1.0.86-46 (Session 8); the last hop to the iPad's volume is not verified yet.
- Luciole: the drop-target highlight stays after a drag; build-host `LC_RPATH`s (also Noctalia).
- ~~Noctalia's text too small~~ (niri scale 2, Session 9) and ~~light blue behind translucent
  windows~~ (focus ring, Session 9): fixed in niri 26.04+ios6.
- Opening a PDF from niri while Firefox runs in another desktop shows "Firefox is already running,
  but is not responding" (question 35).

- ~~niri redraws its output only on input~~ fixed in niri 26.04+ios4 (Session 6).
- The niri sink shows 100 % until the iPad volume first changes or the app becomes active again:
  the app's attach-time volume is lost when the link connects later (Session 6, question 23).

- WirePlumber is not built yet. Noctalia's `meson.build` makes `libpipewire-0.3` (built now) and
  `wireplumber-0.5` hard dependencies.
- No audible playback test has been done (owner rule 2026-12-09: no sound from the speakers for
  now). Pending: a test into the real xios-audiod with the output muted or zero volume and restored
  afterwards, or with the owner's go-ahead.

## Next steps (for a fresh session)

After session 13: KDE's NetworkManager packages (answer 43, second half): networkmanager-qt
(needs only libnm-dev), ModemManager headers, modemmanager-qt, qtkeychain, plasma-nm; test the
network applet in an own KDE slot; extend xios-nm-bridge where plasma-nm calls more of the NM API.
Then the owner's answers to 50-55. The owner may check R30 (a two-finger fling in Papers or Firefox
in KDE) and GNOME's Wi-Fi menu by hand.

After session 10: Wi-Fi bridge steps 3-5 (known join, password join with the owner's network
from question 39, forget) on niri, each with the fixed watchdog, after teaching `--wifi-home` to
rejoin the usual network rather than any; then the client builds of question 38 (KDE:
networkmanager-qt + plasma-nm; GNOME: libnm with its typelib, gnome-shell with NetworkManager)
and their tests; then Bluetooth (`xios-bluez-stub`: Battery1, pairing agent, start it in KDE and
niri, bluedevil). Owner checks from session 10: the Desktop Scale note, GNOME at 1.5 -> 2.

After session 9: the owner's answers to 34-36 (and the go-ahead on the question 26 bridge); check
on the owner's screen that the niri desktop now looks like KDE's size. Then the KDE volume last
hop (25), alacritty, ghostty, as below.

After session 8: the owner's answers to 30-33; with the iPad unlocked and the KDE desktop attached,
check that KDE's volume slider moves the iPad volume while a niri slot runs (25, last hop). Then
alacritty, then ghostty (unchanged from below). Luciole leftovers: the drop highlight, the rpaths,
untested parts listed in "Session 8".

After session 7: Luciole's copy and folder totals (see "Session 7"), then Open, previews
(`/proc/self/exe`, `/proc/self/fd/3`), then question 29 (xios-niri). The owner's answers to
25-29. Then alacritty (winit patch or a Wayland-only window, GLES 2), then ghostty (check its GL
needs and gl4es; a Zig toolchain for iOS may be a project of its own). Untested from this
session: a fresh niri slot attached in the app should show the iPad volume at once (23).

After session 6: the owner's answers to 21-24; then, in the order of question 21, the default
apps (Luciole first is the recommendation), the Wi-Fi probe and the BlueZ stub in a niri slot
(question 22), the app's attach-time volume (23). Still open from before: notifications,
xwayland-satellite, `sound-theme-freedesktop` as a Recommends of noctalia.

After session 4: attach the niri desktop in the Xios app and test input, the launcher,
notifications and the lock screen; test the app volume rule with a desktop attached (iPad
volume buttons -> sysintd -> pipewire-pulse in the niri session, and a hidden desktop's
request ignored); `sound-theme-freedesktop` as a Recommends of noctalia; xwayland-satellite;
question 17 (startup volume). The older list below is kept for history.

Done in session 3: niri +ios3, lua5.4 in the targets, xios-compat 1.1.0, PipeWire +ios6 with
module-xios and the volume bridge, WirePlumber +ios2, pipewire-pulse (see the two PipeWire
sections). Next, in order:

1. Noctalia v5.6.0: waiting on questions 9 and 10 (see "Noctalia: first build attempt"); the
   shims and per-file fixes listed there do not depend on them.
2. Session preset `niri` in `xios-session`: iosc + niri + pipewire + wireplumber +
   pipewire-pulse (own runtime dir, its own pulse socket, sysintd's `PULSE_SERVER` pointed at it)
   + noctalia, then xwayland-satellite.
3. Optional: the `xios.cue` sink (output pair 1, headphone cue) that the PulseAudio config has.

Scratch on the host (session 2, safe to delete when done): `~/.cache/xios-niri-work`
(`src/` = working tree with all four patches, `pristine/`, `target/` ~ several GB,
`build-env.sh` = cargo env for iOS, `run-niri.sh` = the device launch script),
`~/.cache/xios-pw-work` (PipeWire/WirePlumber sources, probe build dir; `src/pipewire-1.6.12` is
the pristine tree the patches are diffed against, `mkpatch.sh` + `hdr-0001.txt` regenerate 0001,
`devtest/` holds the silent device test: `test.conf`, `fakeaudiod.py`, `step.sh`).

## Owner answers (2026-12-08)

- 2: **(A)**, niri nested in iosc as a Wayland client, like KWin.
- 3: **(b)**, port PipeWire and WirePlumber and run `pipewire-pulse` in the niri session, so Noctalia keeps its audio widgets.
  - Routing to the speakers (lead's recommendation, 2026-12-08; the owner asked for the best latency/quality for the
    maintenance cost): PipeWire is the only sound server in the niri session, with a **native PipeWire sink and
    source node that talks to `xios-audiod` through the existing `linux-build/audio/xios_audio_client.c`**, the
    same way `module-xios-sink.c`/`module-xios-source.c` do for PulseAudio. `pipewire-pulse` serves PulseAudio
    clients. Not chosen: running PipeWire on top of the existing PulseAudio (pulse-tunnel), which adds a second
    server, buffer and resampler in the path for no gain. Later option: move KDE and GNOME to PipeWire too and
    retire the PulseAudio modules, leaving one audio stack.
  - Owner, 2026-12-08: **confirmed**, PipeWire straight to `xios-audiod`. The owner would ideally move every
    session (KDE, GNOME) to PipeWire too, but only after a **benchmark against the current PulseAudio path**, on
    the same iPad and the same `xios-audiod`: output and round-trip latency (loopback through `xios.monitor` /
    `xios_mic`, see the audio-loopback notes), underruns/glitches under load, CPU and wakeups of the sound
    server at idle and while playing (`proc-rusage` probe), and resampling quality. The move is decided on the
    numbers; until then KDE and GNOME stay on PulseAudio.
- 4: **unlinked FIFO opened read-write, inside PipeWire only** (`spa/plugins/support/system.c`); clients that link
  libpipewire need no change. Alternatives checked and not taken: XPC (request/reply messaging, no fd to poll),
  Mach ports (fast, but cannot ride PipeWire's Unix-socket SCM_RIGHTS protocol; would need a second channel),
  `__ulock_wait` (private on iOS 16, not an fd; `os_sync_wait_on_address` needs iOS 17.4). The eventfd counter
  is emulated by summing the 8-byte writes on read.
- 5: **`shm_open`** with a short random name (Darwin limit 31 chars), unlinked at once, sized once; no seals.
  Instead of dropping `MAP_LOCKED` like FreeBSD, try `mlock()` after `mmap` (keeps RT buffers out of the memory
  compressor); keep it only if it works for `mobile` and the PipeWire vs PulseAudio benchmark shows no cost,
  otherwise run unlocked.
- 6: **`xios-compat`** (header-only, opt-in), not the SDK: the iOS 16.5 SDK's libSystem exports no `accept4`,
  `memfd_create`, `eventfd` or `pipe2` (checked `libSystem.B.tbd`), so the headers implement them from
  `accept`/`socket` + `fcntl` and the q5 `shm_open` path, each with a test in `x11/packages/xios-compat/tests/`.
  Putting them in the SDK would make every configure check see them and change other packages on rebuild.
  `MSG_NOSIGNAL` exists in the SDK (`__DARWIN_C_LEVEL >= 200809L`): use `-D_DARWIN_C_SOURCE`, no shim.
- 7: **yes**, add the eventfd/kqueue/shm probe facts to the iOS wiki.
- 8 (2026-12-09): **yes**, add the shm MAP_PRIVATE / write ENXIO fact, fact-checked online first.
  New standing rule from the owner: **every wiki fact is checked online before it is added**,
  remembering that we are jailbroken (root, entitlements, private APIs, sysctl, no sandbox) and
  may be able to do more than a normal app; sources are cited in the entry. Done 2026-12-09
  against XNU xnu-8796.141.3 (the iPad runs xnu-8796.142.1): `posix_shm.c` (`pshm_mmap`
  rejects anything without `MAP_SHARED`, unconditionally, so nothing available to us lifts it;
  read/write are `fo_no_read`/`fo_no_write` = ENXIO), the Wayland keymap rule (MAP_PRIVATE since
  `wl_keyboard` v7), Chromium's Mach-memory-entry approach. The three session-3 facts were
  re-checked the same way and extended: the kqueue one with XNU's `fg_sendable()` list (only
  vnodes, sockets, pipes, POSIX shm, netpolicy; `FG_CONFINED` excluded); the FIFO one with how
  XNU builds FIFOs (two `AF_LOCAL` stream sockets; the 8 KB is `net.local.stream.sendspace`,
  root-tunable); the shm-size one with `O_TRUNC` and the `mmap`-before-size cases. PipeWire's
  `mem.c`: no in-tree caller requests `PW_MEMMAP_FLAG_PRIVATE`; the ring-buffer double map uses
  anonymous `MAP_PRIVATE` for the reservation and `MAP_SHARED|MAP_FIXED` on the fd (fine); the
  port turns any read-only private request into `MAP_SHARED`.
  Done (2026-12-08): three facts added to `ios-wiki/processes-and-ipc.md` (Sockets: kqueue fd
  cannot be sent, unlinked FIFO as cross-process eventfd; Shared memory: one `ftruncate` only),
  citing `eventfd-xproc-results-2026-12-08.txt`.

- Answers of 2026-12-09 (the lead's relay numbered the volume question 10 and inotify 11; the numbers
  below follow this file):
  - 9 (`std::format`/`std::print`): **(a)**. Noctalia alone builds at deployment target 16.3, with a small port
    patch for `print` and float `from_chars`. Its control must keep it from installing below iOS 16.3
    (`firmware (>= 16.3)`).
  - 10 (inotify): **(a)**. Package `libinotify-kqueue` as a generic library after a probe on the iPad.
  - New, volume while no desktop is open (found in the real-speaker test): the Xios app **accepts desktop
    volume changes only from the desktop that is open**. On the Desktops launcher it ignores them, which is
    what happens today. While a desktop is attached, changes from other running desktops' sysintd are
    ignored too.
  - Noisy tests are allowed again (owner, 2026-12-09).

- Answers of 2026-12-09, second batch (questions 12-20):
  - 12: **yes**, add the kqueue vnode-events fact to `filesystem-and-users.md`.
  - 13: the owner asked why. Lead's answer: `sys/inotify.h` is the Linux name, and iOS has no such header. At
    the standard path, every configure check (`HAVE_SYS_INOTIFY_H` in glib, KDE, others) would switch to the
    inotify backend at its next rebuild, needing `-linotify` and losing the open/close/read events, instead of
    its kqueue or FSEvents backend. Under `include/libinotify` it is opt-in through pkg-config. Waiting for the
    owner's confirmation.
  - 14: **keep** one `IN_CLOSE_WRITE` per write. Note it as a possible cause if Noctalia's reloads ever cost
    CPU.
  - 15: screen-sharing helpers **off**; external-monitor brightness **off**; wireless (Wi-Fi, Bluetooth)
    **on, integrated with iOS**: Noctalia's widgets should show and toggle the iPad's own Wi-Fi and
    Bluetooth. This needs a backend that talks to iOS, not NetworkManager or BlueZ.
  - 16: **keep** the GitHub plugin catalogue fetch.
  - 17: **yes**, module-xios asks sysintd for the iPad's current volume at load. This replaces the 3 s window.
  - 18: **keep** `xios-niri`.
  - 19: **yes**, fix niri's repaint-on-commit first.
  - 20: **no**, leave Sileo's "Get" alone.
- Owner's eye check (2026-12-09): the niri desktop card is fine; Noctalia renders, with the repaint problem.
  New issues:
  - niri's shortcuts use Alt instead of Meta (Cmd), and Meta+Enter doesn't open a terminal.
  - Noctalia's shutdown button doesn't close the desktop the way KDE's does.

- Answers of 2026-12-09, third batch. The owner numbered 21-24 as 14-17 in the reply; mapped here by
  order.
  - 13: **yes**, keep the libinotify header under `include/libinotify` (opt-in through pkg-config).
  - 21: **Luciole first, then alacritty and ghostty.** gl4es (desktop GL on GLES) is available if a
    terminal needs desktop OpenGL.
  - 22: **yes**, start with the MobileWiFi probe for the Wi-Fi/Bluetooth bridge.
  - 23: **yes**, the app sends the current iPad volume when the attached link connects (com.max.xios rebuild).
  - 24: **yes**, sysintd drops a volume request that matches what it just applied.

- Answers of 2026-12-09, fourth batch:
  - 25: the owner asked why both desktops go through one PulseAudio when niri uses PipeWire. Lead's answer:
    niri's audio does go through PipeWire. The problem is the shared default link
    `/var/jb/tmp/xios-sysint.sock`, which every new slot, niri included, repoints to its own sysintd, and
    which KDE's PulseAudio uses for volume. Waiting for the owner's decision.
  - 26: the owner will run the WPA join/forget probe on a phone hotspot once at home. Wait for it.
  - 27: **yes**, after an online check of each fact.
  - 28: the owner asked what APFS clones are (explained in chat). Waiting.
  - 25 (decided): **(a)**. niri slots never publish the default sysint link; other slots replace it only
    when it is missing or dead.
  - 28 (decided): **yes**, real APFS clones in Luciole (clonefile or fclonefileat), after copy works.
  - 29: **yes**, `Recommends: luciole` in xios-niri once copy works.
  - Also: investigate and fix the broken parts of Luciole (copy/paste, folder sizes; then check opening
    files and thumbnails).

- Answers of 2026-12-10 (questions 26 and 30-33):
  - Owner's check: cut and paste in Luciole works.
  - 30: **yes.** Turn the quick checks into saved probes in `probes-ios-platform/`, check each fact
    online (remembering we are jailbroken), then add the five facts to the wiki with sources.
    Done in Session 9.
  - 31: micro for text is fine; swayimg for images is fine. Double-clicking a PNG or JPEG should
    open swayimg (it opened the Noctalia Annotator; fixed). **PDFs did not open:** the owner
    suggested the browser; find what renders PDFs, set a working default for `application/pdf`,
    and log the choice and alternatives. Done in Session 9 (Firefox; question 35).
  - 32: **yes**, xios-desktop-defaults depends on desktop-file-utils, with a bump and changelog
    entry. Done (1.1.20).
  - 33: **yes**, keep GLib +ios3 as built.
  - 26: the owner's phone hotspot was available for the join/forget probe (name and password given
    in chat; not recorded anywhere). The iPad already knew the network, so: forget it with the
    probe and check, join with the password given at run time, forget it again, and tell the owner
    it is gone. Done in Session 9; the bridge waits for the owner's go-ahead.
  - New bugs: Noctalia's text too small and its setting seemed not to help; Luciole's 50% opacity
    showed light blue. Both fixed in Session 9 (niri +ios6).
  - Sync script: the lead fixed `sync-procursus.py` (warns instead of deleting unlisted
    git-tracked `build_patch` files). Nothing to do.

- Answers of 2026-12-10, second batch. The owner numbered 26 and 36 as 36 and 37; mapped here by order.
  - 34: **yes**, the app's desktop-scale setting applies to every desktop, niri included, **and it gets a
    new name** (no "KDE" in it).
  - 35: the owner asked which of the packaged PDF viewers is the most popular and the most feature-rich.
    Waiting (lead's answer in chat: Okular is the richest, Papers the GNOME default, zathura minimal).
  - 35 (decided): **Papers** is the niri PDF default (niri-mimeapps.list), and xios-niri Recommends it, after
    a test on the iPad.
  - 26: **yes, build the bridge, and it must work for KDE and GNOME too, not only Noctalia.** So iwd's
    API alone isn't enough: plasma-nm, GNOME Shell and Settings talk NetworkManager, and bluedevil and
    gnome-bluetooth talk BlueZ.
  - 36: **yes**, the bridge remembers the networks it joins (`WiFiManagerClientAddNetwork`).

- Answers of 2026-12-10, third batch:
  - 37: **leave** GNOME rounding a fractional Desktop Scale to a whole scale, and **say so on GNOME's card in
    the Xios app** (or in its scale note), so the user knows that 1.5 gives 2 there.
  - 38: **yes**, build the NetworkManager clients: networkmanager-qt and plasma-nm for KDE, libnm with its
    typelib and gnome-shell with NetworkManager for GNOME, then the GNOME Settings network panel.
  - 39: the owner will test joining a known network and the password join by hand. Agents don't run these
    tests.
  - 40: **yes**, add the "signed binary overwritten in place is killed at exec" fact after an online check.
  - 42: **yes**, keep ffmpegthumbnailer in luciole's Recommends.
  - New bug (owner, 2026-12-10): **Noctalia's system monitor doesn't work** (CPU, memory, and so on: it
    probably reads Linux `/proc`/`/sys`). To fix in the next session.
  - Sync script: Session 11 resolved the ffmpeg.control conflict with the script's own `--force-push`
    (scoped with `--only`), so no change to the script is needed.
  - Done in Session 12: the system monitor (Noctalia +ios4), 37 (app +ios36), 40 (wiki, narrower
    than worded: only while an old copy runs). Also from the owner through the lead: blank icon
    buttons in the plugin store (fixed, Noctalia patch 0009). 38: stopped at the scope check
    (question 43).

- Answers of 2026-12-10, fourth batch:
  - 43: **yes, in the proposed order**: libnm port first, then GNOME Quick Settings (one gnome-shell
    rebuild), then KDE's five packages (networkmanager-qt, ModemManagerQt with ModemManager headers,
    Qt6Keychain, plasma-nm).
  - 44: **keep** the PDF title and author in Luciole's preview pane.
  - 45: **yes**, add the three wiki facts (temperature sensors without entitlements, GPU statistics on
    IOGPU, cairo 1.16 empty glyphs) after an online check of each.
  - 46: **ok**, set TZ in ioscd's launch environment at its next rebuild (wait for the other session's
    uncommitted `ioscd.c` work).

- Answers of 2026-12-10, fifth batch:
  - Owner checks: the icons are good (Konsole and others); the GNOME scale note is present; momentum
    scrolling works in niri (Firefox, Papers), so ROADMAP R30 is KDE-side.
  - 49: order (b) R30 momentum scrolling in KDE, then (a) the NetworkManager clients for GNOME and KDE.
    (c) Firefox video calls go to the port-review task.

## Questions for the owner

1. ~~Noctalia v5 or v4~~ **Answered (owner, 2026-12-08): v5.** Verified from the v5.6.0 source: Meson,
   C++23, Wayland + EGL/GLES (`lib/` is its own UI toolkit, text through cairo/pango/freetype), no Qt,
   no QML, no Quickshell at build or run time. Quickshell is dropped from the plan; nothing
   Quickshell-specific was built.
2. **niri backend:** (A) nested in iosc as a Wayland client, like KWin (recommended); (B) a native
   backend where niri talks to the Xios app itself, like Mutter. Both need the `iosc_iosurface`
   server in niri. I'm planning with (A) and only doing work both share until you answer.
3. **Audio in Noctalia:** the iPad runs PulseAudio, and there is no PipeWire. Options: (a) build
   Noctalia without PipeWire (a port option that leaves out audio widgets, volume OSD, privacy
   indicator, visualizer and sound effects; recommended for first light, recorded as a debt);
   (b) port PipeWire + WirePlumber and run `pipewire-pulse` instead of PulseAudio for this
   session (large, touches the audio stack); (c) later, write a PulseAudio backend for Noctalia's
   audio service.
4. **PipeWire eventfd on Darwin** (node activation fds go to other processes; epoll-shim's eventfd
   is a kqueue and cannot be sent). Options: (a) in PipeWire's `spa/plugins/support/system.c`,
   make `eventfd_create` an unlinked FIFO opened `O_RDWR|O_NONBLOCK` (probe: works across
   processes, pollable, 1024 pending wakeups), with `eventfd_read` reading and summing all
   queued 8-byte values (and the semaphore flag handled there); (b) a global eventfd shim in
   xios-compat that every program gets; (c) Mach semaphores or ports (not pollable, would
   rewrite PipeWire's loop). **Recommended: (a)**, because the eventfd semantics live in one
   PipeWire function and every caller already goes through it; a global shim would also change
   programs that are fine with epoll-shim.
5. **PipeWire shared memory (`memfd_create`)**: (a) `shm_open` with a random name, unlinked at once
   (FreeBSD's `SHM_ANON` branch does the equivalent), sized once by `ftruncate`; (b) an unlinked
   file in `XDG_RUNTIME_DIR`, resizable, but on iOS that is flash-backed and audio buffers would
   be written back. **Recommended: (a)**, with a loud error if a second `ftruncate` is ever
   attempted (the probe shows Darwin refuses it); fall back to (b) only for that case.
6. **Where the generic shims go** (`accept4`, `SOCK_CLOEXEC`/`SOCK_NONBLOCK` flags, `MSG_NOSIGNAL`,
   `memfd_create`): Noctalia needs the same ones. (a) new force-included headers in xios-compat
   (FIX_STRATEGIES 8.79); (b) per-package port patches. **Recommended: (a)** for those four,
   eventfd and inotify stay per package (semantics differ).
8. **New wiki fact (probe `shm-map-private`, 2026-12-08):** a POSIX shm descriptor cannot be
   mapped `MAP_PRIVATE` (EINVAL), and `write(2)` on one fails ENXIO even after `ftruncate`; an
   unlinked regular file maps `MAP_PRIVATE` fine. It is why niri's keymap failed. Add it to
   `processes-and-ipc.md` (Shared memory)? Recommended: yes. It also matters for the PipeWire
   memfd emulation (answer 5): any PipeWire mapping of a mem block with `MAP_PRIVATE` would
   fail, so the port must check the `mmap` flags in `mem.c`.
   **Answered 2026-12-09: yes**, after an online fact check (see "Owner answers").
9. **Noctalia and `std::format`/`std::print` (2026-12-09).** Noctalia v5.6.0 formats everything
   with `std::format` (388 uses in 99 files) and logs with `std::println`/`std::print` (118 uses).
   The float part of `std::format` needs iOS 16.3 (the device, on 16.6, has it and it works,
   wiki `c-and-cxx-libraries.md`); `<print>` needs `std::__is_posix_terminal`, which iOS 16's
   libc++ lacks entirely; float `from_chars` is marked iOS 26. Options: (a) build Noctalia alone
   with deployment target 16.3 (availability checks stay on, so anything newer still fails at
   compile time), plus a port patch for what 16.3 still lacks: `std::print`/`println` through a
   small Noctalia-local helper (`std::format` + `fwrite`), or one compat object that defines
   `__is_posix_terminal` (it is `isatty(fileno(f))`), and float `from_chars` through
   `strtod_l`/`strtof_l` (a handful of sites); (b) keep 16.0 and move Noctalia to {fmt} (already
   in build_base) with a shim header and patch every `std::format` site, a large patch to carry
   at each Noctalia release; (c) `-D_LIBCPP_DISABLE_AVAILABILITY`, which the wiki rules out
   (the binary would need symbols the device lacks). **Recommended: (a)**, with the helper for
   `print` (no libc++ symbol of our own). It would be the first package above the 16.0 floor; the
   iPad runs 16.6. Wiki facts involved would be fact-checked online before any wiki edit.
10. **inotify for Noctalia (2026-12-09).** Its `Inotify` class (`lib/core/inotify`) is used by
   config hot reload (watches the config directory for `*.toml` names with `IN_CLOSE_WRITE |
   IN_MOVED_TO | IN_CREATE | IN_DELETE | IN_MOVED_FROM`), calendar, launcher, desktop entries,
   icon themes, brightness and the camera. Options: (a) package libinotify-kqueue (MIT; the
   inotify API on kqueue that the BSDs use; its README says Mac OS X is "reported to work", not
   tested; directory watches report names; `IN_CLOSE_WRITE`/`IN_OPEN` need FreeBSD's extended
   kqueue, so on Darwin Noctalia's masks would also get `IN_MODIFY`; it opens one descriptor per
   watched file) as a generic library, also usable later by dolphin/baloo; (b) a Darwin backend
   inside Noctalia's own `Inotify` class (kqueue `EVFILT_VNODE` plus a directory snapshot to
   synthesize names), per package as recommended in question 6; (c) compile the watchers out
   (no config hot reload). **Recommended: (a)**, after a probe on the iPad that its tests pass
   (to check before packaging: Darwin's kqueue and `O_EVTONLY`).
12. **New wiki fact (probes `inotify-kqueue.c`, libinotify-kqueue suite, 2026-12-09):** XNU's
   kqueue `EVFILT_VNODE` has no open, close or read events (no `NOTE_OPEN`, `NOTE_CLOSE`,
   `NOTE_CLOSE_WRITE`, `NOTE_READ`), and renaming a file into or out of a watched directory
   gives the directory `NOTE_WRITE` without `NOTE_EXTEND`. So inotify on kqueue
   (libinotify-kqueue) never delivers `IN_OPEN`, `IN_CLOSE_WRITE`, `IN_CLOSE_NOWRITE` or
   `IN_ACCESS`; code waiting for `IN_CLOSE_WRITE` must also take `IN_MODIFY`. Checked online:
   XNU `bsd/sys/event.h` at xnu-8796.141.3 (the iPad runs xnu-8796.142.1) defines only
   `NOTE_DELETE`, `WRITE`, `EXTEND`, `ATTRIB`, `LINK`, `RENAME`, `REVOKE`, `NONE`, `FUNLOCK`
   (plus the lease notes) for vnodes, and `bsd/sys/vnode.h`'s `VNODE_EVENT_*` set (what the
   VFS posts) matches it; the open/close notes are FreeBSD 13 additions. Being root or holding
   entitlements does not change it (kernel event set). Add to `filesystem-and-users.md`?
   Recommended: yes.
13. **libinotify header location:** I installed `sys/inotify.h` under
   `include/libinotify/` (pkg-config `libinotify` adds the `-I`), not `include/sys/`, so glib,
   KDE and other configure checks that look for `<sys/inotify.h>` keep their current
   backends and don't start needing `-linotify`. Keep it that way? Recommended: yes; moving a
   package to inotify (dolphin/baloo) then becomes an explicit recipe change.
14. **Noctalia's IN_CLOSE_WRITE stand-in (patch 0005):** watchers get an event per write
   (IN_MODIFY reported as IN_CLOSE_WRITE) instead of one at close. The config reload already
   debounces. (a) keep as is (recommended); (b) add a short quiet-time coalescing (e.g.
   150 ms) inside the `Inotify` class so each burst of writes gives one event.
15. **Things off in Noctalia on iOS (patch 0004):** pixel-stream companions (need AF_UNIX
   `SOCK_SEQPACKET`, which Darwin lacks), rfkill (no switches), the DDC/sysfs brightness
   backends (no such devices). OK to leave them off? Recommended: yes; pixel streams could
   later move to `SOCK_STREAM` framing if a plugin needs them.
16. **Noctalia contacts GitHub on first start:** it `git clone`s its official and community
   plugin catalogues into `~/.local/state/noctalia/plugins` (seen on the iPad). Keep
   (upstream default), or ship a default config that turns plugin catalogue fetching off?
   Recommended: keep, it is what upstream users get; the telemetry ping defaults off.
17. **Task 5 (startup volume window in module-xios) not done.** The 3 s window stays. What I
   found while planning: WirePlumber's restore and a user's `wpctl set-volume` both arrive as
   a `Props` param on the node, so the node itself cannot tell them apart. Options for a
   later session: (a) at module load ask sysintd for the iPad's current volume and treat a
   change *to that value* as an echo, sending only real differences after the first restore;
   (b) keep the window but end it early at the first Props change after WirePlumber's
   `default-nodes-api` is ready; (c) leave it. Recommendation: (a), it needs a small
   GET request in the sysintd protocol.
18. **New meta package `xios-niri` (Session 5).** The Install button needs one package to open in
   Sileo, so I added `xios-niri` 0.1.0 (depends on niri, noctalia, PipeWire, WirePlumber,
   pipewire-pulse, xios-core, xios-session, xios-session-stubs), like xios-kde and xios-gnome.
   Keep it? Recommended: yes. Its control says `Maintainer: Xios <root@localhost>`; xios-kde and
   xios-gnome still name Max Leiter. Say if you want a different name there.
19. **niri does not redraw on client commits (Session 5).** Noctalia's clock froze until a tap.
   Likely in our nested iosc backend for niri (a surface commit should queue a redraw, as it does
   on niri's winit/tty backends). Fix it next, before the attach/input/launcher tests in "Next
   steps"? Recommended: yes, it makes every other niri test look frozen.
20. **Sileo shows "Get" (OTTIENI) on packages that apt already installed** (noctalia, xios-niri,
   seen 2026-12-09). Sileo's installed-state view seems stale after apt installs over SSH; the
   page still opens. Probably needs only a Sileo refresh. Want me to look into it? Recommended: no,
   unless it bothers you.
21. **Noctalia's default apps: what to package first (Session 6, nothing built).** Noctalia has no
   terminal of its own (it runs the first of ghostty, kitty, alacritty, wezterm, foot, ... that is
   installed: foot here, now bound to Meta+Enter as a temporary stand-in); its launcher, lock
   screen and control center are built in; its file manager is the new **Luciole** (MIT, C++23,
   Meson, shares Noctalia's own UI library, so most of Noctalia's port patches carry over). Table
   in "Noctalia default apps". Recommended order: (a) **Luciole** first (most of the work is
   already solved, no GPU blocker; trash and remote places need GVfs, local browsing does not);
   (b) for the terminal, keep foot for now; if you want one of Noctalia's preferred terminals,
   alacritty is the realistic one (Rust like niri, but needs the same winit-on-iOS fix niri needed),
   ghostty and kitty first need a check of their desktop-OpenGL requirement against ANGLE's GLES.
   Say which apps, in which order.
22. **Wi-Fi and Bluetooth through iOS (design in Session 6).** Plan: Bluetooth by running the
   existing BlueZ bridge `xios-bluez-stub` (BluetoothManager.framework) in the niri session and
   adding what Noctalia needs (battery, pairing agent); Wi-Fi by a new helper that speaks iwd's
   D-Bus API (the smallest of Noctalia's three network backends) on top of the private
   MobileWiFi.framework, after a probe that the `com.apple.wifi.manager-access` entitlement is
   enough on iOS 16.6. Not in xios-sysintd (it relays to the Xios app, which cannot switch radios).
   Go ahead with the probe first? Recommended: yes.
23. **The niri sink starts at 100 % until the iPad volume changes (Session 6).** module-xios now
   asks sysintd for the iPad volume at load, but in a fresh session sysintd has no value yet: the
   app sends the volume when it attaches a desktop, the link to that desktop's sysintd connects a
   moment later, and `SysIntClient.c` deliberately does not replay the volume on connect (a stale
   replay once moved the iPad volume). The iPad volume is never changed by this; only the desktop's
   slider is wrong until the first button press. Fix in the Xios app: when the attached desktop's
   link connects, send the *current* volume read at that moment (not the stored one). Needs a
   com.max.xios rebuild. Recommended: yes.
24. **Volume echo (seen in Session 6, also in the KDE/PulseAudio path).** A volume-button press goes
   app -> sysintd -> `pactl set-sink-volume` (rounded to a whole percent) -> sink -> module ->
   back to the iPad as a desktop volume request. Here the iPad kept its level, but in principle the
   rounding can move it by up to half a percent. Fix in xios-sysintd: drop a desktop request that
   matches what it applied from the iPad in the last second. Recommended: yes, small.
25. **Done (Session 8, answer a): xios-session 1.0.86-46.** **Volume requests from KDE go to the newest desktop (found in Session 7).** KDE's PulseAudio is
   shared and sends desktop volume requests to `/var/jb/tmp/xios-sysint.sock`; xios-session points
   that link at whichever slot came up last, even when it already points at a running KDE slot.
   While another desktop (here a niri test slot) runs, KDE's volume slider cannot reach the iPad.
   Options: (a) xios-session replaces the link only when it is missing or points at a dead socket,
   and niri slots never publish it (their PipeWire has its own socket); (b) leave it. Recommended:
   (a), a few lines in `xios-session-lib.sh` (`xs_publish_default_sysint_link`), tested with a KDE
   and a niri slot side by side.
26. **In progress (Session 10): built as a NetworkManager bridge; Wi-Fi state, scan and power tested in Noctalia.** **Wi-Fi and Bluetooth bridge for Noctalia (proposal from the Session 7 probe).** What works, as
   mobile: Wi-Fi on/off (`AllowEnable`), current network, known networks, scan, joining a known
   network; Bluetooth on/off, paired and connected devices, discovery. Proposal:
   - **Wi-Fi: a new helper `xios-iwd-bridge`** that owns `net.connman.iwd` on the niri session's
     bus (which is also its system bus) and implements the part of iwd's D-Bus API Noctalia uses:
     `Device.Powered` <-> `AllowEnable`; `Station.Scan` <-> `WiFiDeviceClientScanAsync`;
     `Station.GetOrderedNetworks` from the scan (SSID, `RSSI` as iwd's 100 x dBm, security from
     the RSN/WPA records); `Station.State`/`ConnectedNetwork` from
     `WiFiDeviceClientCopyCurrentNetwork` plus `WiFiDeviceClientRegisterLinkCallback`;
     `Network.Connect` <-> `WiFiDeviceClientAssociateAsync` (known networks: tested; a new WPA
     network through iwd's agent `RequestPassphrase` and `WiFiNetworkSetPassword`: needs one more
     probe); `KnownNetwork` objects from `WiFiManagerClientCopyNetworks`, `Forget` <->
     `WiFiManagerClientRemoveNetwork` (untested). C with GDBus like the BlueZ stub, signed with
     `com.apple.wifi.manager-access` only, run as mobile, started by `run-niri-session.sh` next to
     sysintd. About 600-800 lines. Package: `xios-session-stubs`.
   - **Bluetooth: the existing `xios-bluez-stub`** (BlueZ API on BluetoothManager, same package),
     started in the niri session, plus `Battery1` from `batteryLevel` and a check of pairing
     through `AgentManager1`. Its entitlement claim (written for iOS 17.6.1) holds on this iPad.
   - Trade-offs: turning Wi-Fi off from the desktop cuts the network, SSH included (as Control
     Centre does); every program on the session bus can read the SSIDs and known networks (all
     run as mobile anyway). A NetworkManager API instead of iwd's would also serve KDE and GNOME,
     but it is several times larger.
   Options: (a) as above (recommended); (b) one daemon for both radios; (c) NetworkManager API.
   **Update after the Session 9 probe (your hotspot, 2026-12-10):** joining a new WPA network works
   as mobile with the same entitlement: `WiFiNetworkSetPassword` on the scanned network, then
   `WiFiDeviceClientAssociateAsync` (connected in seconds). Such a join is **not remembered**;
   `WiFiManagerClientAddNetwork` after it adds the known entry. `WiFiManagerClientRemoveNetwork`
   forgets one, and forgetting the network you are on moves the iPad back to a usual network by
   itself. So the iwd mapping becomes: `Network.Connect` on a new secured network asks iwd's agent
   (`RequestPassphrase`) for the password, calls the two functions above, and on success
   `WiFiManagerClientAddNetwork` (iwd remembers networks it joined); `KnownNetwork.Forget` ->
   `WiFiManagerClientRemoveNetwork`. Still untested: a wrong password's error, whether an added
   entry auto-joins later, open and 802.1X networks; the bridge would report those as iwd errors.
   Recommendation unchanged: (a). **Waiting for your go-ahead to build it.** Your hotspot is no
   longer a known network on the iPad: re-add it in Settings > Wi-Fi.
27. **Done (Session 8): all three added after the online check.** **Wiki facts from Session 7 (not added; wiki edits need your approval):**
   (i) iOS has no `/dev/fd` (the probe's child could not open `/dev/fd/3`; checked online:
   Synacktiv's 2024 XNU write-up says release kernels don't compile it in; root cannot add it), so
   code that hands `/proc/self/fd/N` or `/dev/fd/N` to a child needs a real path or a pipe;
   (ii) Darwin has no `O_PATH`: `O_RDONLY|O_SYMLINK` pins an item (a symlink itself),
   `O_SYMLINK|O_NOFOLLOW` fails ELOOP, an `O_EVTONLY` directory cannot be used to create inside
   it, and unreadable items cannot be pinned (probe `darwin-fd-handles.c`; Apple's open(2) not yet
   re-checked online); (iii) MobileWiFi and BluetoothManager work from a fakesigned mobile process
   with `com.apple.wifi.manager-access` and `com.apple.bluetooth.system`, the Wi-Fi switch is the
   `AllowEnable` property and `WiFiManagerClientSetPower` is ignored (probe `wifi-bt.c`; the
   online sources found only cover the entitlement check in wifid, not `AllowEnable`). Add (i)
   now and (ii)/(iii) after their online check? Recommended: yes.
28. **Done (Session 8): luciole patch 0004.** **Luciole and APFS clones.** Copies now use Luciole's own read/write loop. A real clone (instant,
   no extra space) on Darwin can only create a new name, so the copy would have to create its
   staging file with `fclonefileat` instead of opening it first: a port patch in Luciole's copy
   path (`transfer_copy.cpp`), falling back to the loop on other filesystems. Do it once copy works?
   Recommended: yes, after copy is fixed; until then the loop is correct, just slower for big files.
29. **Done (Session 8): xios-niri 0.1.3.** **Luciole in `xios-niri`.** Recommends, not Depends: the desktop works without it (Noctalia
   opens files through `org.freedesktop.FileManager1`/`xdg-open`, so any file manager works), and
   apt still installs Recommends by default, so new installs get it while it stays removable. I
   held the `xios-niri` bump because copy/paste does not work yet. Add `Recommends: luciole` once
   copy works? Recommended: yes.

30. **New wiki facts from Session 8 (not added; need your approval):** (i) iOS refuses
   `setrlimit(RLIMIT_DATA)` with EINVAL for every finite value (as mobile; `ulimit -d` soft, hard,
   768 MiB and 8 GB all fail), so Linux code that caps a helper's memory that way kills the helper;
   (ii) iOS's only UTF-8 locale is named `UTF-8` (`newlocale` with `C.UTF-8` or `en_US.UTF-8`
   returns NULL); (iii) GLib before 2.87 reports 0 ns for every file time on Darwin (fixed in our
   GLib 2.78.0+ios3); (iv) libc++'s `std::filesystem::equivalent` reports a missing file as
   `not_supported` where libstdc++ says `no_such_file_or_directory`; (v) GIO finds default
   applications only through `mimeinfo.cache`, which desktop-file-utils writes. I would turn the
   ad-hoc checks of (i) and (ii) into probes in `probes-ios-platform/` with saved output first, and
   check (iii)-(v) against upstream sources (done for iii and iv). Add them? Recommended: yes.
31. **Default application for text files.** With the MIME cache in place, `text/plain` opens `micro`
   (a terminal editor, in foot), because it comes first alphabetically; GNOME Text Editor is also
   registered. Options: (a) leave it; (b) ship a default `mimeapps.list` for the niri session (or for
   all desktops, in xios-desktop-defaults) naming GNOME Text Editor for text and the image viewer for
   images; (c) you pick per type. Recommended: (b) for the niri session, with gnome-text-editor for
   text and swayimg for images; KDE keeps its own settings.
32. **desktop-file-utils as a dependency.** It is now a Recommends of luciole. GNOME Files and any GIO
   program need it the same way to open files. Should xios-core (or xios-desktop-defaults) depend on
   it, so every desktop gets the cache? Recommended: yes, a Depends of xios-desktop-defaults, whose
   postinst already calls `update-desktop-database` when present.
33. **GLib rebuilt from a recipe with someone else's pending edit.** GLib +ios3 includes the uncommitted
   `-Dlibelf=disabled` change of 2026-12-07 (it replaces a `sed` on config.h with the same effect;
   file lists identical to +ios2). The changelog says so. Nothing to do unless you didn't want that
   change shipped yet; then say so and I'll rebuild without it as +ios4.

34. **Done (Session 10): "Desktop Scale" for KDE, GNOME and niri.** **The Xios app's "KDE Desktop Scale" and niri.** niri now runs the iPad at scale 2 by default
   (the same 1180x820-point desktop as KDE), and you can set another scale in
   `~/.config/niri/config.kdl` (`output "iosc" { scale 1.5; }`, applied at once). The app's
   Settings > "KDE Desktop Scale" still only affects KDE. Options: (a) make it the scale of every
   desktop: rename it "Desktop Scale" in the app and have niri read the same setting
   (`~/.config/xios/scale`) when its config sets none (a com.max.xios rebuild and a small niri
   change); (b) leave niri on its own config. Recommended: (a), one place for one setting.
35. **Done (Session 10): Papers.** **PDF viewer.** Firefox (pdf.js) is now the default for PDFs in niri, because it is installed.
   It works, but if Firefox is already open in another desktop (KDE), opening a PDF from niri shows
   "Firefox is already running, but is not responding" (one profile, two desktops). Options:
   (a) keep Firefox; (b) make **Papers** (GNOME's document viewer, GTK4, already packaged as
   46.2+ios2, not installed) the niri default and a Recommends of xios-niri, with Firefox as the
   fallback; (c) zathura + zathura-pdf-poppler (small, keyboard-driven, packaged). Recommended: (b),
   after a test of Papers in a niri slot; it opens PDFs in its own window whatever else runs.
36. **Built in (Session 10), not yet exercised on a real new join.** **Remembering joined networks in the bridge.** A join through MobileWiFi is not saved unless the
   bridge adds it. iwd's behaviour is to remember every network it joins (and Noctalia expects a
   joined network to show as known). Recommended: do the same (add on a successful join).
37. **Done (Session 12): app +ios36 names GNOME's whole scale.** **GNOME and fractional Desktop Scale.** GNOME now follows the app's Desktop Scale, but
   Mutter runs in its physical layout mode, where only whole scales exist: your 1.5 gives GNOME
   2 (2.5 gives 3). Options: (a) leave it (recommended for now: no rendering change); (b) turn
   on Mutter's experimental `scale-monitor-framebuffer` in the Xios GNOME session so 1.25/1.5/
   2.5 work as in KDE; it changes how Mutter renders (logical layout, buffers scaled per
   window), so it needs a test pass of GNOME apps and input mapping first.
38. **Stopped at the scope check (Session 12): needs a libnm port, question 43.** **Wi-Fi in KDE and GNOME needs their NetworkManager clients built.** The bridge speaks
   NetworkManager's API, but no KDE or GNOME client exists on the iPad: plasma-nm and
   networkmanager-qt are not packaged, libnm is not packaged, and gnome-shell is built with
   `-Dnetworkmanager=false`. Proposal, in order: (1) networkmanager-qt (KDE framework, Qt D-Bus
   only) and plasma-nm (the panel applet; ModemManager and OpenConnect support off) for KDE;
   (2) libnm from NetworkManager 1.58.1 (only the library, built from source) with its
   `NM-1.0` typelib generated on the device like Mutter's, then gnome-shell rebuilt with
   NetworkManager for the quick-settings Wi-Fi menu; (3) later the GNOME Settings network
   panel. Several hours of builds. Go ahead?
39. **Password-join test.** To test joining a new password network from a desktop, I need a
   network that is in range and not already known to the iPad (your phone hotspot again, for
   example), with you typing the password into Noctalia's prompt or giving it at run time as
   in session 9. When would suit you? Also: may the known-network join test move the iPad to
   another known network in range for under a minute (the watchdog brings it back)?
40. **Done (Session 12): added, narrower (only while an old copy still runs).** **Wiki fact candidate (not checked online yet):** on iOS a signed binary overwritten in
   place (scp onto the existing file, same inode) is killed at exec with SIGKILL ("Killed: 9");
   deleting it first and copying a new file works (seen 2026-12-10 with xios-nm-bridge). Add to
   `platform-basics.md` after the online check?

43. **Wi-Fi clients for KDE and GNOME: bigger than question 38 said.** networkmanager-qt needs
   libnm installed (headers and link), and plasma-nm calls libnm and also requires KF6
   ModemManagerQt (with ModemManager's headers) and Qt6Keychain. libnm itself needs a port:
   NetworkManager has no library-only build; my draft builds only libnm, and 263 files still fail
   on Linux-only code (glibc assert hook, Linux network header constants, systemd helpers). So:
   KDE = libnm + networkmanager-qt + ModemManager (headers only) + modemmanager-qt + qtkeychain +
   plasma-nm; GNOME = libnm (+ typelib made on the iPad) + gnome-shell rebuilt. Options: (a) libnm
   first (both desktops need it), then GNOME's Quick Settings (one rebuild, the fastest Wi-Fi win),
   then KDE's five packages; (b) libnm, then KDE first, GNOME after; (c) stop at Noctalia's Wi-Fi.
   Recommended: (a). Several hours for libnm, a few more for KDE. Go ahead, and in which order?
44. **Luciole shows a PDF's title and author in the preview pane** (patch 0005). Upstream puts them
   only in Properties, with PDF version and encryption; I moved title and author (document
   identity) to the preview Details too. Keep? Recommended: yes.
45. **New wiki facts from the Session 12 probe** (`sysmon-darwin.c`), not added yet: (i) the SoC's
   temperature sensors are readable as mobile without entitlements through the IOHID event system
   (usage page 0xff00, usage 5), "PMU tdieN" being the die sensors; (ii) the GPU's utilization and
   memory in use are in the `IOGPU` service's `PerformanceStatistics` (matching `IOAccelerator`
   finds nothing on iOS 16); (iii) the iPad's cairo 1.16 renders glyphs empty when the app resizes
   the FT_Face it handed to cairo-ft (Noctalia 0009). Each would be checked online first (only (i)
   has a known online source, Chromium's `m1_sensors_mac.mm`, for macOS). Add them? Recommended:
   yes, (i) and (ii) to a new "hardware sensors" section of `libsystem-and-frameworks.md`, (iii)
   to `c-and-cxx-libraries.md`.
46. **TZ for apps launched by ioscd.** The iosc desktop's icons and dock start apps through ioscd's
   LAUNCH, whose environment has no TZ. GLib +ios4 now copes, as do libc and Qt, but a program that
   reads only `/etc/localtime` (exa, Rust's chrono without TZ) still shows UTC there. Set TZ in
   ioscd's launch environment as `xios-session-lib.sh` does? Recommended: yes, a few lines, the
   next time ioscd is rebuilt (`ioscd.c` has uncommitted work from another session today).
50-54. Moved to `ROADMAP.md`, "Owner questions outside a track file" (GNOME and GObject
   introspection, not niri; owner, 2026-12-10).
55. **xios-session Breaks vs xios-niri Depends (task 0):** I used `Breaks: noctalia (<< 5.6.0+ios6)`
   in xios-session (the broken pair is those two, whoever installed them) and left xios-niri at
   `noctalia (>= 5.6.0+ios3)`. Also raise xios-niri's minimum so a fresh `xios-niri` install pulls
   +ios6 directly? Recommended: yes at its next rebuild (apt already picks +ios6 as the newest).
56. **Keyboard layout (done, 2026-12-11, xios-session 1.0.86-53).** niri used English (US)
   whatever the Xios layout: its config's `xkb {}` is empty, so it asks org.freedesktop.locale1
   (absent on iOS) and libxkbcommon falls back to "us", while iosc turns keys into evdev codes
   through the layout in `~/.config/xios/keyboard` (`it` on the iPad). `run-niri-session.sh` now
   gives niri that layout as `XKB_DEFAULT_LAYOUT`/`XKB_DEFAULT_VARIANT` (Smithay keeps
   libxkbcommon's environment defaults); an `xkb` layout in the user's niri config still wins.
   Tested: a new slot's `niri msg keyboard-layouts` says Italian; the two slots running from
   the old script say English (US) until restarted. Typing in an app was not tested. The
   setting is read at session start, like KDE's.
57. **Done (2026-12-11, niri 26.04+ios8), widened by the owner: CachyOS's whole key binding set**
   (`cachyos-niri-noctalia` 1.4.0, `keybinds.kdl`, read on the build host) replaces upstream's
   `binds` block in patch 0005, Mod+B Firefox included. Only Mod+Return (Noctalia's terminal
   discovery, foot) and Mod+E (Luciole, not nautilus) differ; the patch header lists what was
   dropped (Mod+D/Mod+Space launcher, Mod+Shift+E quit). Mod+Tab needs Settings > Xios to send
   Cmd+Tab to the desktop. Installed on the iPad; tested in a test slot (t4) with injected keys:
   Super+Return opened foot, Super+E Luciole, Super+Shift+Escape the overlay listing the CachyOS
   binds. Super+B opened no window in niri (owner, after closing KDE: still nothing). Cause:
   niri.log `error spawning "firefox": NotFound`; /var/jb/usr/bin/firefox is a `#!/bin/sh`
   script, and niri exec'd it without libiosexec (no /bin/sh on rootless). Fixed in
   26.04+ios9, patch 0007: niri's spawn execs through libiosexec's `ie_execvp`, for every
   `spawn` bind. Tested: a `#!/bin/sh` script started by `niri msg action spawn` ran. Super+B
   itself not re-tested end to end, because the owner was using a Firefox at the time (a
   running Firefox takes the new launch). The owner's running niri desktop needs a restart to
   get +ios9. Original question: **A browser shortcut in niri.** There is none: upstream's default config has no browser bind,
   patch 0005 added none, and the iPad has no `~/.config/niri/config.kdl`. Add a Mod+B bind
   that opens Firefox (installed) to patch 0005? That means a niri rebuild, because the config
   is built into the binary and also installed as `/var/jb/etc/niri/config.kdl`.
   Recommended: yes, `Mod+B { spawn "firefox"; }`. Without a rebuild, the same line can go in a
   user config instead.
58-61. Moved to `keyboard.md` (iOS layouts in the desktops, Home/Lock remap, KeyRemap app),
   renumbered 1-3 there (owner, 2026-12-11).
62. **Done (owner: yes, scdoc installed, 2026-12-11; alacritty 0.17.0+ios2):** the man pages are
   built from their scdoc sources at build time.
63. **Done (owner: yes, 2026-12-11; niri 26.04+ios10):** Mod+Return keeps Noctalia's order, so it
   opens alacritty; the overlay title is now "Open Terminal".
64. **Done (owner: yes, 2026-12-11):** the `proc_pidinfo` cwd fact is in `processes-and-ipc.md`
   ("Another process's working directory").

## Background CPU use (2026-12-19): fixed in iosc

**Symptom (owner):** niri sometimes used about 80% of a core with the Xios app in the background.
**Cause:** the app closes its stream when it goes to the background and its display clock goes with
it. iosc then repainted and answered frame callbacks on the next event-loop turn, so one animated
window (a web page) drove itself, niri and iosc as fast as the CPU allowed.
**Fix:** with no app attached, iosc runs repaints and the frame clock at 2 fps after a 5 s grace
period (`background_period_ms` in `iosc.c`); an app that attaches gets its frame at once. Not in
native mode.

| Package | Version | What |
|---|---|---|
| iosc | 0.9.54-26 | the limit; `-background-fps N` (0 = no limit) overrides the setting for one run |
| xios-session | 1.0.86-57 | `xios-background-fps [N\|off\|default\|--ask]`, launcher entry "Background Frame Rate"; the launchers pass `IOSC_BACKGROUND_FPS` on as the switch |
| com.max.xios | 0.2.2+ios39 | the sheet `--ask` opens |

The setting is `fps=N` in `/var/jb/var/mobile/.config/xios/background-fps`; running desktops pick up
a change. The status sidecar says `background fps=2 (no app attached)`. **Tests in a slot without the
app attached run at 2 fps**: use the switch or `xios-background-fps off` (and `default` afterwards).

Measured on the iPad, es2gears in niri, no app attached (niri / iosc, % of a core): no limit 57 / 17
(93-96 / 24 in the owner's older session), 30 fps 13 / 4, 10 fps 5 / 1.5, 2 fps 1.7 / 0.3. Firefox
playing a 720p30 clip at 2 fps kept real time (5.0 s of media per 5.0 s) and 10 s recorded from
`xios.monitor` had no dropouts. Three trips to another app and back: the display clock was back at
the first check.

The `-background-fps` switch was run on a separate iosc. Not tested: `IOSC_BACKGROUND_FPS` through a
full session start, KDE, and GNOME (Mutter has its own iOS backend, which this change does not touch).

## Trackpad pinch (2026-12-20)

niri's iosc backend had no gesture events, so a pinch ended at niri. 26.04+ios11 takes the pinch from iosc
(`zwp_pointer_gesture_pinch_v1`) and passes it to the app. Swipe and hold are still left out: the Xios app sends
neither. Firefox had a second fault of its own (its patch 0021, `+ios3`).

Test without a trackpad: `iosc-input-test --socket /var/jb/tmp/iosc-<slot>-input.sock -g x y scale`.
