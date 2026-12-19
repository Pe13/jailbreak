# Port review (started 2026-12-05)

The owner asked for a review of every port in this repo (2026-12-05). It is split over several
sessions, which run one after another, and this file is how each session picks up the work.

This review builds on `PATCH_AUDIT.md` (2026-11-25). That audit only read patches. This one
also covers recipes, fix scripts and iOS assumptions, and applies fixes.

## What to look for

1. **Bad code.** Undefined behaviour, memory and descriptor leaks, races, unchecked returns, and
   misleading names.
2. **Wrong iOS assumptions.** A patch says something is missing or broken on iOS when it isn't:
   a false negative, like epiphany's `newlocale`. The opposite counts too: a patch assumes
   something works when it doesn't.
   - Check `x11/docs/ios-wiki/` first.
   - For each new fact, write a probe in `x11/linux-build/probes-ios-platform/` and add a wiki
     entry using the wiki's format.
3. **Lazy workarounds** where a proper fix exists: a feature switched off, a stub, a
   `|| true`, a sed that hides an error, or one app's workaround for a problem in a shared layer.
4. **Performance.** An optimisation must be measurable, and it must be measured before and
   after. An unmeasured idea is only a note.

## Rules for fixes

- **If there is exactly one reasonable fix, apply it.**
  - Edit the patch in `x11/ports/<pkg>/patches/`, the recipe, or the fix script.
  - Regenerate patches with `command diff --color=never` (or quilt), never by hand.
  - Check that the series still applies to fresh upstream sources.
  - Bump `DEB_<PKG>_V` and add a changelog entry in `build_info/<pkg>.changelog`.
  - Then add it to the build queue below. A fix is done only once it is built, installed and
    tested on the iPad.
- **If there is more than one reasonable fix**, record it under "Questions for the owner" in
  the batch file, with the options and a recommendation. Change nothing yet.
- Follow `AGENT_GUIDE.md`:
  - Never use sudo or pacman on the host.
  - Never commit.
  - Never revert work you did not do.
  - Build only with `cd /home/pi/repos/Procursus-roothide && make [rebuild-]<pkg>-package`.
  - Run at most 4 builds in parallel.
  - Test binaries go in `/var/jb/var/mobile/tmp` and are deleted afterwards.
- **Missing tools on the iPad.** If the iPad lacks a basic tool that is packaged neither here
  nor in Procursus (for example a debugger helper or a profiler), it may be packaged and
  installed. Record it in the "Tools added" section.

## Layout

- This file has the plan, the status of every batch, the build and test queue, and the merged
  questions.
- `port-review/<batch>.md` holds one batch's findings. Each one is written by the agent that
  reviewed that batch, and has these sections:
  - Findings
  - Fixed in source
  - Questions for the owner
  - Wiki facts and probes
  - Measurements
  - Not reviewed

## Out of scope

- **Legacy shim ports** that have no recipe or are in the skip list. Only note whether they can
  be deleted: `amethyst-ios`, `angle`, `babl`, `gegl`, `gexiv2`, `gimp`, `krita-lager`,
  `libreoffice`, `openjdk21`, `tigervnc-xserver`.
  - (O11) `tigervnc-xserver` and `krita-lager` are not deletable: `tigervnc.mk` and
    `krita-support.mk` apply them with DO_PATCH.
- **The repo's own programs:** iosc, the Xios app, xios-audiod, and the tweaks. They are not
  ports.

## Batches

Status values:
- `todo`
- `review` (an agent is running)
- `reviewed` (findings written; some fixes may wait for builds)
- `done` (every fix is built and tested on the iPad)

| Batch | Model | Scope | Status |
|---|---|---|---|
| O1 | opus | firefox, mozjs | reviewed |
| O2 | opus | webkitgtk-modern (also webkitgtk: say whether to delete it), epiphany, geary, hydrate/setup-webkit scripts | reviewed |
| O3 | opus | qtbase, qt610-cve, qt*-ios-fixes.sh (qtbase-wayland, qtdeclarative, qtwayland), qtdeclarative-ios-jit.patch, the inline seds in qt recipes | reviewed |
| O4 | opus | kwin (ports, kwin-ios-fixes.sh, kwin-ios-gpu-backend.sh, kwin-ios-gpu/), xdg-desktop-portal-kde | reviewed |
| O5 | opus | Plasma fix scripts: plasma-workspace (+ package-fixes), plasma-desktop (+ qml-fixes), plasma-mobile (+ qml-stubs), plasma-nano, plasma-pa, plasma-integration, plasma5support, libplasma, powerdevil (+ xiosbacklight), systemsettings (+ prune-actions), polkit-kde-agent-1, kscreen, libkscreen, layer-shell-qt, qqc2-desktop-style, ksvg-ios-negative-cache.patch | reviewed |
| O6 | opus | GNOME core: mutter (ports + linux-build/patches/mutter), gnome-shell, gjs, gnome-session, gnome-settings-daemon (ports + linux-build/patches), gnome-control-center, libgdm, accountsservice | reviewed |
| O7 | opus | Graphics: gl4es, mesa, mesa-demos (+ generate-xdg-shell), libepoxy, libglu, sdl2, sdl3 (+ smoke tests), gtk4, gtk+3.0 (+ gtkintl shim scripts) | reviewed |
| O8 | opus | Audio: portaudio, portmidi, pulseaudio (ports, pulseaudio-ios-fixes.sh, linux-build/audio module-xios-*), libsndfile, flac | reviewed |
| O9 | opus | Toolchains: swift-toolchain, swift-driver, rustc, go-toolchain, ios-sdk, python3.14, libffi, cmake, make, ninja | reviewed |
| O10 | opus | ladybird (port, recipe, recipes-ladybird/, ladybird-m0-patches.sh) | reviewed |
| O11 | opus | crispy-doom, xwayland, wayland, basu, tigervnc, krita, imv | reviewed |
| O12 | opus | Other KDE fix scripts: bluezqt, kactivitymanagerd, kate, kde-cli-tools, konsole, kpty, solid, xdg-desktop-portal-kde; the inline seds in kf6 recipes (kcodecs, kio, ktexteditor, okular, knotifications, kf6-common, ark, ksyntaxhighlighting, kidletime, kwindowsystem, kwayland, ...) | reviewed |
| S1 | sonnet | Wayland tools: foot, fuzzel, tofi, mako, dunst, waybar, swaybg, swayimg, slurp, grim, nwg-look, fcft | reviewed |
| S2 | sonnet | GNOME apps and libs: nautilus, gnome-terminal, gnome-text-editor, gnome-font-viewer, gnome-desktop, papers, zathura, evolution-data-server, folks, tracker, libadwaita, libdazzle, libwnck3, vte | reviewed |
| S3 | sonnet | System libs: curl, nghttp2, p11-kit, nettle, libxslt, pango, harfbuzz, appstream, colord, geoclue, polkit, upower, gcr3, ibus, libsigcplusplus, physfs, exempi, libgtop (+ libgtop_ios.c) | reviewed |
| S4 | sonnet | KDE apps (ports only): okular, gwenview, kate, kiconthemes, plasma-workspace | reviewed |
| S5 | sonnet | thunar, exo, xfce4-session, transmission, neofetch, btop, pasteboard-utils, mpv | reviewed |
| S6 | sonnet | Games: openttd, warzone2100, wesnoth, sfml, zero-ad, zero-ad-fcollada | reviewed |
| S7 | sonnet | Recipes A–K that have no port dir: inline seds, disabled features, `|| true`, wrong flags | reviewed |
| S8 | sonnet | Recipes L–Z that have no port dir: same as S7 | reviewed |

## Build and test queue

These are fixed in source but not yet built and tested. Each line gives the package, its new
version, what changed, and how to test it.

- foot 1.27.0+ios5 (S1): `foot --server`'s socket is created without SOCK_* flags (iOS refuses
  them), and the socket name uses only the file name of an absolute WAYLAND_DISPLAY (patch
  0004). foot-compat.h moved into patch 0005. Test: `foot --server`, then `footclient`.
  - `build_info/foot-compat.h` is now unused, but deleting a tracked file was blocked, so the
    owner should delete it.
- swaybg 1.2.2+ios2 (S1): built with gdk-pixbuf, so JPEG wallpapers load. Tested
  2026-12-19 in a niri session: PNG, JPEG and a JPEG with an orientation tag all draw
  correctly; a broken file logs an error and leaves swaybg running.
- nautilus 46.4+ios2 (S2): a new document made from a template now gets the current time
  instead of the template's (patch 0001). Test: New Document from a template, then check its
  mtime.
- vte 0.76.6+ios3 (S2): fdwalk uses proc_pidinfo and no longer fails with ENFILE when the
  limit is RLIM_INFINITY, and no longer puts an 80 KB array on the stack (patch 0001). Test:
  open gnome-terminal tabs, and also run it with `ulimit -n unlimited`.
- libgtop 2.41.3+ios3 (S3): proc argv keeps empty arguments instead of reading into the
  environment block. Test: run a process with an empty argument and look at it in a libgtop
  consumer.

### Built and tested
- **Work queue item 20, first part (2026-12-08; questions 44-47; details, tests, 3 questions and the files to delete in `port-review/WEBKIT-RENAME.md`):**
  - **webkitgtk-modern renamed webkitgtk** (44): recipe, port dir, hydrate script, make rules and variables (`DEB_WEBKITGTK_V`), epiphany/geary prerequisites, both target lists, docs. The four debs keep their names and stay at **2.54.0+ios6**: the existing build tree and stage were moved to the new name, so no WebKit rebuild was needed (`make -n webkitgtk-package` packs +ios6 from the moved stage). The sync removed the -modern copies and the 2.44 leftovers in Procursus. The unused Docker scripts `build-webkit-modern*.sh` go too.
  - **epiphany 43.1+ios7** (45): patch 0003 out. On the iPad in KDE, example.com rendered, no "Can't connect to a11y bus", and the AT-SPI bus started. Left installed (it replaced +ios6).
  - **WebGL** (47): get.webgl.org says WebGL is "disabled or unavailable"; no crash. Question 3 in the batch file.
  - **geary 46.0+ios3** (46): 0004 and 0003's GMime hunk out; new patch 0005, found on the iPad: Geary compared its realpath'd directory with the unresolved `/var/jb/usr` prefix, thought it ran from the build tree and loaded its web extension, plugins and schemas from there (since +ios1). With a throwaway HOME and a fake offline account the composer opened and typed text rendered in its WebKit editor. Purged afterwards with its 8 dependencies.
- **Work queue item 19 (2026-12-08; question 59; details, 5 questions and the files to delete in `port-review/TIGERVNC.md`) - BUILT AND DEVICE-TESTED 2026-12-08 (Xvnc passes; x0vncserver does not work against the KDE session's Xwayland, which is not caused by this build):** **tigervnc 1.16.2+ios2** (was 1.11.0+rootless5), with Xvnc built in an xorg-server **21.1.26** tree (was 1.20.11) via upstream's `xserver21.patch`. Both tarballs are sha256-pinned (they match FreeBSD's distinfo; the xorg-server .sig verifies). Patches: 0001 re-derived as an `XIOS` CMake option (also compiles `UnixPasswordValidator`, which the servers need to link), 0002 (`-z now`) kept, new 0003 (vncPresent `uint64_t`, which clang rejects on Darwin). HOST_NAME_MAX and CMake 4 patches dropped as obsolete. Server tree: popen patch rebased, new patch builds miext/rootless only for XQuartz in place of the recipe's sed. Also fixed the `etc/etc` and `libexec/libexec` packaging paths and the controls (libpam2, libxcvt0 added; libgl1, libgeneral0 dropped). All binaries have rpaths only under /var/jb, no OpenGLES, `general.xml` signing as before. Device test: Xvnc :17 started with VncAuth from a `vncpasswd` file under `/var/jb`, `xdpyinfo` and `xterm` ran against it, and a host-side VNC client over Tailscale logged in and read the framebuffer with the xterm window drawn (1280x800). Xvnc does not advertise MIT-SHM. `x0vncserver -display :0` (Xwayland) dies on its first X_GetImage with BadMatch, with or without `-UseSHM`; Xwayland does not offer MIT-SHM, so question 5's `shmget` crash does not occur but x0vncserver is unusable there anyway (details in `port-review/TIGERVNC.md`). Installed for the test, then purged. The owner deletes 4 old patch files in `x11/ports/tigervnc/patches/`.
- **Work queue item 18 (2026-12-08; question 62; details, 2 questions and the files to delete in `port-review/KRITA.md`) - BUILT AND DEVICE-TESTED 2026-12-08, PASSED:** **krita 6.1.0~prealpha+git20260730.5ea9d77+ios7**: patches 0004-0008, 0011 and 0012 (Qt 6.6 compatibility) are out of the series after checking each against Qt 6.10.3 headers and compiling the affected files without them; 0003 is cut to its iOS print-dialog part (still needed, `QT_FEATURE_printdialog -1`). All 157 Mach-O files link ANGLE, none OpenGLES.framework. FFTW3 is disabled explicitly because the sysroot's `FFTW3Config.cmake` is broken (the old build never had FFTW). Device test: installed from the LAN repo (with libquazip1-qt6, libunibreak7, libturbojpeg0), started in KDE, new 2480x3508 canvas, three injected strokes (two mouse, one pencil with pressure), brush preset docker switched presets, saved a .kra, closed and reopened it with the strokes intact, no new krita crash report. Purged with its three new dependencies. The owner deletes the 7 dropped patch files in `x11/ports/krita/patches/`.
- **Work queue item 17 (2026-12-08; questions 61 and 60; details, tests, 3 questions and the files to delete in `port-review/SDL2-BASU.md`):**
  - **xios-sdl2 2.32.10+ios6** (61): new patch 0007. `SDL_MainIsReady` started false because the iOS `SDL_main.h` defines `SDL_MAIN_NEEDED`, and only SDL's UIKit main (not in this Wayland build) set it; now it starts true with `SDL_XIOS_WAYLAND`, as SDL3 does. `SDL_AUDIODRIVER=coreaudio` was already gone from the session (xios-audio-server 0.1.1; no process on the iPad has any `SDL_*` variable), and xios-sdl2 picks PulseAudio by itself (dummy is demand-only). On the iPad, wesnoth 1.18.5+ios3 (unchanged binary) reaches its main menu with title music on `xios.monitor` (-20 dBFS RMS); both smoke clients start without `SDL_SetMainReady`. Installed for the test, then purged.
  - **openttd 15.3+ios7**, **crispy-doom 7.1+ios5**, **xios-sdl-smoke 1.0.4**: the per-app `SDL_SetMainReady` calls are gone (openttd 0007 and crispy-doom 0002 out of their series; crispy-doom got a `series`), crispy-doom's wrapper no longer maps `coreaudio`, all three depend on `xios-sdl2 (>= 2.32.10+ios6)`. crispy-doom drew E1M1 with music through PulseAudio chosen by SDL alone (`I_InitSound: SDL audio driver is pulseaudio`, -26 dBFS on `xios.monitor`); openttd opened its "Missing graphics" dialog. Purged afterwards.
  - **basu 0.2.1+ios2** (60): patch 0002 searches both built-in error tables and fills the peer pid from `LOCAL_PEERPID`. A probe on the KDE bus: `systemd1.NoSuchUnit` and `login1.NoSuchSession` went from EIO to ENOENT and ENXIO, and the bus peer pid from none to the session dbus-daemon's. mako (its one user) showed a notification sent with `basuctl`, and `makoctl list` read it. Purged afterwards.
  - The owner deletes: `x11/ports/openttd/patches/0007-xios-sdl-main-ready.patch`, `x11/ports/crispy-doom/patches/0002-xios-sdl-main-ready.patch`.
- **Work queue item 16 (2026-12-08; questions 56-58; details, tests, 6 questions and the list of files to delete in `port-review/XWAYLAND-IMV.md`):**
  - **xwayland 24.1.14+ios12** (56): patch 0002 rewritten. Without texture border clamp, glamor sets CLAMP_TO_EDGE and sends transformed RepeatNone pictures through its existing `RepeatFix` shader path. Also the version-matched wayland-scanner (1.24.0, meson log) and `@MEMO_PREFIX@` in 0001. An XRender test (64x64 ARGB picture, scaled 2x and rotated 30 degrees, on gray) had 62016 non-gray pixels outside the scaled image before and 0 after; the screenshots show tiled copies before and a single image after. xterm, glxgears and Dolphin (xcb) draw. Installed.
  - **imv 5.0.1+ios15** (57, 58): the Xwayland launcher patch is out, so `imv` runs `imv-wayland` like upstream. The series went from 11 patches to 4 (0003+0004+0009 and 0005+0007+0008+0010+0011 squashed, 0006 dropped). wordexp and timers come from xios-compat instead of `imv-compat.h` (plus `-D_DARWIN_C_SOURCE`, question 1 there). imv-wayland links ANGLE GLESv2 through meson, with no `install_name_tool`. Opened PNG and JPEG in KDE as native Wayland; zoom and pan work over IPC; `/tmp/.X11-unix` was untouched. GIF is not supported (libnsgif not packaged, question 2 there). Installed for the test, then purged (it was not installed before). (work queue item 15, question 64; details in `port-review/KCOREADDONS.md`): patch 0001 removes upstream's duplicate `munmap` in `KSDCMapping::detachFromSharedMemory`, and the recipe no longer routes iOS to the no-op cache. `.kcache` files come back (`plasma_theme_default.kcache` 16.9 MB, `kwinsession.kcache` 5.5 MB). A 600-icon KImageCache loop went from 208.8 ms (always cold) to 31.5 ms warm; cold stays 211 ms. Three session restarts with Dolphin and System Settings opened and closed: no new crash report, no jetsam. Installed on the iPad.
- **Tools follow-ups, work queue item 22 (2026-12-07; details, tests and questions in `port-review/TOOLS-FOLLOWUP.md`):**
  - **xwayland 24.1.14+ios11** (patch 0007): the stale `/var/jb/var/mobile/:0` was Xwayland's server reset re-binding KWin's `-listenfd` socket at its made-up relative address `":0"` in its cwd once its last client (KWin's WM connection) was gone. Reset now leaves fd-passed listeners alone. Reproduced with a standalone `-listenfd` Xwayland (one client created `:9`), gone after the fix; two KWin aborts left no `:0`. The stale file is deleted and `xdpyinfo` works from the home directory. Installed. Work queue item 16 must now use +ios12.
  - **qt6-tools 6.10.3+ios4**: qtdiag signed with `iosc-gpu-client-ent.xml` (its OpenGL section shows ANGLE Metal on the M1, OpenGL ES 3.0); qtdiag's Metal section guarded by `QT_CONFIG(metal)` (patch 0002; it no longer compiled since qt6-base +ios7). Installed.
  - **qdbusviewer 6.10.3+ios4** (new deb from `qttools.mk`, patch 0003): the install failed because Qt's SBOM step expects `.app/Contents/MacOS` while CMake builds a flat iOS-style bundle; now a plain `bin/qdbusviewer` with its desktop file, metainfo and icon, GPU entitlements. Opens in KDE and lists the session bus. Installed.
  - **libdrm2 2.4.120+ios3** (patch 0001): `drmGetFormatModifierVendor`/`Name` copied from libdrm's `xf86drm.c`, `drmGetDeviceNameFromFd` returns NULL; the 71 existing exports and the stubs are unchanged (question 91 still open). KWin loads it after a KDE restart. Installed.
  - **wayland-utils 1.3.0+ios2**: built with `-Ddrm=enabled`. Output unchanged on the iPad: KWin and iosc offer no linux-dmabuf or drm-lease. Installed.
- **Qt fixes, work queue item 14 (2026-12-07; details, tests and questions in `port-review/QT-FIXES.md`):**
  - **qt6-base 6.10.3-2+ios9** (+ios7 and +ios8 were built and superseded the same evening; tests ran on +ios8, whose libraries are the same; +ios9 is installed): `FEATURE_metal=OFF` (with `FEATURE_graphicsframecapture=OFF`, 54a); `FindGLESv2.cmake` uses ANGLE and never OpenGLES.framework (patch 0005, 50); `qtbase-wayland-ios-fixes.sh` became patches 0006-0008; qt6-base-dev drops the host-wrapper `qmake`, `qmake6`, `qtpaths`, `qtpaths6`. Not done: 49 (the typeinfo define is not proper) and the `wayland;offscreen` default (no CMake spelling); both are QT-FIXES questions. Tested after a KDE restart: Qt Quick (a folder view, the D-Bus-activated logout dialog with `QSG_RHI_BACKEND` emptied, Krita's welcome window from `krita.real`) uses OpenGL on ANGLE with no `QSG_RHI_BACKEND` and no crash; `qtdiag` from ssh runs offscreen.
  - **qt6-tools 6.10.3+ios3** (repack): `Replaces`/`Breaks: qt6-base-dev (<< 6.10.3-2+ios7)`; qt6-base-dev installs beside it (simulated on the iPad). Installed.
  - **qt6-declarative 6.10.3+ios5** (51, 52): the Flickable hunk is gone, the JIT and shortcut edits are `ports/qtdeclarative/patches` 0001-0002, and no dylib links OpenGLES.framework (50 did). A Plasma folder view, Kickoff, System Settings and the logout greeter drew with no crash; flick feel itself was not tested (no fling input). Installed.
  - **xios-session 1.0.86-40** (63): `QT_QPA_PLATFORM=wayland` with `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION=wayland-egl`. After the KDE restart the `No modifierkeyinfo backend for platform "wayland-egl"` warning is gone (1 per start before). No workaround tied to the old name was found to revert. Installed.
  - **Host Qt Linguist tools** (65): `host-qttools` in `qt6-common.mk`; 62 recipes no longer comment out `ecm_install_po_files_as_qm` and depend on it. **kf6-codecs 6.30.0+ios2** ships 102 `.qm` files (+ios1: 0). Installed. 21 frameworks with `poqm` translations pick it up at their next rebuild (list in QT-FIXES.md).
  - **mixxx 2.6.0~alpha+ios15** (50, 63): relinked; `mixxx.real` links ANGLE's GLES, not OpenGLES.framework; the wrapper sets `QT_QPA_PLATFORM=wayland`. On the iPad a test tone played with the waveform scrolling on a clean background. Installed.
  - The owner deletes (unused now): `x11/linux-build/recipes/qtbase-wayland-ios-fixes.sh`, `x11/linux-build/recipes/qtdeclarative-ios-fixes.sh`, `x11/linux-build/recipes/qtdeclarative-ios-jit.patch`.
- **qt6-tools 6.10.3+ios2** (diagnostic tools): ships `qdbus`, `qtdiag` and `qtpaths` (new patch `x11/ports/qttools/patches/0001-build-qtpaths-for-the-target.patch`; the recipe copies `qtpaths.cpp` from the qtbase tarball). qt6-base-dev's `qtpaths` is a wrapper script that runs the build host's binary, so qt6-tools `Replaces: qt6-base-dev` for those two paths. Tested in the KDE session on the iPad (see "Tools added to the iPad"). Installed.
- **wayland-utils 1.3.0+ios1** (new recipe `recipes/wayland-utils.mk`): `wayland-info`, built with `-Ddrm=disabled` because this tree's libdrm lacks `drmGetDeviceNameFromFd` and `drmGetFormatModifier*`. Installed and tested, see "Tools added to the iPad".
- **xdpyinfo 1.4.0+ios1** (new recipe `recipes/xdpyinfo.mk`, iceauth pattern, sha256 pinned). Installed and tested, see "Tools added to the iPad".
- **pkill 216.100.1+ios1** (new recipe `recipes/pkill.mk`, patch `x11/ports/pkill/patches/0001-ios-sysmon-from-sysctl.patch`): pgrep and pkill from Apple's adv_cmds, with the process table read through sysctl instead of sysmond. Installed and tested, see "Tools added to the iPad".
- **libsdl2-mixer-2.0-0 2.8.2+ios3 and libsdl2-image-2.0-0 2.8.12+ios2** (S8, details in `port-review/S8.md`): SDL2_mixer has MP3, FLAC, Opus and WavPack on (`Mix_Init` on the iPad went from Ogg only, `0x10`, to all five, `0xd9`); SDL2_image has TIFF, WebP, SVG, GIF and the other built-in loaders on (`IMG_Load` of a GIF, WebP, TIFF and PNG works). Tested by loading the built dylibs from `/var/jb/var/mobile/tmp` with a test program; not installed, since wesnoth and crispy-doom are not on the iPad. Test files deleted.
- **libexiv2-28 0.28.9+ios3** (S7, details in `port-review/S7.md`): XMP (system libexpat) and Brotli on. A test program linking it encodes and decodes an XMP packet on the iPad (`enc 0 dec 0 count 2 rating 4`). Installed on the iPad; the test binary was deleted. Gwenview was not started on a real XMP image.
- **openttd 15.3+ios6, warzone2100 4.7.0+ios3, 0ad 0.27.1+ios2** (S6, details in `port-review/S6.md`): openttd has LZO and
  OpusFile on and a new patch 0008 so its HTTP code finds `/var/jb/etc/ssl/cert.pem` (the iPad log went from "HTTPS will
  not work" to "Using certificate file"); warzone2100 has an absolute compiled-in `WZ_DATADIR` and no `--datadir` in the
  launcher (menu drawn, `base.wz` read); 0ad carries the xios-sdl2 rpath instead of `DYLD_LIBRARY_PATH` (`0ad.real
  --version` loaded libSDL2 from `lib/xios-sdl2`; the game itself not started, the data deb is 1.7 GB). All purged from the iPad.
- **fontconfig 2.17.1+ios3** (O10, details in `port-review/O10.md`): fonts.conf now lists `/var/jb/usr/share/fonts` (it listed the nonexistent `/var/jb/share/fonts`, and Darwin's default list has no `share/fonts`), so Source Code Pro from xios-desktop-defaults is indexed: `fc-list` 1389 faces instead of 1385, default `monospace`/`sans-serif` matches unchanged. Installed on the iPad. Ladybird itself was not rebuilt: patches 0002 (no longer creates `.build_complete`) and 0005 (duplicate condition) changed without changing the output.
- **iceauth 1.0.11+ios1** (question 35): new recipe `recipes/iceauth.mk` (xauth pattern, tarball pinned by sha256 because the x.org PGP key is not in the host keyring), control and changelog added. On the iPad as mobile: `add`, `list` and removal work on a `test.ice` file, `iceauth -V` prints `iceauth 1.0.11`, test files deleted. Removal needs the key form, `remove protoname=ICE` or `netid=...`; the positional form `remove ICE ...` removes 0 entries (upstream syntax, not a bug of the port). xfce4-session's configure passes `ICEAUTH=/var/jb/usr/bin/iceauth`, which is where the deb installs it (recipe read, not rechecked inside the built binary).
- **btop 1.4.8+ios6** (question 32, details in `port-review/S5.md`): built with the private libc++ 23 headers, the libc++ 15 rewrite dropped, the sensor guards kept as the new patch 0001. All 155 libc++ imports exist on the iPad; it draws cpu, mem, net and proc in a pty and exits 0; CPU over 30 s matches +ios5 (1.75 %). The owner deletes `x11/ports/btop/patches/0001-ios-libcxx15-no-expected-no-ranges-to.patch` (already out of `series` and of `build_patch`).
- **okular 26.08.1+ios3** (questions 29-30): TIFF generator on (libtiff5 dependency) and `USE_DBUS=ON`. A 3-page TIFF and a PDF draw in KDE; okular registers `org.kde.okular-<pid>` on the session bus; `--unique` reuses the window when the running instance was also started with `--unique`. No new crashes. okular removed again (S4.md, question 31 added).
- **libwoff2-1 1.0.2+ios2 and libdazzle-1.0-0 3.44.0+ios2** (2026-12-07, details in `port-review/RPATH.md`): woff2's dylibs had the relative `LC_RPATH lib`, now `/var/jb/usr/lib` (absolute `CMAKE_INSTALL_LIBDIR`); libdazzle's cross file no longer adds a `build_base` rpath (meson still adds one, open question in RPATH.md). PACK now warns about any host-path or relative rpath, and `x11/tools/scan-deb-rpaths.py` lists them (122 debs still have one). Both installed on the iPad; a woff2 test program and a libdazzle `dlopen` test ran there with the new libraries and were deleted.
- **After the owner's deletions in 36 (2026-12-06):**
  - **libsdl3-0 3.2.30+ios4 and xios-sdl2 2.32.10+ios5** (patch 0007 dropped): both smoke
    clients pick ANGLE Metal on the M1 in KDE. libsdl3-0 is upgraded on the iPad; xios-sdl2
    and the smoke package were removed again.
  - **transmission 4.1.3+ios2** (patch 0002 dropped, utils.mm built): `transmission-show`
    decodes a cp1251 torrent name ("Война и мир ... Толстой") correctly. A short 6-letter
    name came out as cp1252: the detector can't tell from so little text, as on macOS.
    The package was removed again.
   - 2026-12-06 (questions 27-28, details in `port-review/O6.md`): gnome-shell 46.0+ios4 and
   libgtk-3-0 3.24.52+ios3 with atk-bridge re-enabled (gnome-shell now depends on at-spi2-core). In
   the GNOME session the Shell activates `org.a11y.Bus` and the registry, and the registry lists
   `gnome-shell` plus a GTK3 test window (`gtk-builder-tool`); bus launcher, a11y dbus-daemon and
   registryd idle at 0 CPU and 0 wakeups in 60 s. Question 28 not built: the GNOME brightness slider
   already works through `xios-hwbridged`'s gsd-power shim (slider at 70% set the panel to 750/1000,
   read back from BackBoardServices), gsd-power needs GnomeRR (GTK3 gnome-desktop) and no gsd plugin
   starts in GNOME at all; new questions 27a, 28a, 28b.
   - 2026-12-06 (question 26, details in `port-review/O6.md`): gnome-shell 46.0+ios5 built with
   EDS (patch 0001 is now the EDS flavor; `GNOME_SHELL_WITH_EDS` removed; depends on
   evolution-data-server and libical3). In the GNOME session the Shell activates
   `gnome-shell-calendar-server`, a libecal test event shows under "Today" in the date menu at the
   right local time and disappears live when removed; the server and the three EDS daemons idle at
   0 CPU and 0 wakeups in 60 s; Shell start 2.3 s vs 2.4 s on +ios4. New questions 26a (EDS can't
   find the iOS local time zone) and 26b (GNOME's per-run config/data homes drop the calendar).
   - 2026-12-06 (question 41, details in `port-review/O7.md`): gl4es 1.1.6+git20261111.8b1a3da+ios7.
   A destroyed GLX window's IOSurface pbuffers are freed (nothing called `xios_iosurface_forget`
   before; patch 0004 hooks context and window teardown, GL objects of a non-current context
   are queued per context), and a swap fails instead of spinning when the X connection breaks.
   On the iPad (`ports/gl4es/tests/glx-cycle.c`, 512x512): 50 window cycles went from +3.09 MB
   per cycle (172 MB) to a plateau near 50 MB that stays flat to 150 cycles; with the X socket
   cut, +ios6 spun at 100% CPU, +ios7 ran the IO error handler and exited at once.
   - 2026-12-06 (question 39): crispy-doom 7.1+ios4, openttd 15.3+ios4, wesnoth 1.18.5+ios3: the
   launchers no longer set `DYLD_LIBRARY_PATH`; the binaries carry `LC_RPATH
   /var/jb/usr/lib/xios-sdl2` first. crispy-doom (Freedoom E1M6 drawn, SDL audio up) and openttd
   (window and its missing-graphics dialog drawn) tested in the KDE session; wesnoth loads all
   libraries but exits at `SDL_Init` (no `SDL_SetMainReady`, same without the change; see
   O11 "Question 39"). Details in port-review/O11.md.
   - 2026-12-06 (question 21): xios-compat-dev 1.0.0-1, new header-only recipe
   (`recipes/xios-compat.mk`, headers in `x11/packages/xios-compat/include/xios-compat/`, tests in
   `x11/packages/xios-compat/tests/`). Installed on the iPad; the 204 checks of
   `test-xios-compat.c` pass as root and as mobile, built on the host and with the iPad's own clang
   against the installed headers, and the same tests pass against glibc. grim 1.4.1+ios2
   (xios-wordexp.h instead of patch 0002): installed; a screenshot with no file name went to
   `XDG_PICTURES_DIR="$HOME/xc-pics"` from user-dirs.dirs. fuzzel 1.12.0+ios3 (xios-threads,
   uchar, stdlib, pipe2, timers, semaphore instead of patch 0003): installed; dmenu and launcher
   modes draw in the KDE session. Found while testing, not caused by it: with the session's
   `LANG=en_US.UTF-8`, `setlocale(LC_CTYPE, "")` falls back to "C" on iOS and fuzzel shows UTF-8 as
   Latin-1 (+ios2 does the same); with `LC_ALL=UTF-8` +ios3 shows `té`, `béta`, `€uro` correctly.
   - 2026-12-06 (questions 22-24, details in `port-review/O5.md`): plasma-mobile 6.7.5+ios25, built and
   installed. It restores upstream's ScreenShot2 call (patch 0001 replaces pipe2), restores upstream's
   AudioInfo.qml on plasma-pa, and drops the dead home-kill helpers (6.1 paths, never applied on 6.7.5, so
   home already ran minimizeAll()). **Not tested on the device**: the mobile shell does not load
   on the iPad with +ios24 or +ios25. The screen is black, and the log says
   `mobileshell.rotationplugin is not installed`. A new O5 question covers it.
   - 2026-12-06 (question 37, details in `port-review/O1.md`): xios-session 1.0.86-39. The KDE
   session no longer exports `DYLD_LIBRARY_PATH` (profiles `kde-kwin`/`plasma-egl`, the
   `xios-session-lib.sh` fallback and `run-kde-plasma.sh`). A sweep of 2219 Mach-Os on the iPad
   found no library that only the variable resolved, so no binary was rebuilt (libgtk-4's
   leaked build_base rpath is noted, and nothing fails from it). KDE was restarted. KWin, the panel,
   Konsole, Dolphin, System Settings, es2gears_wayland and Firefox run, ANGLE loads from
   `/var/jb/lib/angle`, and no dyld errors or new crashes appeared.
   - 2026-12-06 (O9, details in `port-review/O9.md`): no package rebuilt. Every installed
   toolchain compiled and ran a test program on the iPad (Swift, C++, Rust with a proc macro
   and build.rs, Go with cgo, CMake with Ninja and Makefiles, make, Python ctypes with
   libffi). **The iPad's iPhoneOS27.2 SDK was at patch level 1** (no ios-sdk patches):
   `std::pmr` linked and then crashed at launch. Its 5 patched files were copied from the host
   SDK (level 4), and after that the same program fails at link time. Proposed O9 questions:
   keep the iPad SDK in step (package it), sign user builds with fewer entitlements than
   general.xml, and make's `$(SHELL)` under `SHELL = /bin/sh`.

- Wave 1 additions (2026-12-05), building now:
- libgtop +ios4: empty argv[0] fix (S3).
- nghttp2 1.70.0+ios2: the +ios1 deb really contained 1.61.0 because a stale build tree was
reused, and a guard now prevents that (S3, high). Test: `curl --version` shows nghttp2/1.70.0.
- ibus +ios3: `@MEMO_PREFIX@` in patch 0002 (S3).
- kwin +ios19 (O4):
- It now gets other clients' executable paths with proc_pidpath, so the restricted
protocols can be granted.
- Fixed a dangling tablet pointer in patch 0003.
- The redundant signing loop is gone.
- Test: the plasmashell task manager. This also needs question 4.
- pulseaudio 17.0-9+ios7 (O8), with `make rebuild-pulseaudio-package`:
- Fixed a Mach port leak in patch 0002 (pthread_mach_thread_np).
- `xios-pulse.sh` now matches the daemon by executable name, so `tail pulseaudio.log` no
longer counts as a running daemon.
- Test: restart audio, then play a tone and record it back.
- flac 1.3.4+ios2 (O8, repack only): the m4 files go to `share/aclocal`.
- firefox 161.0+ios10 (O1, high), with `make rebuild-firefox-package`, which takes hours:
- Patch 0010 builds the SIGCHLD process watcher. Before, the watcher was a no-op, so exited
content processes stayed zombies and hung children were never killed. A child is also
killed and reaped when `task_for_pid` fails.
- Patch 0016: the IOSurface texture cache no longer deletes the textures of a frame that is
still on screen.
- Test: open and close many tabs, then check `ps` for zombie children. Also play two videos,
one paused and one playing.
- Repackaged only, for the schema postinst (S2): gnome-terminal +ios2 and
evolution-data-server +ios3. Neither is installed on the iPad.
- dunst 1.13.2+ios3 (S1): SYSCONFDIR is now `/var/jb/usr/etc/xdg`, so dunst finds its
dunstrc outside a session. Test: `env -u XDG_CONFIG_DIRS dunst -verbosity info`.
- grim (S1): grim-compat.h moved from build_info into patch 0002. The bytes are the same, so
there is no bump. `build_info/grim-compat.h` is now unused (see question 9).
- O5, building now:
  - **plasma-workspace +ios21:**
 - The six applets the default panel uses are built again. Since the 6.7 port the
   keep-list matched nothing: clipboard, lock_logout, analog-clock, activitybar,
   manage-inputmethod and margins-separator were missing.
 - The digital clock keeps ICU.
 - The wallpaper settings are no longer written twice.
  - **plasma-desktop +ios17:** no `/var/jb/var/root/Desktop` any more, and a missing QML file
 now fails the build.
  - **layer-shell-qt +ios2:** eight warnings per popup are now debug level.
  - Test: the panel shows the clipboard, lock/logout and the clock, and the log has no
 layer-shell warnings.
  - **2026-12-06 build result:**
 - layer-shell-qt +ios2 was built and installed. After a KDE restart the log has 0
   `layershellqt-ios` lines, against 6 before.
 - **plasma-desktop and plasma-workspace fail to configure**, and this is not caused by the
   O5 edits. KF6WindowSystem has been built with X11 since 2026-11-30 (+ios3, for KWin's
   Xwayland):
   - Its config runs `find_dependency(X11)`, and its target links `X11::X11` publicly.
   - ECM's KDECMakeSettings sets `CMAKE_DISABLE_FIND_PACKAGE_X11` on Apple unless
     `APPLE_FORCE_X11` is on.
   - So every KDE package that reaches KF6WindowSystem, directly or through KIO, fails on its
     next rebuild.
   - These two have not been rebuilt since then. See the question about it below.

- O6, building now:
  - **mutter 46.0+ios23:** the Xios input socket is watched with `g_unix_fd_add` instead of an
 8 ms poll timer, which woke GNOME Shell 125 times a second while idle. The kqueue-select
 probe shows kqueue fds work with select and poll. Test: GNOME input (tap, type, soft
 keyboard), and the input client drops at once when the Xios app is killed.
  - **libgdm 46.0+ios3 (repack):** a postinst compiles the `org.gnome.login-screen` schema.
  - gnome-shell has no bump: the EDS patch flavour applies again, the gjs path comes from
 meson's prefix, and the redundant signing loop is gone.

- **GNOME Shell crashed at every start (found 2026-12-06 while measuring O6's mutter
  change):**
  - Mutter's `mkdir("/tmp/.X11-unix", 01777)` gets 0700 through the umask. The second
 display socket's check then refuses the directory: "Directory is not writable".
  - That g_error aborts the Shell, and gjs's abort handler recurses until it segfaults:
 exit 139, with the crash report in `gjs_dumpstack`.
  - Fixed by **mutter 46.0+ios24**: patch 0005 runs chmod 1777 after mkdir, as xtrans does.
 It is building.
  - The gjs handler recursion (SIGABRT → dumpstack → SIGSEGV) is a separate low finding,
 still open.
- S4: okular.mk lost four dead edits and kate.mk a doubled plugins directory. The output is
  unchanged, so there is no bump. kwrite +ios3 ships `kio_kateexec.so` twice (question
  below).

- S5 and the Xfce packaging fix, building now:
  - **pasteboard-utils +ios4 (high):** `pbcopy` stored only the first 16 KB of piped input
 (patch 0003).
  - **neofetch +ios3:** finds sysctl in `/var/jb/usr/sbin`. Before, it showed "Uptime:
 20793 days" and no memory line. Also fixed: GPU names, and the recipe's version sed.
  - **mpv +ios7:** the `libz1` dependency is added.
  - **xfce4-session +ios2** (S5), plus **garcon, libwnck3, xfdesktop, xfce4-panel,
 xfce4-settings, xfce4-appfinder and xfwm4 +ios2** (orchestrator): their packages put
 files under `/jb` instead of `/var/jb`, because of the package rule's `cp -a` of the
 prefix. Repack only.
  - thunar and exo are bumped to +ios3 with no code change, because the published index
 already has +ios2.

   - 2026-12-06 (O12, details in `port-review/O12.md`): **kf6-guiaddons +ios3** (Wayland half:
   Klipper now sees `wl-copy` from another client, before it got `""`), **kf6-declarative +ios2**
   (KGlobalAccel), **kf6-kio +ios2** (seds into patch 0001, HAVE_WAYLAND), **kf6-texteditor +ios2**
   (layout-cache leak), **kactivitymanagerd +ios2** (+ios1 had been compiled from a stale Plasma
   6.1 tree). All installed; after a KDE restart KWin, kactivitymanagerd and plasmashell run,
   the panel draws, and `org.kde.ActivityManager` answers (serviceVersion 7.0.0, one current
   activity). Proposed O12 questions: `QT_QPA_PLATFORM=wayland-egl` disables KDE Wayland code;
   KSharedDataCache's EXC_GUARD is upstream's double munmap (probe `munmap-gap`); host Qt has no
   LinguistTools. Owner to delete: `recipes/kactivitymanagerd-ios-fixes.sh`.
   - 2026-12-06 (O11): **tigervnc 1.11.0+rootless5** (`make -i` removed, so build errors are no
   longer ignored). Installed on the iPad; `Xvnc :7` created its X socket and listened on port
   5907. Purged afterwards (it was not installed before).
   - 2026-12-05: foot +ios5, swaybg +ios2, vte +ios3, libgtop +ios3 and nautilus +ios2 were
   built and installed on the iPad.
   - **foot:** `foot --server` started, and `footclient sh -c ...` ran its command and
   returned 0. This was broken before.
   - **swaybg:** `swaybg -i t.jpg` ran without "Failed to read background image".
   - **vte:** kgx ran its child under `ulimit -n unlimited`.
   - nautilus +ios3 and gnome-text-editor +ios4 (schema postinst, S2): the postinst
   recompiled `gschemas.compiled` on install.
   - pulseaudio +ios7 and flac +ios2 (O8), installed 2026-12-05:
   - PulseAudio restarted with `xios_pulse_start`, and the xios and xios.cue sinks came up
   unmuted at 100%.
   - A tone recorded back from xios.monitor showed 0 phase jumps over 8 s, so no dropouts.
   The amplitude dips were the silence before and after the tone.
   - `_xios_pulse_running` gives the right answer both as root and as mobile.
   - libflac-dev has `libFLAC.m4` in `share/aclocal`.
   - 2026-12-06:
   - **nghttp2 +ios2:** `curl --version` shows nghttp2/1.70.0.
   - **libgtop +ios4:** installed.
   - **firefox +ios10:** a `kill -9` content child was reaped with no zombie, and quitting
   Firefox left no processes.
   - **kwin +ios19:** the session restarted and runs. The task manager still says
   "PlasmaWindowManagement protocol hasn't activated" until question 4 is decided.
   - ibus +ios3 is built but not installed on the iPad.
   - **dunst +ios3:** the binary carries `/var/jb/usr/etc/xdg`, and dunstrc is there. dunst
   was not installed before, so it was installed for the check and then purged again.
   - **mutter +ios24 and libgdm +ios3 (2026-12-06):**
    - GNOME starts again after `/tmp/.X11-unix` was deleted; mutter made the directory
      drwxrwxrwt.
    - A tap on Activities opened the overview.
    - Killing the Xios app dropped the input clients 11 ms later.
    - Idle cost, measured with the new probe `probes-ios-platform/proc-rusage.c` over 60 s
      (results file beside it):
      - +ios22: 0.84% CPU and 220.8 interrupt wakeups/s.
      - +ios24: 0.35% CPU and 1.4 wakeups/s.
    - Wiki fact to add: `ps -o time` reads 0 on iOS for most processes, so use
      proc_pid_rusage.
  - **S5 packages (2026-12-06):**
    - **pbcopy +ios4:** 405,264 bytes in, 405,264 out, and a slow two-part producer was stored
      whole. pbcopy still logs "Data copied to clipboard." to stderr with NSLog, which is
      noise (low).
    - **neofetch +ios3:** "Uptime: 11 hours", "GPU: Apple Designed GPU (M1)", and a Memory
      line.
    - The Xfce debs and xfce4-session +ios2 now contain only `/var/...`; they are not
      installed on the iPad.
    - mpv +ios7 is built but not installed on the iPad.
  - **Owner-approved changes (2026-12-06):**
    - **swayimg +ios3:** GIF, SVG, TIFF, WebP and EXIF are on, and libgif is built from
      Procursus's recipe. Patch 0005 guards `RSVG_UNIT_CH`, because librsvg is 2.56.6. A test
      GIF, WebP, TIFF and SVG each opened in the KDE session with no error in swayimg's output.
      Only the logs were checked, not the screen.
    - **libibus-1.0-5 +ios4:** installed. The ibus daemon deb is no longer built.
    - **papers +ios2** (TIFF and comics) and **dunst +ios4 / mako +ios2** (`Conflicts:`) are
      built. None of them is installed on the iPad.
  - **Questions 10 and 11 (2026-12-06, details in O8.md):**
    - **pulseaudio +ios8:** the sink's hardware volume runs on a `xios-sink-vol` worker
      thread. With sysintd not answering, each volume change took 28.5 ms instead of 224 ms.
      A 24 s tone recorded back had 0 silent 5 ms blocks, against about 2,090 before. The
      volume follows the last value.
    - **libportaudio2 +ios4** (patch 0004): paComplete and paAbort now stop the iOS host as
      macOS does. The stream is inactive within 1.1 ms and the finished callback fires once.
      Normal playback is unchanged: 940 callbacks in 5 s.
    - **New bug:** PortAudio through the PulseAudio host stops calling back after 5-7 s and
      hangs in `Pa_StopStream`. It is being investigated, together with questions 9 and 12.
  - **plasma-workspace +ios21 (2026-12-06, built with option 25(a)):**
    - Question 4 works: `/var/jb/usr/bin/plasmashell` links to the bundle, the
      "PlasmaWindowManagement protocol hasn't activated" warning is gone after a KDE restart,
      and a grim screenshot shows Konsole in the task manager.
    - The file list differs from +ios20 only by the two links, the six applets, the
      changelog and `share/kstyle/themes/qtgtk.themerc`.
    - **But (a) has side effects:**
      - A dozen of its libraries now link `@rpath/libX11.6.dylib`, through KF6WindowSystem's
        public `X11::X11` link; +ios20's didn't.
      - plasma-desktop fails: once X11 is findable its pager sets HAVE_X11 and includes
        `xwindowtasksmodel.h`.
      - Each package's own `find_package(X11)` turns on its X11 code.
    - **The owner chose refined (b) (2026-12-06):**
      - kwindowsystem patch 0001 links X11 PRIVATE and leaves `find_dependency(X11)` to static
        builds (kf6-windowsystem +ios4).
      - The `KF6_CMAKE_FLAGS` change and the XCB=FALSE additions are reverted.
      - FIX_STRATEGIES 8.77 is rewritten to match.
      - **Built and installed:** kf6-windowsystem +ios4, plasma-workspace +ios22, and
        plasma-desktop +ios17 (which builds again).
      - No binary in plasma-workspace or plasma-desktop links libX11 or xcb.
      - After a KDE restart, KWin and plasmashell run, there is no PlasmaWindowManagement
        warning, and Konsole shows in the task manager.
      - Sync trap: `--only kwindowsystem` does not copy `kf6-windowsystem.changelog`; name
        the deb too (`--only kwindowsystem,kf6-windowsystem`).
  - **Audio follow-ups (2026-12-06, details in O8.md):**
    - **libportaudio2 +ios5** (patch 0005) fixes the PortAudio-through-PulseAudio stall. Two
      functions put 768,800-byte arrays on libpulse's mainloop thread, whose stack on Darwin
      is 512 KiB (8 MiB on Linux). The thread faulted, and `Pa_StopStream` then waited
      forever.
      - After the fix: 5646 of 5625 callbacks in 30 s, no gaps, a clean exit, and input at
        48018 frames/s.
      - This was probably also hurting Mixxx's PulseAudio route; not checked.
    - **pulseaudio +ios9:** the resampler is ffmpeg. PulseAudio's CPU with a 44.1 kHz stream
      went from 8.87% to 9.51% of a core, and tone-to-other from 27.7 dB to 79.1 dB.
    - **libsndfile1 +ios2:** MP3 read and write, checked with a round trip on the iPad;
      `paplay` and `sndfile-info` open MP3 files. A jailbreak copy of `mpg123.mk` now stages
      into build_base.
  - **firefox 161.0+ios11 (questions 13-16, 2026-12-06, details in O1.md):**
    - The parent process has its JIT back: a JS loop went from about 1170 ms to 83 ms.
    - about:support shows hardware video decoding available; VP9 goes through VideoToolbox.
    - WebGL runs on ANGLE through the rpath.
    - Processes carrying `DYLD_LIBRARY_PATH` went from 31 of 32 to 0 of 31 when started
      outside a session.
    - No zombies after closing 10 tabs.
    - WebMIDI needed midir with CoreMIDI. WebSerial stays off, because iOS only has fake
      test ports.
    - libmozwayland is no longer shipped.
    - Not tested: a real MIDI device, getDisplayMedia, GNOME and iosc sessions.
  - **Stale build trees (question 7, 2026-12-06):**
    - `EXTRACT_TAR` now records its tarball in `<tree>/.xios-source` and re-extracts on a
      mismatch (procursus-common-edits.py; FIX_STRATEGIES 8.78; AGENT_GUIDE Clean Rebuilds).
    - Rebuilt from fresh trees: libexiv2-28 0.28.9+ios2 (was 0.28.3 inside), libgmime-3.0-0
      3.2.15+ios2 (was 3.2.7), libpng16-16 1.6.59+ios3 (was 1.6.50), and libsqlite3-1
      3.53.4+ios4 (was 3.52.0).
    - Upgraded on the iPad, where libgmime isn't installed. There the libraries report
      sqlite 3.53.4, libpng 1.6.59 and exiv2 0.28.9, and grim writes a PNG with the new libpng.
  - **xios-sdl-smoke 1.0.3 (O7, 2026-12-06):** 1.0.1's SDL2 client could not start (dyld: no
    `libSDL2-2.0.0.dylib`, since xios-sdl2 lives in `lib/xios-sdl2`). It now has an rpath there,
    and both clients link ANGLE's EGL/GLES by path (a rebuild had picked mesa's
    `libGLESv2.2.dylib`). In the KDE session both printed `XIOS_SDL_SMOKE_READY ... ANGLE Metal
    Renderer: Apple M1 GPU`, and a screenshot shows the SDL2 window drawn. xios-sdl2 and the
    smoke package were purged again afterwards.
  - **The stale-tree sweep missed kactivitymanagerd** (found by O12). Its +ios1 had been
    compiled from a Plasma 6.1 tree, because the sweep only checked recipes whose version
    string wasn't in their tree. It is rebuilt from 6.7.5 as +ios2. Trees extracted since
    the EXTRACT_TAR change are protected; older ones still rely on `rebuild-`.
  - **libgtop and nautilus:** installed only. The changed code paths (argv of a process with
   an empty argument; a new document from a template) were not exercised.
   - `build_info/fuzzel-compat.h` and `build_info/grim-compat.h` (both now unused)
   - `ports/transmission/patches/0002` and its series line (question above)
   - optional: `build_info/gnome-session.changelog` (O6 created it; it is accurate, so it can stay)
   - `recipes/powerdevil-xiosbacklight.cpp` and `.h` (the 6.1 versions, never used with 6.7)

## Owner answers (2026-12-06, by the numbers below)

- **Do:**
  - 1 yes.
  - 2 yes, as its own task.
  - 4 recommended (a), but it waits on 25.
  - 5 package the xdg-desktop-portal front end.
  - 8 yes, ship only the library.
  - 10 the worker thread, if it works.
  - 11 match macOS.
  - 13 and 14 recommended.
  - 15 replace the wrapper's DYLD_LIBRARY_PATH with an rpath.
  - 17 keep mozjs-jit: measure its gain, and exclude it only if the gain is negligible and it
    has drawbacks.
  - 18 turn on every swayimg format.
  - 20 `Conflicts:` if dunst and mako are mutually exclusive (they are: both own
    `org.freedesktop.Notifications`).
- **After the explanations (2026-12-06):**
  - 3 test EDS on the iPad.
  - 6 option (b): ship pnp.ids from hwdata.
  - 7 scan for stale build trees and put the behaviour in the wiki.
  - 9 try ffmpeg.
  - 12 enable MP3 in libsndfile.
  - 16 remove libmozwayland.
  - 19 leave waybar as it is.
- 25 (a), after the XCB explanation:
  - `kf6-common.mk`'s `KF6_CMAKE_FLAGS` now has `-DAPPLE_FORCE_X11=ON
    -DAPPLE_SUPPRESS_X11_WARNING=ON -DCMAKE_DISABLE_FIND_PACKAGE_XCB=TRUE`.
  - kwin, kwindowsystem and xdg-desktop-portal-kde add `-DCMAKE_DISABLE_FIND_PACKAGE_XCB=FALSE`,
    so they are unchanged.
  - 4 goes into the same plasma-workspace +ios21 build: plasmashell and plasmawindowed links
    in `plasma-workspace-ios-package-fixes.sh`.
  - **Superseded (2026-12-06):** (a) switched on KDE packages' own X11 code (plasma-desktop's
    pager failed) and linked libX11 into Plasma, so the owner chose a refined (b):
    kwindowsystem patch 0001, with the (a) flags reverted (see "Built and tested").
- **Second round (2026-12-06, evening):**
  - 21 unify the shims. The owner asks whether they should be a Procursus recipe the others
    depend on, with a -dev deb for on-device development, and whether the 27.x SDK would
    remove the need.
  - 22 recommended: restore upstream's ScreenShot2 call.
  - 23 go straight to plasma-pa's QML binding.
  - 24 close only the active window, if killing on the home gesture is the right behaviour at
    all. The owner asks why it isn't just "go home and leave the app in the background".
  - 26 wait for the EDS test (3), which hasn't run yet.
  - 27 re-enable atk-bridge.
  - 28 enable both the gsd backlight patch and the power plugin.
  - 29 okular TIFF on. 30 okular `USE_DBUS=ON`, try it.
  - 31 drop the duplicate plugins copy at the next kwrite rebuild.
  - 32 build btop against the private libc++ 23 headers and drop the rewrite.
  - 33 and 38: edit the series and give the owner the path to delete (done; see 36).
  - 34 the owner needs more context.
  - 35 package iceauth.
  - 36 was misplaced in the list; fixed, with full paths.
  - 37 sweep, then (a). Fix any gaps the sweep finds in the binaries (rpaths or install
    names) instead of relying on the environment variable.
  - 39 yes: rpaths in the crispy-doom, openttd and wesnoth wrappers.
  - 40 the owner asks whether the mesa patch is useful.
  - 41 the owner leans to (a) but isn't sure.
  - 42 yes; the owner deletes the files at the paths in 36.
- **Third round (2026-12-06, late):**
  - 26: go. Select `patches-eds` in the gnome-shell recipe, add the evolution-data-server
    dependency, rebuild and test the date menu. Queued after the GNOME 27-28 agent, because
    it is the same session.
  - 36: the owner deleted the files. Still present: the optional `gnome-session.changelog`
    and the now-empty `x11/ports/nghttp2/patches` and `x11/ports/curl/patches` folders
    (git ignores empty folders). Procursus's synced copies of the curl and nghttp2 patches
    were removed by hand: the sync doesn't clean a port whose patch folder is empty. They
    were dead patches, so there is no rebuild. transmission +ios2, xios-sdl2 +ios5 and
    libsdl3-0 +ios4 are building.
  - Sync fix (owner's request): `x11/tools/sync-procursus.py` now deletes a file from
    Procursus when it is gone from the jailbreak repo, the script had pushed it, and it is
    unchanged since. A changed copy is kept with a warning, and an emptied `build_patch/<pkg>`
    folder is removed. Tested in a sandbox: the old script left the deleted patch, the new
    one removes it. A full sync then removed the 8 files the owner deleted.
- Not yet answered: 43 to 85.
- **Work queue from the second round, one agent at a time, in this order:**
  1. Resume O9 (toolchains). It was cut off by the usage limit.
  2. 37: sweep every Mach-O in the installed KDE debs for missing rpaths or install names
     (and `/var/jb/lib/angle` for ANGLE users). Fix the gaps in the recipes, then drop
     `DYLD_LIBRARY_PATH` from the `kde-kwin` and `plasma-egl` profiles and the
     `xios-session-lib.sh` fallback. Test a KDE session.
  3. Done (2026-12-06): EDS tested on the iPad (details in O6.md):
     - D-Bus activation works, and a local event and a contact were created, read back and
       deleted.
     - Idle cost is about 0, and the factories exit when unused.
     - The packages were purged afterwards.
     - For 26: gnome-shell has no calendar server, because the no-EDS patch removes it. The
       agent recommends (a): select `patches-eds`, add the EDS dependency, rebuild gnome-shell
       and test the date menu. Waiting for the owner.
  4. Done as far as possible: plasma-mobile +ios25 (see 69; the shell doesn't load yet).
     24, 22, 23, in one plasma-mobile rebuild:
     - 24: restore upstream's minimize on the home gesture. The kill replaced it, probably
       because the task model was empty before kwin +ios19 and plasma-workspace +ios21.
     - 22: ScreenShot2.
     - 23: the plasma-pa QML binding.
  5. 21: a shared header-only `xios-compat` recipe, with a `xios-compat-dev` deb for
     on-device builds. Then move the ports' shims to it as they are rebuilt.
     - Done 2026-12-06: `xios-compat-dev 1.0.0-1`, grim +ios2 and fuzzel +ios3 moved (see
       "Built and tested"; how to use it: FIX_STRATEGIES 8.79).
     - Still to move, each at its next rebuild (port: file it uses now -> shared header):
       - foot: `ports/foot/patches/0003-darwin-uchar-threads.patch` (threads.h, uchar.h),
         `0005-darwin-compat-header.patch` (foot-compat.h: reallocarray, pipe2, itimerspec,
         mkostemp) and `recipes/xios-semaphore.h` -> xios-threads/uchar/stdlib/pipe2/
         timers/semaphore. Keep a small foot-compat.h for accept4, SOCK_*, SO_DOMAIN and
         SIGRTMAX (not in xios-compat); drop its mkostemp wrapper (iOS has mkostemp).
       - tofi: `ports/tofi/patches/0004-darwin-uchar-threads.patch` (uchar inline in
         src/entry.h, threads.h unused) and the `xios_pipe2` in `0001-ios-cross-build-
         portability.patch` (src/input.c) -> xios-uchar, xios-pipe2.
       - fcft: `ports/fcft/patches/0002-darwin-byteswap.patch` (byteswap; not in xios-compat,
         see the question below).
       - basu: `ports/basu/patches/0003-darwin-uchar.patch` (char16_t/char32_t typedefs) ->
         xios-uchar.
       - mako: `ports/mako/patches/0002-darwin-itimerspec.patch` -> xios-timers.
       - wayland: struct itimerspec in `ports/wayland/patches/0001-ios-darwin-portability.patch`
         (src/event-loop.c) -> xios-timers. Every Wayland client builds against it: rebuild
         with care.
       - swayimg: itimerspec in `ports/swayimg/patches/0001-ios-darwin-portability.patch`,
         pipe in `0004-ios-pipe2-compat.patch` -> xios-timers, xios-pipe2.
       - mpv: `linux-build/build_info/mpv-compat.h` (pipe2) -> xios-pipe2.
       - imv: `linux-build/build_info/imv-compat.h` (wordexp, timer_create) -> xios-wordexp,
         xios-timers.
       - dunst: `expand_env_vars` in `ports/dunst/patches/0001-ios-darwin-portability.patch`
         -> xios-wordexp (gives back `~user`, quoting and WRDE_UNDEF behaviour).
       - waybar: glob instead of wordexp in `ports/waybar/patches/0002-ios-darwin-portability.patch`
         -> xios-wordexp.
       - gnome-text-editor: `ports/gnome-text-editor/patches/0001-ios-no-wordexp.patch` ->
         xios-wordexp.
       - sdl2, sdl3: `ports/sdl{2,3}/patches/0003-darwin-emulate-pipe2.patch` -> xios-pipe2.
       - kwin: `kwin_ios_pipe2` in `linux-build/recipes/kwin-ios-fixes.sh` (kwin-ios-compat.h)
         -> xios-pipe2. It ignores O_NONBLOCK; not checked whether KWin passes it.
       - kwayland: the `sed` of pipe2 in `recipes/kwayland.mk`; xdg-desktop-portal-kde: the
         `SHIM` in `recipes/xdg-desktop-portal-kde-ios-fixes.sh` (ignores fcntl errors);
         plasma-mobile: `ports/plasma-mobile/patches/0001-ios-screenshot-pipe-cloexec.patch`
         -> xios-pipe2.
       - boost-games: wordexp in libs/process is avoided by the recipe; could use xios-wordexp.
     - Tracked files that become unused, for the owner to delete (agents can't):
       `ports/grim/patches/0002-darwin-wordexp-compat-header.patch` and
       `ports/fuzzel/patches/0003-darwin-uchar-threads.patch` (both out of their series; both deleted, the grim one on 2026-12-19),
       plus `linux-build/build_info/grim-compat.h` and `fuzzel-compat.h` (already in 36).
       `linux-build/recipes/xios-semaphore.h` stays until foot has moved.
  6. 39: rpaths in the crispy-doom, openttd and wesnoth wrappers. The SDL2_mixer rpath order
     matters (O11).
  7. 41 (a) for gl4es, unless the owner objects after the explanation.
  8. 27, 28: GNOME atk-bridge, the gsd backlight patch and the power plugin.
  9. 29, 30: okular TIFF and `USE_DBUS=ON`.
  10. 32: btop on the libc++ 23 headers.
  11. 35: iceauth.
  12. Once the owner has deleted the files in 36: transmission +ios2, xios-sdl2 +ios5 and
      libsdl3-0 +ios4.
  13. ~~The remaining review batches: O10, S6, S7, S8.~~ Done 2026-12-07.

### Fourth round (2026-12-07, questions 43–65)

- 43 yes: WebKitGTK JIT as its own task, measured. 45, 46, 47 yes.
- 44: delete the 2.44 webkitgtk and rename webkitgtk-modern to webkitgtk (no "modern" copy kept).
  The owner approved; deleted 2026-12-07 with `git rm`: `x11/linux-build/recipes/webkitgtk.mk`,
  `x11/ports/webkitgtk/`, `x11/linux-build/recipes/hydrate-webkit-apple-sources.sh`. The rename
  of the -modern files is still to do.
- 48: add Gigacage (owner, 2026-12-07), with the JIT task (43): WebKitWebProcess in 0024's list plus the
  extended-addressing entitlement.
- 49: yes, if it is the proper fix and not a workaround.
- 50: yes, and sweep build_base for every other consumer that picked OpenGLES.framework.
- 51, 53, 56, 57, 60, 61, 64: yes. 53 deleted 2026-12-07 (`git rm`).
- 52: yes (it is not applied yet).
- 54: yes, both halves (`FEATURE_metal=OFF` and the `wayland;offscreen` default), in the qt6-base rebuild.
- 55: leave the macOS layouts (the recommendation was already "leave").
- 58: yes, if it really tidies the code.
- 59: update tigervnc rather than retire it.
- 62: drop the Qt 6.6-era krita patches now, in their own rebuild.
- 63: yes; revert the workarounds elsewhere that only existed for the "wayland-egl" platform name.
- 65: add the Linguist tools to the host Qt, so frameworks ship translations. Done (host-qttools; kf6-codecs +ios2 ships 102 .qm).
- Deleted 2026-12-07 after the Qt work: `x11/linux-build/recipes/qtbase-wayland-ios-fixes.sh`, `qtdeclarative-ios-fixes.sh`, `qtdeclarative-ios-jit.patch`.
- Also deleted 2026-12-07 (approved in answer 42): `x11/ports/fuzzel/patches/0003-darwin-uchar-threads.patch`.

### Work queue, fourth round (one agent at a time)

  14. Qt: qt6-base +ios7 (49, 50 with the build_base sweep, 54, qtbase-wayland
      fixes into port patches), qt6-declarative +ios4 (51, 52), session `QT_QPA_PLATFORM=wayland`
      and its dependent workarounds (63), mixxx relink. Host Qt Linguist tools (65).
  15. ~~kf6-coreaddons +ios2 (64), measured.~~ Done 2026-12-08 (warm icon cache 6.6x faster, `port-review/KCOREADDONS.md`).
  16. ~~xwayland +ios12 (56; +ios11 was the `:0` fix);~~ Done 2026-12-08, `port-review/XWAYLAND-IMV.md`; imv +ios15 (57, 58) done; old patches 0002-0011 and `build_info/imv-compat.h` deleted with `git rm`.
  17. ~~xios-sdl2 SetMainReady and SDL_AUDIODRIVER (61), then drop the per-app patches; basu (60).~~ Done 2026-12-08, `port-review/SDL2-BASU.md`; openttd 0007 and crispy-doom 0002 deleted with `git rm`.
  18. krita: drop the Qt 6.6-era patches (62). Built 2026-12-08 as +ios7 (`port-review/KRITA.md`); 7 patches deleted with `git rm`. Device-tested 2026-12-08: strokes with pressure, presets docker, .kra save/reopen, no crash; purged.
  19. tigervnc update (59). Built 2026-12-08: 1.16.2+ios2 on xorg-server 21.1.26 (`port-review/TIGERVNC.md`); old patches 0001-0004 deleted with `git rm`. Device-tested 2026-12-08: Xvnc works (xterm, xdpyinfo, VNC login and framebuffer from the host); x0vncserver fails against rootless Xwayland (BadMatch on GetImage of the root window).
  20. WebKit: ~~rename -modern to webkitgtk (44), epiphany 0003 (45), geary (46), WebGL test (47)~~ done 2026-12-08 (`port-review/WEBKIT-RENAME.md`; epiphany +ios7, geary +ios3 with a new install-prefix fix; WebGL fails, question 120; old paths deleted with `git rm`);
      then the JIT task with Gigacage (43, 48).
  21. Tools for the iPad (pgrep/pkill, lsof, top, netstat, wayland-info, xdpyinfo, qdbus, qtdiag,
      qtpaths); strip the build_base LC_RPATH (item 2 of the earlier list).
  22. ~~Tools follow-ups (owner, 2026-12-07)~~ Done 2026-12-07, see `port-review/TOOLS-FOLLOWUP.md`:
      - qdbusviewer: find why its Darwin `.app` SBOM install step fails, fix it, ship it (in its
        own deb, since it is a Widgets GUI) instead of dropping it in qttools patch 0001.
      - qtpaths overlap: qt6-base-dev must stop shipping the host-wrapper `qtpaths`, with versioned
        `Breaks`/`Replaces` in qt6-tools (handed to the Qt agent with the qt6-base +ios7 build).
      - libdrm: add `drmGetFormatModifierVendor`/`Name` from libdrm's own portable code, and
        `drmGetDeviceNameFromFd` returning NULL (no DRM device); do it with question 91 (failing
        stubs), then rebuild wayland-utils with DRM on.
      - qtdiag: sign it with `iosc-gpu-client-ent.xml` so its OpenGL section works.
      - The stale `:0` socket in `/var/jb/var/mobile` (2026-11-30 01:34 and 2026-12-02 02:27): both
        times it appeared in the same second kwin_wayland aborted (crash reports
        `kwin_wayland-2026-11-30-013457.ips`, `kwin_wayland.dpkg-tmp-2026-12-02-022707.ips`, the
        second while dpkg replaced kwin). Find what binds a UNIX socket at the relative path `:0` (cwd
        `/var/jb/var/mobile`) when KWin dies, fix it, and delete the file.
      - pgrep skips pid 1 (launchd) because Apple's pkill.c skips `P_SYSTEM` processes on purpose
        (`PSKIP`). Kept as upstream unless the owner wants pgrep (not pkill) to list it.

## Questions for the owner (merged, numbered)

Details are in each batch file.

1. (S2) Turn on papers' TIFF and comic-book backends? Recommended: yes.
2. (S2) Strip the build_base `LC_RPATH` from every shipped dylib in the shared PACK/SIGN step,
   as its own task? Recommended: yes, as its own task.
3. (S2) Build folks' EDS backend? Recommended: not yet, because EDS has never run on the iPad.
4. (O4, urgent) plasmashell's desktop file names `/var/jb/usr/bin/plasmashell`, which doesn't
   exist. KWin then refuses it the window-management protocol, so the task manager is empty.
   `plasma-workspace-ios-package-fixes.sh` leaves out the bin link on purpose, so that the
   autostart entry can't start a second plasmashell. Options:
   - (a) add the link and stop the autostart double start some other way;
   - (b) rewrite `Exec=` to the bundle path;
   - (c) turn off KWin's restricted-protocol check.
   Recommended (updated after O5): (a). Nothing in any Xios session runs XDG autostart,
   because `run-kde-plasma.sh` starts plasmashell directly and plasma_session isn't built, so
   the feared second plasmashell can't happen. KWin resolves symlinks before comparing paths.
   - Link plasmashell and plasmawindowed from `Applications/KDE` into `usr/bin`, using the
     existing list in `plasma-workspace-ios-package-fixes.sh`.
   - ScreenShot2 depends on the same check.
5. (O4) xdg-desktop-portal-kde is built, but there is no xdg-desktop-portal front end, so
   nothing can use it. Package the front end, or stop building the KDE back end?
6. (S3) colord's `-Dpnp_ids` names a file that nothing ships, so monitor vendor names are
   empty. Recommended: leave it.
7. (S3) Other stale `build_work` trees like nghttp2's may exist. Audit them all with a script
   and record the source name in `EXTRACT_TAR`? Recommended: yes.
8. (S3) The ibus daemon deb has no engine or config backend. Ship only the library until
   input-method work starts? Recommended: yes.
9. (O8) PulseAudio resampler: the `trivial` resampler measures 28 dB tone-to-noise at 1 kHz
   and 12 dB at 6 kHz on 44.1 kHz input; `ffmpeg` measures 83 dB and 72 dB. Switch to
   `ffmpeg` after measuring its CPU cost as root? Recommended: yes.
10. (O8) The sink's hardware volume makes a blocking connect, of up to 150 ms, on PulseAudio's
   main thread, which on Darwin also does all client refills. Recommended: move it to a
   small worker thread.
11. (O8) PortAudio's iOS host never stops when the callback returns paComplete or paAbort.
   Recommended: stop the unit from another thread, as the macOS host does. Mixxx is not
   affected.
12. (O8) MP3 in libsndfile: recommended to keep it off.
13. (O1) Desktop Firefox inherits iPhone defaults from `XP_IOS`: MSE VP9, APZ keyboard
   scrolling, WebMIDI, WebSerial and getDisplayMedia are off, and the parent process has no
   JIT. Recommended: patch `StaticPrefList.yaml` so these follow desktop, the same rule
   patch 0008 already applies.
14. (O1) Patch 0015 turns on hardware decode with a pref instead of the shared gfx setting.
   YouTube VP9 works only by accident. Recommended: enable it in `gfxPlatformGtk` and drop
   0015's special cases, together with question 14.
15. (O1) The firefox wrapper's `DYLD_LIBRARY_PATH` leaks into every child process.
   Recommended: an rpath to `/var/jb/lib/angle` instead, which the dlopen-leaf probe shows
   works.
16. (O1) Drop the unused `libmozwayland.dylib` (38 KB) at the next rebuild? Recommended: yes.
17. (O1) mozjs-jit is stale and not installed. Recommended: rebuild it and measure GNOME Shell
   with and without the JIT, and delete it if there is no measurable gain.
18. (S1) swayimg has gif, svg, webp, tiff and exif off, though the libraries are on the iPad. Recommended: turn on gif, webp, tiff and exif, then svg.
19. (S1) waybar's modules were pruned by deleting sources; wlr/taskbar, idle_inhibitor, disk, load and image look portable, and PulseAudio is off. Recommended: leave it unless waybar is meant to be the Xios bar.
20. (S1) dunst and mako both own `org.freedesktop.Notifications`. Recommended: `Conflicts:` in both controls.
21. (S1) The threads, uchar, pipe2, itimerspec and wordexp shims are duplicated across ports. Move them to shared compat headers, as with `xios-semaphore.h`? Recommended: yes, one at a time as ports are rebuilt.
22. (O5) Plasma Mobile's screenshot tile runs grim, but KWin has no wlr-screencopy. Recommended: restore upstream's ScreenShot2 call, after question 4.
23. (O5) Plasma Mobile's volume probes block plasmashell's UI thread for about 240 ms each, measured on the iPad. That is about 0.5 s of freeze every 10 s, and 0.7 s per volume step. Recommended: quick relief now (a plain shell, start PulseAudio once, no blocking), then plasma-pa's QML binding later.
24. (O5) Plasma Mobile's home gesture sends SIGTERM, then 200 ms later SIGKILL, to every KDE app in plasmashell's process group, so unsaved work is lost. Recommended: close only the active window.
25. (O5 builds, blocks plasma-workspace +ios21 and plasma-desktop +ios17) Every KDE consumer of KF6WindowSystem now needs X11 at configure time. Options:
   - (a) `-DAPPLE_FORCE_X11=ON -DAPPLE_SUPPRESS_X11_WARNING=ON -DCMAKE_DISABLE_FIND_PACKAGE_XCB=TRUE` in the shared KDE cmake flags (`KF6_CMAKE_FLAGS`) and in every Plasma and app recipe. X11 is found, but XCB stays off, as before.
   - (b) Patch kwindowsystem so its X11 link is PRIVATE and its config skips `find_dependency(X11)`. The risk is consumers that include the X11 headers (KWin, which already forces X11).
   - (c) Turn kwindowsystem's X11 half off again, and give KWin's Xwayland support another route.
   Recommended: (a), the smallest change that keeps the 2026-11-30 decision. Check it with a rebuild of the two Plasma packages and diff their file lists.
26. (O6) GNOME Shell calendar via EDS: `GNOME_SHELL_WITH_EDS=1` can't select the EDS patch series in the Procursus flow. Recommended: leave it until after question 3 (EDS has never run on the iPad).
27. (O6) atk-bridge: the stated blocker is gone, because all 170 ATK symbols it imports are in libatk 2.52.0. Recommended: re-enable it together with the VoiceOver-bridge work.
28. (O6) GNOME brightness: the gsd backlight patch is applied nowhere, and the power plugin is off. Recommended: enable both if GNOME is meant for daily use, otherwise delete them.
29. (S4) okular's TIFF generator is off, although libtiff is installed. Recommended: on, together with question 1.
30. (S4) okular is built with `USE_DBUS=OFF`, although the KDE session has a bus. Recommended: try ON after question 25.
31. (S4) kwrite.mk's package loop copies `lib/qt6/plugins` a second time, so kwrite +ios3 ships `kio_kateexec.so` (244 KB) twice. Recommended: drop it from the loop at the next kwrite rebuild.
32. (S5) btop patch 0001 rewrites about 300 lines of upstream code for libc++ 15. Recommended: build with the private libc++ 23 headers, as kwin does, and drop the rewrite (needs a build).
33. (S5) transmission patch 0002 rests on a false negative: Foundation compiles with the 16.5 SDK. The patch drops text-encoding detection. Recommended: delete the patch (the owner has to do it, because it is a tracked file) and bump to +ios2.
34. (S5) pbcopy could poll `changeCount` instead of doing a single read. Recommended: keep it as it is.
35. (S5) `iceauth` is missing everywhere, and xfce4-session's `ICEAUTH_CMD` points at it. Package it (xorg iceauth) if Xfce session management matters.
36. (S1, S3, O4, O7, O12, and owner answers 33, 38 and 42) Tracked files to delete; agents can't do it. Paths are from the repository root:
   - `x11/linux-build/build_info/foot-compat.h`, `x11/linux-build/build_info/grim-compat.h` and `x11/linux-build/build_info/fuzzel-compat.h`: unused, because each now comes from a patch.
   - `x11/ports/nghttp2/patches/0001-ios-enable-rfc3542-cmsg-macros.patch` and `x11/ports/curl/patches/0001-ios-skip-runtime-library-verify.patch`, with their `series` files, which then list nothing.
   - `x11/ports/harfbuzz/` (the whole directory).
   - `x11/linux-build/recipes/powerdevil-xiosbacklight.cpp` and `x11/linux-build/recipes/powerdevil-xiosbacklight.h`, the pre-6.7 variant. `powerdevil-ios-fixes.sh` no longer uses them (2026-12-06).
   - `x11/ports/transmission/patches/0002-ios-avoid-foundation-utf8-helper.patch` (question 33). It is already out of `series`; transmission +ios2 is built after the deletion.
   - `x11/ports/sdl2/patches/0007-xios-use-platform-display-ext.patch` and `x11/ports/sdl3/patches/0007-xios-use-platform-display-ext.patch` (question 38). They are already out of `series`; xios-sdl2 +ios5 and libsdl3-0 +ios4 are built after the deletion.
   - `x11/linux-build/recipes/relink-gtkintl.sh` and `x11/linux-build/recipes/ensure-gtkintl-build-shim.sh` (question 42). Deleted 2026-12-19. The retired `x11/linux-build/build-*.sh` scripts weren't the only callers: `ki18n.mk` ran `relink-gtkintl.sh` too, where it changed nothing (the recipe links libgtkintl itself). ki18n +ios2 drops the call.
   - `x11/linux-build/recipes/kactivitymanagerd-ios-fixes.sh` (O12): kactivitymanagerd +ios2 no longer runs it.
   - `x11/ports/mesa/` (the whole directory; question 40). Its only patch is never applied, because Procursus's `mesa.mk` has no DO_PATCH. Two of its four hunks repeat that recipe's own seds, and mesa builds without the other two.
   - Optional: `x11/linux-build/build_info/gnome-session.changelog`, if gnome-session keeps no changelog of its own.
   - DO_PATCH applies every file in a patch directory, whether or not `series` lists it. So the builds above wait until the files are gone.

37. (O1, 2026-12-06) The KDE session itself exports `DYLD_LIBRARY_PATH=/var/jb/usr/lib:/var/jb/lib/angle`
   to every app (`apps/iosc-desktop/xios-capability-profiles.sh`, profiles `kde-kwin` and
   `plasma-egl`; fallback in `xios-session-lib.sh:1764`). So the Firefox wrapper fix (Q15) only
   helps outside KDE. Options: (a) remove it from the profiles, after checking that every KDE
   binary finds its libraries through install names or rpaths (`otool -l` sweep) and that
   ANGLE consumers have the `/var/jb/lib/angle` rpath; (b) leave it. Recommended: (a), with
   the sweep first.
38. (O7 q1) The `egl-noquery` probe (2026-12-06) shows that `eglQueryString(EGL_NO_DISPLAY, ...)` never spoils ANGLE-Metal, so SDL patch 0007 (sdl2 and sdl3) is unneeded. Delete it in both (xios-sdl2 +ios5, libsdl3-0 +ios4)? Recommended: yes. The deletion of tracked files must be done by you.
39. (O7 q2) Replace `DYLD_LIBRARY_PATH` in the crispy-doom, openttd and wesnoth wrappers with an rpath, as in Firefox question 15? Recommended: yes.
40. (O7 q3) `ports/mesa/patches/0001` is never applied, because Procursus's `mesa.mk` has no DO_PATCH. Delete `ports/mesa/` now (recommended), or move `mesa.mk` into recipes with DO_PATCH when mesa next changes?
41. (O7 q4) gl4es `xios_iosurface_forget` leaks three window-sized pbuffers per destroyed GLX window, and the swap loops spin when the X connection drops. Two fixes:
    - (a) destroy the pbuffers in `forget` and delete the GL objects at the next swap (recommended);
    - (b) hook gl4es's context teardown.
    Either way, the swap would also fail on an X connection error.
42. (O7 q5) Delete `relink-gtkintl.sh` and `ensure-gtkintl-build-shim.sh`? Only the retired `build-*.sh` scripts use them. Recommended: yes (tracked files, so you).
43. (O2 q1) JavaScript in WebKitGTK runs without a JIT: a 20-million-step loop takes 990 ms in `jsc` on the iPad. Bun's JSC (bun-webkit patch 0002) shows JSC's JIT can run on Dopamine. Port that approach to WebKitGTK as its own task, measured before and after? Recommended: yes.
44. (O2 q2) Delete the old 2.44 `webkitgtk.mk`, `ports/webkitgtk/` and `hydrate-webkit-apple-sources.sh`? It builds the same four debs as webkitgtk-modern, isn't a target, and nothing depends on it. Recommended: yes (tracked files, so you).
45. (O2 q3) Epiphany patch 0003 is stale: WebKit 2.54 no longer has the X11 lookup it works around, and its fake AT-SPI address breaks accessibility ("Can't connect to a11y bus" in every web process). Delete it and build epiphany +ios7 with the next WebKit rebuild? Recommended: yes.
46. (O2 q4) Geary patch 0004 and the GMime part of 0003 are dead code. Drop them, then build and test geary +ios2 with a throwaway HOME? Geary has never run against WebKit 2.54 and isn't installed. Recommended: yes.
47. (O2 q5) WebGL in WebKitGTK goes through two ANGLE layers and is untested; there is no audio or video support. Test get.webgl.org first, and treat media as its own project? Recommended: yes.
48. (O2 q6) The web process runs without Gigacage. Decide together with 43.
49. (O3 q1) With Apple's libc++, `surfaceRole<xdg_toplevel>()` returns null outside QtWaylandClient: a `std::any` holding a pointer to an incomplete type can't be cast across libraries (probe `any-cast-dylib.cpp`). So KWindowSystem's setMainWindow, xdg-foreign, xdg-dialog and toplevel tag/description silently do nothing. Build qtbase with `-D_LIBCPP_TYPEINFO_COMPARISON_IMPLEMENTATION=2` and drop the popup `void *` workaround (qt6-base +ios7)? Recommended: yes.
50. (O3 q2) Qt's installed `FindGLESv2` picks Apple's OpenGLES.framework, so 650 Mach-Os in 87 debs link it, and in an ANGLE process those calls do nothing (probe `gles-framework-bind.c`; mixxx's `glClear` is affected). Patch it to use ANGLE, then relink mixxx and the other consumers? Recommended: yes.
51. (O3 q3) The Flickable hunk in `qtdeclarative-ios-fixes.sh` looks stale: it hardcodes a deceleration of 5000 against the theme's 1500/2500, so every Qt Quick flick stops about 3.3x sooner. Drop it (qt6-declarative +ios4) and test a Plasma folder view? Recommended: yes.
52. (O3 q4) Move the QV4 JIT patch and the Python edits into `ports/qtdeclarative/patches` with a series file? Recommended: yes. The JIT gives 1.74x overall on the M1 through the plain mprotect W^X route, with no entitlements; this supports 43.
53. (O3 q5) Delete the dead `recipes/qtwayland-ios-fixes.sh`? It's tracked, so you.
54. (O3 q6) Build qtbase with `-DFEATURE_metal=OFF` and the default platform `"wayland;offscreen"`, so Qt renders without session environment variables? Recommended: yes. The fallback was checked.
55. (O3 q7) Leave the macOS-only widget layouts that QtWidgets selects with `Q_OS_MAC`? Recommended: leave them.
56. (O11 q1) Xwayland: ANGLE-Metal has no texture border clamp (`GL_CLAMP_TO_BORDER` gives GL_INVALID_ENUM; probe `gles-border-clamp.c`), and patch 0002 hides this, so scaled or rotated XRender images repeat their opposite edge. When there is no border clamp, send RepeatNone through glamor's existing shader path (xwayland +ios11), together with the version-matched wayland-scanner and `@MEMO_PREFIX@` in patch 0001? Recommended: yes.
57. (O11 q2) imv: delete patch 0002, so `imv` runs as native Wayland like upstream (imv +ios15)? Native Wayland now draws in KDE, and the fallback can `rm -f` a live `/tmp/.X11-unix/X1`. Recommended: yes. It's a tracked file, so you delete it.
58. (O11 q3) imv, in the same rebuild: move `imv-compat.h` into a patch (it also has unchecked `realloc`s), squash the patches that fix earlier ones, drop 0006, and link imv-wayland against GLES directly? Recommended: yes.
59. (O11 q4) tigervnc is 1.11.0 on xorg-server 1.20.11, years behind on X server security fixes, and nothing uses it. Retire it, or update it if you want VNC access? Recommended: retire.
60. (O11 q5) basu: search its second error table explicitly and fill in the peer pid (`LOCAL_PEERPID`)? Recommended: yes, low priority, at the next rebuild.
61. (O11 q6) xios-sdl2: stop requiring `SDL_SetMainReady` and stop exporting `SDL_AUDIODRIVER=coreaudio` session-wide, then drop the per-app workarounds? Recommended: yes, as its own task. **Update (2026-12-06):** wesnoth 1.18.5+ios3 exits with "Couldn't initialize SDL: Application didn't initialize properly", because it has no `SDL_SetMainReady` patch (crispy-doom and openttd do). The shared fix here would make it start without a per-app patch.
62. (O11 q7) krita: drop the Qt 6.6-era patches at the next krita rebuild? Recommended: yes, but only together with another krita change, because the build takes hours.
63. (O12 q1) The session sets `QT_QPA_PLATFORM=wayland-egl`, so Qt names the platform "wayland-egl", and KDE code that checks for exactly "wayland" turns its Wayland support off. Affected: modifier-key state, the shortcut recorder's inhibitor, the KDE platform theme's Wayland integration, KCompletionBox and the appmenu. Set `QT_QPA_PLATFORM=wayland` and keep `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION=wayland-egl`? Recommended: yes; it ties to 54.
64. (O12 q2) KSharedDataCache was switched to a no-op backend because of an upstream double `munmap`, which iOS punishes with SIGKILL (probe `munmap-gap.c`). Delete the extra `munmap` in a kcoreaddons patch and drop the no-op sed (kf6-coreaddons +ios2), so the persistent icon cache comes back? Recommended: yes, measuring cold opens before and after.
65. (O12 q3) The host Qt has no Linguist tools, so about 19 frameworks ship no translations. Leave it unless you use a non-English locale? Recommended: leave it.
66. **Answered (owner, 2026-12-13): not packaged.** The SDK stays a git repository the user keeps under Theos, so SDK patches are easy to share; the compilers print where they looked when they find none (swift-toolchain patch 0008, in 21.1.6+ios7). Original question: (O9 q1) The iPad's SDK at `/var/jb/var/mobile/theos/sdks/iPhoneOS27.2.sdk` was a hand-made copy, three `ports/ios-sdk` patches behind the host. C++ using `std::pmr` linked on the iPad and then crashed at launch. The 5 patched files were copied over by hand (2026-12-06). To keep the two in step from now on, package the SDK as an `ios-sdk` deb (about 690 MB) that the on-device compilers depend on by version? Recommended: yes.
67. **Answered (owner, 2026-12-13): the short set.** Done in swift-toolchain patch 0010 (21.1.6+ios7): `share/xios/default.xml`, with `XIOS_SIGN_FULL=1` and `XIOS_SIGN_ENTITLEMENTS` to opt in; measurements in `ipad-toolchain-issues.md`, question 3. (O9 q2) Every program a user links on the iPad (C, Rust, Go, Swift) is signed with Procursus's full `general.xml`: 193 entitlements, including `platform-application`, `rootless.install` and private storage keys. Sign user builds with a minimal set, and add a way to opt in to more? Recommended: yes; needs a swift-toolchain rebuild.
68. **Answered (owner, 2026-12-13): (a); libiosexec is not modified; rootful, rootless and roothide must all work.** Done as make 4.4.1+ios2 (patch 0001 redone), tested on the iPad; details in `ipad-toolchain-issues.md`, question 4. (O9 q3) make patch 0001: a recipe that calls `$(SHELL)` still fails with "/bin/sh: not found" when the Makefile sets `SHELL = /bin/sh`. Rewrite the `SHELL` variable itself in that case (make +ios2)? Recommended: yes.
69. (O5 follow-up, 2026-12-06) The Plasma Mobile shell doesn't load with either +ios24 or +ios25: the screen is black and Folio fails on `module "org.kde.plasma.private.mobileshell.rotationplugin" is not installed`. The fix script builds only 6 of the 12 `components/` plugins (rotation, dpms, screenbrightness, raiselockscreen, wallpaperimage and waydroid are skipped). Ten other QML rewrites in the script edit Plasma 6.1 paths and do nothing on 6.7.5 (listed in O5.md). Options:
   - (a) build the skipped plugins, starting with rotation, with stub backends where iOS has nothing, and restart the session after each (recommended);
   - (b) patch the shell so it doesn't import the rotation button;
   - (c) leave the mobile session experimental.
   The device tests for 22-24 wait on this. +ios25 already restores upstream's ScreenShot2 (with a `pipe()`+CLOEXEC patch) and upstream's plasma-pa AudioInfo. The home action already minimizes: the kill helpers never applied on 6.7.5 and are now deleted.
70. (21 follow-up) With the session's `LANG=en_US.UTF-8`, `setlocale(LC_CTYPE, "")` ends in the "C" locale on iOS, so fuzzel (and anything else that relies on it) garbles non-ASCII text; `LC_ALL=UTF-8` works. Export `LC_CTYPE=UTF-8` in the sessions? Recommended: yes, after a probe that lists which locale names iOS accepts.
71. (21 follow-up) Should `accept4` and the `SOCK_*` flags (foot, kwin) and byteswap (fcft) also move into xios-compat? They were left out to keep to the agreed set. Recommended: yes, as those ports are rebuilt.
72. (27 follow-up) atk-bridge is on again (gnome-shell 46.0+ios4, libgtk-3-0 3.24.52+ios3). But `NO_AT_BRIDGE=1` in profile.d and `GTK_A11Y=none` from `xios-session app` still keep apps off the AT-SPI bus. Keep that as an opt-in? Recommended: keep it.
73. (28 follow-up) The GNOME brightness slider already works through `xios-hwbridged`, which serves `org.gnome.SettingsDaemon.Power.Screen`: 70% set the node to 750/1000 and read back 750. gsd-power would need GTK3 gnome-desktop-3.0, which isn't built, and its D-Bus name would collide with hwbridged's. Keep hwbridged for brightness and delete the unused gsd backlight patch and power stubs (tracked files, so you)? Recommended: yes.
74. (28 follow-up) No gsd plugin starts in GNOME at all, including the four already built: their autostart files are in `/var/jb/usr/etc/xdg/autostart`, which `XDG_CONFIG_DIRS` doesn't include. Have the gsd recipe install them to `/var/jb/etc/xdg/autostart`? Recommended: yes.
75. (26 follow-up) EDS can't find the iPad's time zone: it only looks at `/etc/localtime`, which iOS doesn't have (the zone is at `/var/db/timezone/localtime`), and it ignores the `TZ` the GNOME launcher sets. This logs two `libecal-CRITICAL` lines; events without a zone may show an hour off (not tested). Patch EDS to also check the iOS location (evolution-data-server +ios4)? Recommended: yes.
76. (26 follow-up) The GNOME launcher deletes the session's config and data folders (`rm -rf`) at every start, so the local calendar, among other things, is wiped each time GNOME starts. This was read in the script, not tested across a restart. Point those folders at persistent ones under `/var/jb/var/mobile`, after finding out why the launcher wipes them? Recommended: yes.
77. Files to delete, second batch (tracked files; paths from the repository root):
   - `x11/ports/gnome-shell/patches-eds/` (the whole folder): the EDS flavor is now `x11/ports/gnome-shell/patches/0001-ios-source-port.patch` (gnome-shell +ios5).
   - `x11/ports/btop/patches/0001-ios-libcxx15-no-expected-no-ranges-to.patch` (question 32): btop +ios6 is built without it; its sensor hunks moved to `0001-ios-sensors-guard-undefined-macos-min.patch`. Deleted 2026-12-19; a rebuild gives the same files as the released deb.
   - Stale, optional: the `WITH_EDS` handling in `x11/linux-build/build-shell.sh` (retired Docker-era script) and the `patches-eds` entry in `x11/linux-build/tools/target-literal-baseline.json`.
78. (30 follow-up) okular 26.08.1+ios3 registers on the session bus, but `--unique` reuses a window only if the running instance was also started with `--unique`. The `/var/jb/usr/bin/okular` wrapper doesn't pass it, so every open from the file manager starts a new window. Add `--unique` to the wrapper (okular +ios4)? Recommended: yes, if you want one okular window.
79. (32 follow-up) `btop.mk` is read before `cxx-modern-libcxx.mk` (alphabetical order), so `$(WEBKIT_LIBCXX_DIR)` is still empty when btop's prerequisites are read. The btop agent added a phony `webkit-libcxx` target in `cxx-modern-libcxx.mk`, which btop now depends on. The alternatives are a literal path in `btop.mk`, or moving the variables to a file read before all recipes. Keep the phony target? Recommended: keep it; it also works for future consumers whose names sort before "cxx".
80. (O10 q1) Ladybird runs without `DYLD_LIBRARY_PATH`, WebGL included. Drop it from the wrapper and from patch 0002's helper allow-list? It needs a full Ladybird build. (a) now as +ios9; (b) with the next Ladybird change. Recommended: (b).
81. (O10 q2) ProcessReaper (kills Ladybird's helpers when the browser dies) is off on iOS, although every API it uses works (probe `reaper-apis.c`). Helpers already exit within 10 s through the Hub. (a) build and ship it; (b) leave it off and document why. Recommended: (b) now, (a) if a hung helper is ever seen.
82. (O10 q3) The typed-array memory guard is 8 GiB instead of upstream's 32 GiB, which weakens the safety net behind the JIT's bounds checks. Options:
    - (a) accept it, and document the risk in patch 0003;
    - (b) move the GC heap reservation so a 4 + 32 GiB cage fits, if the address-space probe shows room;
    - (c) turn off the JIT's typed-array fast path on iOS.
    Recommended: (a), and try (b) before the next Ladybird build.
83. (O10 q4) Patch 0004's VideoToolbox branch ignores the hardware-selection keys the wiki shows work on iOS 16.6. (a) use upstream's specification dictionary, and report hardware decode with `VTIsHardwareDecodeSupported`; (b) fix only the comments. Recommended: (a), with the next Ladybird build and a VP9 recheck.
84. (O10 q5) The hand-written stale-tree guards in recipes-ladybird duplicate EXTRACT_TAR's check now (FIX_STRATEGIES 8.78); openssl's always wipes its tree. (a) remove them at each package's next bump; (b) fix openssl's now. Recommended: (a).
85. (O10 q6) Files to delete (tracked; paths from the repository root):
    - now: the six dead copies `x11/linux-build/recipes-ladybird/{curl,libjpeg-turbo,libtommath,libxml2,nghttp2,zlib}.mk`;
    - once you confirm the UIKit Ladybird app is retired: `x11/linux-build/recipes-ladybird/ladybird-m0-patches.sh`, the `patches/`, `patches-m0/`, `patches-shelved/` and `patches-wayland-pending/` folders in `x11/linux-build/recipes-ladybird/` (not `x11/ports/ladybird/patches`, which is the live series), the Docker scripts `x11/linux-build/build-ladybird-{app-engine,app-bundle,wave1,wave2,wave3,wave4,wave4b,wave4c,wayland,rebase-deps}.sh` and `x11/linux-build/build-upd-core-ladybird.sh`, and `x11/linux-build/recipes-ladybird/ios-toolchain.cmake` (check whether `gimp/build.sh` uses it first).
    Is the UIKit app retired?
86. (S6 q1) Game features switched off: (a) warzone2100 `WZ_INCLUDE_TERRAIN_HIGH` (better terrain, larger data); (b) `ENABLE_NLS` (translations) in wesnoth and warzone2100, needing only the host `msgfmt`; (c) warzone2100 campaign videos (separate upstream download); (d) the 0ad lobby (needs gloox, not packaged), miniupnpc and the map editor. Recommended: (a) and (b) at each game's next rebuild (wesnoth's after question 61 lets it start); skip (c) and (d) until wanted.
87. (S6 q2) openttd's patch 0003 defines `std::source_location` in namespace std (undefined behaviour). (a) build openttd with the private libc++ 23 headers (`cxx-modern-libcxx.mk`, as kwin and btop) and drop patch 0003 and `src/3rdparty/xios/source_location.hpp`; (b) keep the polyfill. Recommended: (a), with the btop-style check that the result links only against what iOS 16.6's libc++ exports.
88. (S7 q1) enchant has no spell-check backend, so Geary, GNOME Text Editor and gspell users check nothing; no hunspell/nuspell/aspell recipe exists here or in Procursus. (a) package hunspell, build enchant with it, add an `en_US` dictionary deb; (b) leave it. Recommended: (a), as its own task.
89. (S7 q2) Features off that nothing needs today: gmime `--disable-crypto`, goffice `--without-librsvg` (librsvg2-2 is packaged), gnome-online-accounts `goabackend=false`, kwallet `BUILD_KWALLETD=OFF`. Recommended: leave them; turn on goffice's librsvg at the next gnumeric rebuild.
90. (S8 q1) poppler and poppler-qt6 are built without openjpeg (JPEG 2000 images in PDFs render blank) and lcms (ICC colours drawn as plain RGB). (a) add an openjpeg recipe, enable both, rebuild the two poppler packages; (b) leave them. Recommended: (a).
91. (S8 q2) The libdrm and libei stubs return 0 from every function, which int-returning callers read as success with unset out-parameters; KWin and Xwayland import several. (a) make them fail (-1 or NULL), then check a KDE and an Xwayland session; (b) leave them. Recommended: (a).
92. (S8 q3) pixman has no SIMD on arm64 (the 0.42.2 NEON asm does not assemble for Apple targets). (a) check whether a newer pixman supports Apple arm64 and measure a bump; (b) leave it. Recommended: (a), unverified.
93. (S8 q4) Small switches: libsoup3 zstd, libgsf bz2, phonon has no backend, lilv hard-codes `/opt/procursus/bin/cmake`. Recommended: fix only the lilv line at its next rebuild.
94. (RPATH q1) 122 debs (279 Mach-Os, 94 meson recipes plus boost-games) carry rpaths into the build host's `build_base`/`build_work`: meson's own cleanup is skipped because only prefixed `aarch64-apple-darwin-install_name_tool` exists on this host. On the iPad dyld tries those paths first (`gdbus help`: 18 failed `/home/pi` lookups per start). (A) give meson unprefixed tools so its cleanup runs (also removes 526 stray `@loader_path` build rpaths, but deletes intentional ones too, e.g. epiphany's, and breaks gnome-settings-daemon's rewrite; all 95 recipes need a look); (B) in Procursus's `AFTER_BUILD`, delete every rpath under `$(BUILD_ROOT)/` before strip and signing, failing the build on error, then turn the new PACK warning into an error. Recommended: (B); the 95 recipes pick it up at their next rebuild. Details and a draft FIX_STRATEGIES 8.80 in `port-review/RPATH.md`.
95. (RPATH side finding) libpcre2-8 and libpcre2-16 import `_SLJIT_UPDATE_WX_FLAGS`, which nothing exports, so `dlopen(..., RTLD_NOW)` of anything using GLib fails (lazy binding works). Investigate and fix in pcre2 (its JIT W^X hook on iOS)? Recommended: yes.
96. (QT-FIXES q1, follow-up to 49) `-D_LIBCPP_TYPEINFO_COMPARISON_IMPLEMENTATION=2` is not a proper fix: libc++ treats it as a toolchain-wide ABI setting, clang marks type-name pointers on this target in a way only the default mode handles, and consumers of Qt headers would not share the value. (a) patch qtbase so Wayland surface roles don't depend on cross-library type identity, then rebuild kwindowsystem and layer-shell-qt; (b) leave the feature gap. Recommended: (a).
97. (QT-FIXES q2, follow-up to 54) Qt 6.10 has no CMake spelling that keeps `wayland;offscreen` as a default list (tested with a mock). (a) patch qtbase to use Qt's own Linux-style choice (wayland when `WAYLAND_DISPLAY` is set, else offscreen); (b) keep the session variables only. Recommended: (a).
98. (QT-FIXES q3) qtbase patch 0008 (no generic Unix theme) has lost its reason. Drop it at the next qtbase rebuild? Recommended: yes.
99. (QT-FIXES q4) Gettext translations are off in breeze, kde-cli-tools, kscreen, systemsettings and plasma5support. Turn them back on at each one's next rebuild? Recommended: yes.
100. (TOOLS-FOLLOWUP q1) KWin could also pass `-noreset` to Xwayland, as Mutter does. Recommended: no; patch 0007 is enough.
101. (TOOLS-FOLLOWUP q3) Send the Xwayland reset fix (patch 0007) upstream? Recommended: yes, later.
102. (KCOREADDONS q1) Outside the session environment (plain ssh), Qt puts `.kcache` files in `/var/mobile/Library/Caches` instead of `/var/jb/var/mobile/Library/Caches`. Recommended: leave it; revisit only if kcache files appear in the system Caches directory.
103. (XWAYLAND-IMV q1) `xios-timers.h` fails under `_XOPEN_SOURCE`/`_POSIX_C_SOURCE` (needs `pthread_cond_timedwait_relative_np` and `NSIG`, which Darwin then hides); imv got `-D_DARWIN_C_SOURCE`. (a) make the header work in that mode (own declaration, `__DARWIN_NSIG` fallback, a strict-mode test), drop imv's define next time; (b) define `_DARWIN_C_SOURCE` per port. Recommended: (a), before mako/wayland/swayimg migrate.
104. (XWAYLAND-IMV q2) imv opens PNG and JPEG only; GIF and BMP need libnsgif/libnsbmp (small NetSurf libraries, unpackaged). Package them? Recommended: yes, as a small task, if you want GIFs in imv.
105. (XWAYLAND-IMV q3) xwayland patch 0005 drains a stale GL_INVALID_OPERATION before the depth-8 format probe; it is not from border clamp. (a) find the call with GL_KHR_debug, fix it, drop 0005; (b) keep 0005 and log the code once. Recommended: (a).
106. (XWAYLAND-IMV q4) imv never builds mipmaps on GLES: it loads `glGenerateMipmap` only if `atoi(GL_VERSION) >= 3`, and ANGLE's string starts "OpenGL ES 3.0" (atoi gives 0). Load it unconditionally on GLES at the next imv rebuild? Recommended: yes (read in code, not seen on device).
107. (XWAYLAND-IMV q5) A stale `/tmp/.X11-unix/X1` (mobile, 2026-12-06 23:37, nothing listening), probably from the old imv private-Xwayland fallback. `/tmp` is outside `/var/jb`, so agents left it. Delete it (or wait for the next reboot)? Recommended: delete.
108. (XWAYLAND-IMV q6) imv's package doesn't ship meson's default `imv_config`. Ship it at the next rebuild? Recommended: yes.
109. (SDL2-BASU q1) Ship `libSDL2main.a` in xios-sdl2-dev, so programs that don't define `SDL_MAIN_HANDLED` link on the iPad? Recommended: yes.
110. (SDL2-BASU q2, q3) At each game's next rebuild: a versioned `xios-sdl2 (>= 2.32.10+ios6)` dependency for wesnoth and 0ad, and drop the now-redundant `SDL_AUDIODRIVER`/`SDL_VIDEODRIVER` defaults from the game wrappers? Recommended: yes.
111. (KRITA q1) Patch `0003-qt66-ios-widget-compat.patch` keeps only its print-dialog part (Qt 6.10.3 still has printdialog off on iOS), so its name is misleading. Rename it (e.g. `0003-ios-no-printdialog-shortcuts.patch`) at the next krita change? Recommended: yes.
112. (KRITA q2) Krita +ios7 builds with `-DCMAKE_DISABLE_FIND_PACKAGE_FFTW3=TRUE`, because the fftw package's `FFTW3Config.cmake` includes a `FFTW3LibraryDepends.cmake` it doesn't ship (+ios6 never linked FFTW either). (a) keep FFTW off; (b) fix the fftw package's CMake config and enable FFTW in krita (faster convolution filters, adds libfftw3 Depends). Recommended: (a) now, (b) only if you want the feature.
113. (TIGERVNC q1) Stop shipping `tigervnc-xorg-extension` (no matching Xorg server here)? Recommended: yes.
114. (TIGERVNC q2) Keep H.264 encoding off in Xvnc (it would link FFmpeg)? Recommended: yes.
115. (TIGERVNC q3) Login with a system user name and password stays refused, as in 1.11. Keep it so? Recommended: yes.
116. (TIGERVNC q4) Stop shipping `vncserver` and `vncsession-start`, which can't run without `vncsession`? Recommended: yes.
117. (TIGERVNC q5, answered by test) No MIT-SHM crash: the session's Xwayland runs with MIT-SHM off. x0vncserver instead exits with BadMatch on its first GetImage of the root window (probably rootless Xwayland has no root pixels; unverified). Recommended: leave it; Xvnc is the supported server.
118. (WEBKIT-RENAME q1) The orphaned, never-built WebKit 2.44.4 source tree (357 MB) was moved out of `build_work/webkitgtk` to `/home/pi/scratch-webkit-rename/orphaned-2.44/`. Delete it? Recommended: yes.
119. (WEBKIT-RENAME q2) Fold O2's small WebKit notes into the JIT rebuild (43): drop the `install_name_tool ... || true` sweep, sign `WebKitNetworkProcess` with `general.xml` instead of the GPU profile, drop unused X11/atk-bridge Depends, make the hydrate download atomic? Recommended: yes.
120. (WEBKIT-RENAME q3) WebGL (47) is "disabled or unavailable" on get.webgl.org, failing quietly. (a) investigate inside the JIT rebuild; (b) a short read-only investigation now (`WEBKIT_DEBUG` logs, the EGL display the bundled ANGLE gets), then decide; (c) turn `ENABLE_WEBGL` off. Recommended: (b), then fix or (c).

## Notes for later

- `xios-session app` run as the mobile user fails writing `/var/jb/tmp/xios-app-launch-status.json`; as root it works (okular test, 2026-12-06). Check the file's owner and mode in the session package.
- gl4es fallback path (`LIBGL_XIOS=0`) leaks 1.02 MB per 512x512 window cycle, in +ios6 and
  +ios7. From reading the code, upstream's `delPBuffer` never frees the emulated window's
  `frame` buffer or its GC. There is one clear fix: free both, as one more hunk in patch 0004
  with the next gl4es bump, and measure it with `x11/ports/gl4es/tests/glx-cycle.c`.
- `serve-lan-repo.py` did not index firefox +ios10, a 100 MB deb, until the file was touched.
  It happened again with dunst +ios3 (2026-12-06):
  - The deb's directory changed at 00:17:42.9.
  - The watcher said "+1 new" at 00:17:43, but the package count stayed at 1363, so the deb
    was not indexed.
  - Nothing retried it. `touch` on the deb gets it indexed.
  - Cause not found. The guess: the deb was read while incomplete, or with an mtime older
    than the file's contents.
  - **Fixed 2026-12-06 in `bin/serve-lan-repo.py`, and the live server was restarted:**
    - A deb counts only once its ar archive is complete, with a data.tar member and the
      members ending exactly at end of file. dpkg-deb writes header and control first and
      pauses while it compresses, so the old server could index a 2 KB half-file with the
      wrong Size.
    - Every deb found but not indexed is kept as pending and retried. One too new to read is
      retried once it settles. An unreadable one is retried when it changes, and also every
      15 s, doubling up to 10 min, because a read can fail for reasons outside the file.
    - The log says why a deb was skipped.
    - Sandbox tests: a half-written deb was indexed 4 s after the write finished. A deb that
      was unreadable for 6 s, with unchanged bytes, was indexed after 17 s; the old code never
      retries it.
    - The original trigger was not reproduced. The leading guess is a `dpkg-deb -f` failure
      under heavy build load.
- Mixxx and konsole `IOSCHost` processes from 2026-12-05 survived `xios-session stop all`.

## Tools added to the iPad

Status 2026-12-07 (diagnostic tools task). Tested as root over SSH unless said otherwise.

- **iceauth 1.0.11+ios1** (question 35): installed from the LAN repo, left installed. Depends on libice6.
- **top 125, lsof 73, netstat (network-cmds 669)**: already packaged by Procursus, installed from its repo (no new
  package). `top -l 1 -n 3` prints the header and the process table, `lsof -p <pid>`, `lsof -i -n -P` and `lsof -U`
  list files, sockets and unix sockets of all processes, `netstat -an` lists the connections. Paths in `lsof -p`
  are the long `/private/preboot/<hash>/dopamine-*/procursus/...` form, not `/var/jb/...`.
- **qdbus, qtdiag, qtpaths (qt6-tools 6.10.3+ios4)**: built here, in `/var/jb/usr/bin` (also `qdbus6`, `qtdiag6`,
  `qtpaths6`). Installed from the LAN repo. In the KDE session environment: `qdbus` lists the session bus names
  (`net.hadess.SensorProxy`, `org.freedesktop.UPower`, ...) and `qdbus6 org.kde.KWin /KWin` lists KWin's methods;
  `qtpaths --paths ConfigLocation` prints `/var/jb/var/mobile/Library/Preferences` (with `CFFIXED_USER_HOME` set;
  without it, Qt's Darwin code answers `/var/mobile/Library/Preferences`); `qtdiag` prints Qt version, platform
  `wayland`, style hints, the screen and the input devices. Limits: `qtpaths --qt-query` is not supported (the
  qmake-property code is not part of the build); `qtdiag` and `qtpaths` print the build-time prefix `/private/preboot/<hash>/dopamine-*/procursus/usr`
  for the library paths (Qt resolves its prefix from the dylib's real path, see the libroot memory note).
  Since +ios4 `qtdiag` is signed with `iosc-gpu-client-ent.xml`: in the KDE session its OpenGL section reports
  `ANGLE (Apple, ANGLE Metal Renderer: Apple M1 GPU ...)`, OpenGL ES 3.0, and the RHI OpenGL backend (max texture
  16384, MSAA 1/2/4); it has no Metal section (Metal is off in qt6-base). Run it from `/var/jb/var/mobile/tmp`, not
  `/var/jb/tmp` (GPU-signed binaries are killed there).
- **qdbusviewer (qdbusviewer 6.10.3+ios4)**: built here, installed from the LAN repo. `/var/jb/usr/bin/qdbusviewer`
  (also `qdbusviewer6`), with a desktop file and icon. In the KDE session (as mobile, with
  `DBUS_SESSION_BUS_ADDRESS=$(cat $R/kde-session-bus)`) it opens a window and lists the session bus services. Not
  tried: the system bus and starting it from Plasma's launcher.
- **wayland-info (wayland-utils 1.3.0+ios2)**: built here, installed from the LAN repo. In the KDE session
  (`WAYLAND_DISPLAY=kwin-ios-test`, as mobile) it lists KWin's 63 globals with versions and the `wl_shm` formats.
  Since +ios2 it is built with DRM support and prints linux-dmabuf modifiers by name, but neither KWin nor iosc
  offers linux-dmabuf or drm-lease, so the output is the same (see `port-review/TOOLS-FOLLOWUP.md`).
- **xdpyinfo 1.4.0+ios1**: built here, installed from the LAN repo. As mobile with `DISPLAY=:0` against KWin's
  Xwayland (X.Org 24.1.14) it prints the 7 pixmap formats, 22 extensions (RANDR, Composite, XWAYLAND, XIOS-IOSURFACE,
  ...) and the 2360x1640 screen. It only works from a directory without a file named `:0`: mobile's home has a stale
  socket `/var/jb/var/mobile/:0` (2 Dec), and libxcb opens `$DISPLAY` as a path relative to the working directory
  first, so `xdpyinfo` and `xterm` run from the home directory failed with "unable to open display". Fixed
  2026-12-07: Xwayland made that socket on server reset (xwayland +ios11, patch 0007); the file is deleted and
  `xdpyinfo` works from the home directory.
- **pgrep and pkill (pkill 216.100.1+ios1)**: built here, installed from the LAN repo. As root: `pgrep -l ioscd`, `pgrep
  -fl ioscd` (full command line), `pgrep -f "sleep 321"` found a test process, `pkill -f "sleep 321"` ended it (rc 0, then
  `pgrep` rc 1), a pattern with no match returns 1. As mobile: `pgrep -l SpringBoard` and `pgrep -fl backboardd` work.
  Not listed: `pgrep -x launchd` finds nothing (pid 1 is skipped), and processes whose arguments cannot be read
  are matched by name only. **`pgrep` and `pkill` are one program that decides by its name** (`getprogname()`): a copy
  called anything else acts as `pkill`. My first test ran a copy named `pgrep-test` and so killed the KDE session,
  Tailscale and the other mobile processes (a respring); the iPad was unreachable for about 15 minutes and came back
  by itself. KDE was started again with `xios-session kde` and is running.

Missing from the iPad's PATH before this task: `pgrep`, `pkill`, `lsof`, `top`, `netstat`, `wayland-info`,
`xdpyinfo`, `qdbus`, `qtdiag`, `qtpaths`. `ps` and `killall` were there.

## Session log

- 2026-12-06: the owner asked for one subagent at a time, with the model chosen by
  complexity. An interrupted batch is rerun as a fresh agent that continues its partial file:
  resuming a long agent context costs more.
  - Interrupted on 2026-12-05 by the quota: O5 (no file), O6 (empty file), S4 (no file), S5
    (empty file), and S1 (no file). S1 had already fixed foot, swaybg, dunst and grim; its
    other ports are not reviewed.

- 2026-12-05: plan and batches written. The iPad was unreachable (Tailscale rx 0), so the
  first wave reviews without device probes.
- 2026-12-05 (later): the usage limit was reached, so wave 1 (O1, O4, O8, S1, S2, S3) was stopped
  part-way. **Before rerunning those batches:**
  - Check `port-review/` for partial findings files.
  - Run `git diff` on their ports and recipes for half-finished edits. S1 had edited foot but
    had not yet bumped its version or written the changelog.
  - Finish or undo those edits. Only these agents made them today.
- 2026-12-05: KDE session restarted with `xios-session stop all` and then `kde`. The Xios app
  attached with 0 drops.
  - Before the restart, the iosc log showed the reconnect loop had already ended at 68,573
    drops, with `direct-blocker=no-stream-v2-app-client`. Which side caused it is still unknown.
  - `pgrep` is missing on the iPad. It is a candidate tool to package (procps).

## Queued from other tracks

- **Firefox video calls and screen sharing** (owner, 2026-12-10, postponed to this task): Meet joins with the
  iPad camera and microphone, plus screen sharing in every desktop, niri first. Plan and known facts in
  `firefox.md`, "Video calls and screen sharing".
