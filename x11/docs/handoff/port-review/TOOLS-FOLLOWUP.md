# Tools follow-ups (work queue item 22, 2026-12-07)

Four follow-ups from the iPad tools task: the stale `:0` socket, qtdiag's GPU signing,
qdbusviewer, and libdrm for wayland-info. The qtpaths overlap was done by the Qt agent
(qt6-tools +ios3, see `QT-FIXES.md`). The pgrep/pid 1 item stays as upstream (no change).

Everything below was built with `make rebuild-<pkg>-package`, installed from the LAN repo
and tested on the iPad (100.94.183.71) unless it says otherwise.

## Findings

### 1. The stale `:0` socket comes from Xwayland's server reset

- **What made it.** Xwayland, run by KWin with `-listenfd`. KWin creates
  `/tmp/.X11-unix/X0` and passes the listening fd. Xwayland's `ListenOnOpenFD()`
  (`os/connection.c`) gives that fd the made-up address `":0"`, and xtrans marks it
  `TRANS_NOUNLINK`.
- **When.** When the last X client disconnects, the server resets (KWin passes neither
  `-noreset` nor `-terminate`). KWin's own window manager connection (`-wm`) is always a
  client, so this only happens when KWin goes away. On reset, `ResetWellKnownSockets()`
  calls xtrans' `SocketUNIXResetListener()` for every listener:
  - it runs `stat(":0")`, relative to Xwayland's cwd, which is `/var/jb/var/mobile`
    (inherited from KWin), and that fails;
  - so it closes KWin's fd, then binds and listens on a new socket at `":0"` in the cwd,
    with `umask(0)`.
  - That is the file: `srwxrwxrwx mobile`, created in the second KWin died. Xwayland then
    fails against the dead compositor and exits, and the file stays.
- **Why two seconds apart.** The 2026-12-02 file's birth time is 02:27:05; the crash
  report is stamped 02:27:07. ReportCrash writes the report after the abort.
- **The crash reports.** Both are the known "iosc went away" noise:
  - `kwin_wayland-2026-11-30-013457.ips` and `kwin_wayland.dpkg-tmp-2026-12-02-022707.ips`
    are both `SIGABRT` from `QMessageLogger::fatal`, called from `libkwin` in the Qt event
    loop (`QEventDispatcherUNIX::processEvents` → `QCoreApplication::exec`), main thread
    only.
  - The second KWin had run since 2026-12-01 14:15. dpkg had already renamed its binary to
    `.dpkg-tmp` while installing a new kwin, which is why the report has that name.
  - Neither crash caused the socket. The socket comes from whatever makes Xwayland reset
    as KWin disappears.
- **Upstream.** xserver master (`os/connection.c`) and libxtrans master (`Xtranssock.c`)
  have the same code, so this is not iOS-specific.
  - Mutter avoids it by passing `-noreset` (`meta-xwayland.c`).
  - iosc's own Xwayland (`iosc_xwm.c`) creates its own sockets and passes `-terminate`.
  - KWin is the only launcher here that lets an fd-passed Xwayland reset.
- **Reproduced deterministically** on the iPad: a standalone Xwayland, nested in KWin,
  started as mobile with `-listenfd` on a socket I created, cwd a test directory. One
  `xdpyinfo` connecting and leaving created `<cwd>/:9` (`srwxrwxrwx`), and `lsof` showed
  Xwayland's listener had moved from `/var/jb/tmp/.X11-unix/X9` to `:9`.
- **Not reproduced through KWin.** Two `kill -ABRT` of KWin, with Xwayland running, before
  the fix created nothing. Xwayland usually notices the Wayland disconnect first and exits
  without a reset. Which side it sees first is a race; the 2026-11-30 and 2026-12-02 stops
  went the other way.
- **libxcb.** As noted in ROADMAP, libxcb tries `$DISPLAY` as a path relative to the cwd
  before the abstract name. So the stale file broke every X client started from
  `/var/jb/var/mobile`, which is where launched apps start.
- **No wiki entry:** no iOS-specific fact is involved.

### 2. qtdiag no longer compiled against qt6-base +ios7 and later

- qtdiag guards its Metal section with `Q_OS_MACOS || Q_OS_IOS`, but `QRhiMetalInitParams`
  is declared only when `QT_CONFIG(metal)`.
- qt6-base +ios7 turned `FEATURE_metal` off (QT-FIXES 54a), so rebuilding qttools failed
  with `unknown type name 'QRhiMetalInitParams'`. Patch 0002 uses the header's own
  condition.
- The +ios3 deb on the iPad was a repack of the +ios2 binaries, built before that change,
  so nobody had seen this yet.

### 3. Why qdbusviewer's install failed

- It was not a missing feature. The SBOM step fails:
  `Cannot find 'bin/qdbusviewer.app/Contents/MacOS/qdbusviewer' to compute its checksum`.
- On APPLE, qdbusviewer is a `MACOSX_BUNDLE`. With the iPhoneOS SDK as sysroot, CMake
  builds a shallow, iOS-style bundle (`bin/qdbusviewer.app/qdbusviewer`).
- Qt's `_qt_internal_get_executable_bundle_info()` (`QtPublicSbomFileHelpers.cmake`)
  always assumes the macOS layout (`.app/Contents/MacOS`), so it looks for a file that is
  not there.
- A bundle under `/usr/bin` is also the wrong form for this desktop. Upstream installs the
  XDG desktop entry, metainfo and icon only for `UNIX AND NOT APPLE`.

### 4. libdrm and wayland-info

- **What wayland-info calls.**
  - `drmGetFormatModifierVendor` and `drmGetFormatModifierName` (linux-dmabuf formats).
  - `drmGetDeviceNameFromFd` (drm-lease).
  - `drmGetDeviceFromDevId` and `drmFreeDevice` (the dmabuf feedback main device). These
    two were already stubs.
- **No compositor here offers those protocols.** Checked on the iPad with wayland-info:
  - KWin (`kwin-ios-test`, 63 globals) offers neither `zwp_linux_dmabuf_v1` nor
    `wp_drm_lease_device_v1`; nor does iosc (`wayland-0`, 35 globals).
  - Mutter 46 creates its dmabuf global only when EGL has
    `EGL_EXT_image_dma_buf_import_modifiers`, which ANGLE does not offer. This is from
    reading the code; GNOME was not started.
  - So with DRM on, wayland-info prints exactly what it printed before: KWin 152 lines,
    iosc 65 lines, no dmabuf or DRM sections. The new code paths are only reached under a
    compositor that offers dmabuf.
- **A crash hidden behind question 91.** If a compositor ever offers linux-dmabuf v4 with
  feedback, wayland-info's `print_devid()` calls the `drmGetDeviceFromDevId` stub. The stub
  returns 0 (success) and leaves `dev` NULL, so wayland-info would crash on
  `dev->available_nodes`.
  - Not changed: the stubs' return values are question 91.
  - It is one more caller for (a) in that question.

### 5. Other things noticed

- **The guide's KDE session bus line is out of date.** `AGENT_GUIDE.md` section 9
  ("Running something inside the KDE session") sets
  `DBUS_SESSION_BUS_ADDRESS=unix:path=$R/kde-session-bus`.
  - `$R/kde-session-bus` is now a regular file that *holds* the address
    (`unix:path=/var/jb/tmp/dbus-XXXX,guid=...`).
  - qdbusviewer started that way said `Failed to connect to socket ... Socket operation on
    non-socket`. `DBUS_SESSION_BUS_ADDRESS=$(cat $R/kde-session-bus)` works. See question 2.
- **The xdpyinfo line in PORT_REVIEW is out of date.** Its "Tools added to the iPad" line
  still says the stale `/var/jb/var/mobile/:0` exists. It no longer does; I was told not to
  edit other lines there.
- **Work queue item 16 (xwayland +ios11, question 56) must now use +ios12.** +ios11 is this
  fix. The uncommitted comment edit in `xwayland.mk` (wayland-scanner note) belongs to
  someone else; I left it as it was, and it is in the +ios11 build.

## Fixed in source

- **xwayland 24.1.14+ios11:** new patch
  `x11/ports/xwayland/patches/0007-os-keep-listenfd-listeners-on-reset.patch`.
  - `ResetWellKnownSockets()` skips listeners the server does not own (`TRANS_NOUNLINK`,
    which xtrans sets only for fds from `ListenOnOpenFD`). The launcher's fd stays open and
    keeps working after the reset.
  - The series applies to a fresh 24.1.14 tarball.
  - Recipe `x11/linux-build/recipes/xwayland.mk`, changelog
    `x11/linux-build/build_info/xwayland.changelog`.
  - I chose this over adding `-noreset` to KWin's Xwayland arguments. Xwayland is the
    layer that invents the relative address, and the fix covers any `-listenfd` launcher.
    `-noreset` would only hide it for KWin. If the owner also wants `-noreset` in KWin, as
    Mutter does, see question 1.
- **qt6-tools 6.10.3+ios4 and the new deb qdbusviewer 6.10.3+ios4** (recipe
  `x11/linux-build/recipes/qttools.mk`):
  - Patch 0001 no longer drops qdbusviewer; its subject and header now cover qtpaths only.
  - New patch `0002-qtdiag-metal-only-with-qt-config-metal.patch` (finding 2).
  - New patch `0003-qdbusviewer-plain-executable-option.patch` adds the port option
    `QT_TOOLS_APPLE_BUNDLES` (default ON, which is upstream's behaviour). The recipe sets it
    OFF and sets `QT_INSTALL_XDG_DESKTOP_ENTRIES=ON`.
    - qdbusviewer is then a plain `bin/qdbusviewer`, with
      `share/applications/qdbusviewer.desktop` (`Exec=qdbusviewer6`), the AppStream
      metainfo and the 128 px hicolor icon.
    - The SBOM hashes the real path.
  - **qdbusviewer** is in its own deb: `bin/qdbusviewer`, the link `qdbusviewer6`, and the
    desktop file, icon and metainfo. It is signed `iosc-gpu-client-ent.xml` with
    `nogeneral`, as konsole and dolphin are.
    - `Depends: qt6-base` (plus `libiosexec1`, added by PACK).
    - `scan-deb-links.py --only qdbusviewer,qt6-tools` reports no undeclared libraries.
    - New files: `x11/linux-build/build_info/qdbusviewer.control` and
      `qdbusviewer.changelog`.
    - Its rule is `qttools-package`, which is already in `.xios_targets.txt`, so the
      targets file needs no change.
  - **qtdiag** is re-signed with `iosc-gpu-client-ent.xml` after `SIGN` (only that file;
    `qdbus` and `qtpaths` keep `general.xml`). Checked with `ldid -e`: qtdiag and
    qdbusviewer carry the IOKit user-client and GPU entries; qdbus keeps
    `platform-application`.
    - `resign-graphics-packages.py` keeps a binary's existing entitlements when it re-signs,
      so it needs no change.
- **libdrm2 / libdrm-dev 2.4.120+ios3:**
  - New patch `x11/ports/libdrm/patches/0001-xios-drm-portable-modifier-names.patch` adds
    `xios-drm-portable.c`.
    - It holds libdrm 2.4.120's `xf86drm.c` lines 129-622 (the modifier tables and the Arm,
      Nvidia, AMD, Amlogic and Vivante decoders) and 5138-5199
      (`drmGetFormatModifierFromSimpleTokens`, `drmGetFormatModifierVendor`,
      `drmGetFormatModifierName`), copied unchanged under libdrm's licence header.
    - It adds `drmGetDeviceNameFromFd` returning NULL.
  - The recipe (`x11/linux-build/recipes/libdrm.mk`):
    - now applies DO_PATCH;
    - generates `generated_static_table_fourcc.h` with upstream's `gen_table_fourcc.py`;
    - compiles the stubs and the new file with `$(CFLAGS)` (before, the stubs were built
      with bare `$(CC)` and no SDK, which worked only because they include nothing).
  - The existing stubs are unchanged; question 91 is still open.
  - New changelog `x11/linux-build/build_info/libdrm2.changelog`. Earlier versions had no
    entries, and the changelog says so.
- **wayland-utils 1.3.0+ios2:** `-Ddrm=enabled` and a prerequisite on `libdrm` in the
  recipe; `Depends: libwayland0, libdrm2 (>= 2.4.120+ios3)`. Recipe, control and changelog
  updated. These files were still untracked from item 21.

## Measurements and tests (iPad, 2026-12-07)

- **xwayland +ios11, the standalone test.** Same setup as before the fix: `-listenfd`,
  cwd a test directory.
  - Three `xdpyinfo` runs in a row, so two server resets. All three connected through the
    original socket. No `:9` appeared, and `lsof` still showed the listener as
    `/var/jb/tmp/.X11-unix/X9`.
  - Before the fix, the first run created `:9`.
- **xwayland +ios11, through KWin.** Two more `kill -ABRT` of KWin with Xwayland running:
  no `:0` in the home directory, and KDE restarted cleanly each time.
- **The stale file.** Deleted. I first moved it to `/var/jb/var/mobile/tmp/` for the
  before-test, then deleted it there. `xdpyinfo` with `DISPLAY=:0`, run as mobile from
  `/var/jb/var/mobile`, prints the X.Org server (vendor release 12401014), both after the
  fix and after the final KDE restart.
- **qtdiag** in the KDE session (as mobile, `QT_QPA_PLATFORM=wayland`, `kwin-ios-test`).
  It now prints its OpenGL section:
  - `Renderer: ANGLE (Apple, ANGLE Metal Renderer: Apple M1 GPU, Version 16.6 (Build 20G75))`
    and `Version: OpenGL ES 3.0 (ANGLE 2.1.28223 ...)`;
  - the RHI section "OpenGL (with default QSurfaceFormat)": max texture size 16384, MSAA
    1/2/4, 8 colour attachments;
  - platform capabilities that include `OpenGL ThreadedOpenGL`.
  - Before (+ios2 with general.xml): `EGL not available` and `No MTLDevice`.
  - There is no Metal section any more (Metal is off in qt6-base).
- **qdbusviewer** in the KDE session, as mobile:
  - The window opens with a Breeze title bar and the "DV" icon on the panel.
  - With the session bus address read from `$R/kde-session-bus`, it says "Connected to
    D-Bus." and lists the session services (`ca.desrt.dconf`, `com.canonical.Unity`,
    `net.hadess.SensorProxy`, `org.freedesktop.a11y.Manager`, `org.freedesktop.DBus`, ...).
  - Only the "Session Bus" tab is shown: no system bus address was set in that
    environment.
  - Not tested: starting it from the Plasma launcher (the desktop file is installed).
- **libdrm +ios3, exports.** The +ios2 dylib exported 71 symbols; +ios3 exports those 71
  unchanged plus `drmGetDeviceNameFromFd`, `drmGetFormatModifierName` and
  `drmGetFormatModifierVendor`.
  - The stubs still disassemble to `mov x0, #0; ret` (checked for `drmGetCap` and
    `drmGetDeviceFromDevId`).
  - Size 37,440 to 54,608 bytes. `LC_BUILD_VERSION` minos 16.5 to 16.0, because the
    compile now uses `CFLAGS`.
- **libdrm +ios3, a test program on the iPad.**
  - `LINEAR` gives vendor `NONE`, name `LINEAR`.
  - `I915_FORMAT_MOD_X_TILED` gives `INTEL` / `X_TILED`.
  - AFBC 16x16 with SPARSE and YTR gives `ARM` / `BLOCK_SIZE=16x16,MODE=YTR|SPARSE`.
  - The Nvidia 16Bx2 block gives `NVIDIA` / `BLOCK_LINEAR_2D,HEIGHT=4,KIND=0,GEN=0,SECTOR=0,COMPRESSION=0`.
  - Vivante super-tiled gives `VIVANTE` / `SUPER_TILED`.
  - An unknown vendor gives NULL / NULL, and `drmGetDeviceNameFromFd(0)` gives NULL.
  - The binary was deleted afterwards.
- **libdrm consumers.**
  - Among the built debs only `kwin` and `xwayland` link `libdrm.dylib`
    (`scan-deb-links.py`). mutter, ffmpeg, mesa-demos and libei do not, in the newest debs.
  - After installing libdrm2 +ios3 and restarting KDE, KWin has the new 54,608-byte
    `libdrm.dylib` mapped. The desktop and panel drew (screenshot), and Xwayland started on
    demand and served `xdpyinfo`.
  - Nothing was rebuilt against it except wayland-utils.
- **wayland-utils +ios2:** links `@rpath/libdrm.dylib` and imports the five functions.
  Under KWin and iosc its output is as before (finding 4).
- **Test files.** All removed from `/var/jb/var/mobile/tmp`: the Xwayland reset script and
  its log, the watch file, the qtdiag, qdbusviewer and wayland-info scripts and outputs,
  the screenshots, drmtest, and the moved stale socket. Also removed:
  `/var/jb/tmp/.X11-unix/X9` from the standalone test.
- **Left alone.** An older `/var/jb/tmp/.X11-unix/X1` (2026-12-06) is not mine.

## Questions for the owner

1. **Also pass `-noreset` to Xwayland from KWin** (patch KWin's `xwaylandlauncher.cpp`, as
   Mutter does)?
   - It is not needed for the `:0` file now that Xwayland +ios11 leaves fd-passed listeners
     alone.
   - With `-noreset`, an Xwayland whose clients all left (only when KWin is already gone)
     would simply wait for its Wayland connection to fail, instead of resetting first.
   - Options: (a) leave KWin as upstream; (b) add `-noreset` in the next KWin rebuild.
   - Recommended: (a). The reset is harmless once 0007 is in, and it is one fewer KWin
     patch.
2. **Update `AGENT_GUIDE.md` section 9, "Running something inside the KDE session"**, to
   `DBUS_SESSION_BUS_ADDRESS=$(cat $R/kde-session-bus)`?
   - The current `unix:path=$R/kde-session-bus` points at a file that holds the address,
     so D-Bus clients started from it fail.
   - Recommended: yes. It is your guide, so I did not edit it.
3. **Send the Xwayland fix (0007) upstream?** The bug is in xserver master too: any
   `-listenfd` launcher without `-noreset` gets a socket named after the display in its
   working directory. Recommended: yes, as a merge request against xserver, after it has
   run here for a while. Nothing on this side depends on it.

## Not done

- Question 91 (the stubs' return values) is unchanged, as instructed. wayland-info's
  `print_devid()` is one more reason for its option (a) (finding 4).
- qdbusviewer was not tried on the system bus, nor started from Plasma's launcher.
- GNOME was not started to confirm that Mutter offers no linux-dmabuf.

## Files

- Changed:
  - `x11/linux-build/recipes/xwayland.mk`, `x11/ports/xwayland/patches/series`,
    `x11/linux-build/build_info/xwayland.changelog`.
  - `x11/linux-build/recipes/qttools.mk`,
    `x11/ports/qttools/patches/0001-build-qtpaths-for-the-target.patch`,
    `x11/ports/qttools/patches/series`, `x11/linux-build/build_info/qt6-tools.changelog`.
  - `x11/linux-build/recipes/libdrm.mk`.
  - `x11/linux-build/recipes/wayland-utils.mk`,
    `x11/linux-build/build_info/wayland-utils.control`,
    `x11/linux-build/build_info/wayland-utils.changelog`.
- New:
  - `x11/ports/xwayland/patches/0007-os-keep-listenfd-listeners-on-reset.patch`.
  - `x11/ports/qttools/patches/0002-qtdiag-metal-only-with-qt-config-metal.patch`,
    `x11/ports/qttools/patches/0003-qdbusviewer-plain-executable-option.patch`.
  - `x11/linux-build/build_info/qdbusviewer.control`,
    `x11/linux-build/build_info/qdbusviewer.changelog`.
  - `x11/ports/libdrm/patches/0001-xios-drm-portable-modifier-names.patch`,
    `x11/ports/libdrm/patches/series`, `x11/linux-build/build_info/libdrm2.changelog`.
- No tracked file needs deleting.
