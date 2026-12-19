# TigerVNC: update instead of retiring it (question 59, work queue item 19, 2026-12-08)

Status: **built and tested on the iPad (2026-12-08).** Xvnc works end to end. `x0vncserver`
does not work against the KDE session's Xwayland, for a reason that is not MIT-SHM (see "Device
test" and question 5). The iPad was offline when this was built; the test ran once it was back
(100.94.183.71, Tailscale).

## Versions

| | before | now |
|---|---|---|
| TigerVNC | 1.11.0 (2020) | **1.16.2** (2026-03-26, newest release; 1.16.2 fixes an x0vncserver security issue that 1.16.1 missed) |
| xorg-server tree for Xvnc | 1.20.11 (2021), Procursus's `XORG-SERVER_VERSION` | **21.1.26** (2026-11-10, newest 21.1 release), pinned in `tigervnc.mk` |
| TigerVNC server patch | `unix/xserver120.patch` | `unix/xserver21.patch` (applies to 21.1.26 with offsets only) |
| deb version | 1.11.0+rootless5 | **1.16.2+ios2** (`+iosN`, as the guide says for upstream packages) |

- The newer xorg-server versions on x.org are 26.0.99.90x release candidates. TigerVNC 1.16.2
  has no patch for them. 21.1.x is the series TigerVNC supports, and Arch builds 1.16.2 against
  21.1.26 too.
- **Hashes.**
  - `tigervnc-1.16.2.tar.gz` (GitHub tag archive):
    `b107c0c8b8a962594281690366c24186e95c2ea4a169acbc0076aa62ed01f467`. This matches FreeBSD's
    `net/tigervnc-server` distinfo. Upstream publishes no hash for the tag archive.
  - `xorg-server-21.1.26.tar.xz`:
    `c8609f9cdafde14de7ec7cb406dac9507add1d536df8d3c3e3d3d9c1cd864066`. This matches FreeBSD's
    `x11-servers/xorg-server` distinfo, and the `.sig` verifies ("Good signature", Olivier
    Fourdan, `67DC86F2623FC5FD4BB5225D14706DBE1E4B4540`, one of Arch's `validpgpkeys`).
  - The recipe now pins both with `CHECKSUM_VERIFY` instead of fetching keys at build time
    (`PGP_VERIFY`).
- +ios1 was built once with a Nettle 4 backport (see "Dropped"), then rebuilt as +ios2 without
  it. Its debs were deleted from `build_dist` and were never installed.

## Patches

### `x11/ports/tigervnc/patches` (applied to the TigerVNC tree)

| new patch | from | evidence |
|---|---|---|
| `0001-xios-build-unix-server-parts.patch` | old 0001 (re-derived) | Upstream skips `unix/` on APPLE, and CMake sees iOS as APPLE. The old patch turned every `UNIX AND NOT APPLE` into `APPLE`, which breaks every non-Apple build, and it also deleted `find_package(FLTK)` and the tests. The new patch adds an `XIOS` option (the recipe passes `-DXIOS=ON`) and enables X11, PAM, `unix/` and `UnixPasswordValidator.cxx` with it. The validator is needed because Xvnc (`RFBGlue.cc`) and x0vncserver call `UnixPasswordValidator::setDisplayName` unconditionally: build 2 failed with that undefined symbol. FLTK and the viewer are now a trioption that the recipe sets to OFF. |
| `0002-libvnc-no-z-now.patch` | old 0003 (re-derived) | `hw/vnc/Makefile.am` in 1.16.2 still has `-Wl,-z,now`, which ld64 rejects. |
| `0003-vncpresent-uint64-ust-msc.patch` | **new** | Build 3 failed with `vncPresent.c:81: incompatible function pointer types` (`-Wincompatible-function-pointer-types`, an error by default). `present_get_ust_msc_ptr` takes `uint64_t *` (unsigned long long on Darwin), but TigerVNC declares `CARD64 *` (unsigned long). Both are 64-bit unsigned, so nothing changes at run time. Upstream master still has `CARD64` (checked today), so this would be right upstream. |

**Dropped:**

| old patch | why |
|---|---|
| `0002-Update-vncsession.c.patch` (`#define HOST_NAME_MAX`) | 1.16 uses `sysconf(_SC_HOST_NAME_MAX)` everywhere (`vncsession.c:451`, `x0vncserver.cxx:101`, `vncExtInit.cc:110`), and the iOS SDK has `_SC_HOST_NAME_MAX` (`unistd.h:288`). |
| `0004-cmake4-policy-minimum.patch` | 1.16.2 already has `cmake_minimum_required(VERSION 3.10.0)` and no `CMP0022 OLD`. |
| (+ios1 only) a backport of upstream PR #2093 (Nettle 4 compat) | Not needed. I added it after `cross-pkg-config --modversion nettle` printed 4.0, but run outside make that script has no `BUILD_BASE` and reads the host's `.pc` file. The sysroot has Nettle 3.10.2 (`nettle.mk` stays on 3.10 on purpose, `version.h` MAJOR 3), and 1.16.2 compiles against it unchanged. This file was untracked and is deleted. The recipe has a comment for the day Nettle goes to 4.0: that needs upstream commits 04c3a9688c, b7803f74a2 and be6e25fca0 (merged after 1.16.2; two hunks in `CSecurityRSAAES::verifyServer` must be adapted for 1.16). |

### `x11/ports/tigervnc-xserver/patches` (applied to the server tree after `xserver21.patch`)

| patch | change |
|---|---|
| `0001-xserver-popen-shell-rootless.patch` | Rebased to 21.1.26 (`os/utils.c` lines 1401 and 1487): `@MEMO_PREFIX@/bin/sh`. The same change is xwayland 0001. `strings Xvnc` shows `/var/jb/bin/sh`. |
| `0002-miext-rootless-only-for-xquartz.patch` | **New.** It replaces the recipe's unchecked `sed __APPLE__ -> __PEAR__` on `rootlessWindow.c`: with `__APPLE__` defined, that file includes `<Xplugin.h>`, which iOS lacks. Autotools built `miext/rootless` for every DDX, while xorg-server's own meson build already builds it only with XQuartz (`build_rootless`). Only `hw/xquartz` links `librootless.la`. |

None of the other xwayland patches apply to Xvnc. 0002-0006 are glamor, IOSurface and
XIOS-IOSURFACE code, and Xvnc has no glamor. 0007 (`-listenfd` listeners on reset) only matters
for listeners passed in by fd, which Xvnc doesn't use.

Checked: on fresh 1.16.2 + 21.1.26 sources, the TigerVNC series applies, `xserver21.patch`
applies, and then the server series applies. `@MEMO_PREFIX@` is substituted as DO_PATCH does it.

## Recipe (`x11/linux-build/recipes/tigervnc.mk`)

- **Own server version.** The recipe has its own `TIGERVNC_XSERVER_VERSION`, instead of
  Procursus's `XORG-SERVER_VERSION` (1.20.11). It also replaces the generic `XORG_VERSION`
  variable.
- **Downloads.** The tarball is downloaded as `tigervnc-<v>.tar.gz` (it was `v1.11.0.tar.gz`, a
  name any GitHub archive could collide with).
- **Server tree setup.** The server source, `xserver21.patch` and the server patches now go in
  `tigervnc-setup`, extracted over `unix/xserver` once per tree. Before, the build step extracted
  them into a second work dir and copied that over on every run.
- **Removed:**
  - The `-std=gnu17` pin: 21.1 renamed the `Bool bool` field, and it builds as C23.
  - The `mesa` and `libgeneral` prerequisites (nothing links them).
  - `export gcc=cc` (no reason found; configure doesn't read it).
  - Configure options that 21.1 no longer has: `--enable-install-libxf86config`,
    `--disable-dmx`, `--disable-xwayland`, `--disable-config-dbus`, `--with-fontdir`.
- **Added:**
  - The `xtrans`, `nettle` and `libxcvt` prerequisites. Xvnc links libxcvt for its RandR modes.
  - `--disable-dri3`: Xvnc's DRI3 needs GBM and a `/dev/dri` node.
  - `--disable-xvfb` and `--disable-systemd-logind`.
  - `-DCMAKE_DISABLE_FIND_PACKAGE_GTest=ON`. The sysroot has GTest, so `tests/unit` was built
    and `gtest_discover_tests` ran the iOS test programs on the host ("exec format error",
    build 1).
  - `-DENABLE_H264=OFF` and `-DENABLE_NETTLE=ON`.
- **Unchanged:** `--disable-mitshm` on iOS (`shmget` kills the caller with SIGSYS,
  `ios-wiki/libsystem-and-frameworks.md`), `--disable-glx`, `--with-sha1=libmd`, and signing
  with `general.xml` as before.
- **Packaging fixes:**
  - tigervnc-common shipped `/var/jb/etc/etc/pam.d/...` and `/var/jb/etc/etc/tigervnc/...`, and
    tigervnc-scraping-server shipped `/var/jb/usr/libexec/libexec/...`, because `cp -a` copied a
    directory into an existing one. They now land in `etc/pam.d`, `etc/tigervnc` and
    `usr/libexec`.
  - The `rm` of `Xserver.1` used the wrong path (`share/man1`).
- **Controls** (from `otool -L` and `scan-deb-links.py`):
  - tigervnc-common gains `libpam2`.
  - tigervnc-standalone-server gains `libxcvt0`.
  - `libgl1` and `libgeneral0` are dropped from standalone and scraping, since neither binary
    links them. `libgl1` pulled in Mesa.
  - `scan-deb-links.py --only tigervnc-*` is now clean.
- **Changelogs:** new `build_info/tigervnc-{common,scraping-server,xorg-extension}.changelog`,
  and a new entry in `tigervnc-standalone-server.changelog`. PACK printed no warning.

## Build result

`make rebuild-tigervnc-package`, exit 0. Builds 1-3 failed on the issues above, then I ran one
diagnostic `make -k` in the work tree, and the final clean rebuild was build 5 (+ios2). The four
debs in `build_dist/iphoneos-arm64-rootless/1900/tigervnc/`:

| deb | files |
|---|---|
| tigervnc-standalone-server 1.16.2+ios2 (889 KB) | `usr/bin/Xvnc` |
| tigervnc-common | `usr/bin/vncconfig`, `usr/bin/vncpasswd`, `etc/pam.d/tigervnc`, `etc/tigervnc/*` |
| tigervnc-scraping-server | `usr/bin/x0vncserver`, `usr/libexec/vncserver`, `usr/libexec/vncsession-start` |
| tigervnc-xorg-extension | `usr/lib/xorg/modules/extensions/libvnc.so` |

Every deb also has its `changelog.Debian.gz`. This is the same set of files as before, at the
corrected paths.

Mach-O checks (cctools `otool`, `ldid -e`):
- **Rpaths:** `/var/jb/usr` and `/var/jb/usr/lib` only, with no host paths. There is no
  `/home/pi` string in Xvnc.
- **OpenGLES:** nothing links `OpenGLES.framework`, and nothing links any framework.
- **Signing:** the four executables carry `general.xml` (193 keys, as before). `libvnc.so` is
  ad-hoc signed, as the `SIGN` macro does for `.so`.
- **Xvnc links:** libmd, libiosexec, libjpeg, libpam, libhogweed, libgmp, libgnutls,
  libnettle, libpixman, libXfont2, libXau, libxshmfence, libXdmcp, libxcvt, libz. It reports
  "TigerVNC 1.16.2".

What is not shipped, and why:
- **vncviewer:** not shipped before either. It needs FLTK, which is not built here.
- **w0vncserver** (new in 1.16, the Wayland VNC server): it needs PipeWire and the portal's
  RemoteDesktop, and PipeWire is not packaged.
- **H.264** (question 2).
- **vncsession:** not shipped before either (question 4).

## Device test (2026-12-08, iPad13,16, KDE session running)

- **Install:** `apt-get install tigervnc-standalone-server tigervnc-common tigervnc-scraping-server xterm xdpyinfo` added only the three tigervnc debs (1.16.2+ios2); xterm and xdpyinfo were already installed. `dpkg-query -W` was saved before.
- **Xvnc:** as mobile, with HOME, `XDG_*` and `CFFIXED_USER_HOME` under `/var/jb/var/mobile/tmp/vnc-test`:
  `Xvnc :17 -rfbport 5917 -SecurityTypes VncAuth -PasswordFile <dir>/passwd -geometry 1280x800 -localhost=0`
  (the password file came from `echo ... | vncpasswd -f`, 8 bytes, mode 600). It reported "TigerVNC 1.16.2", "Underlying X server release 12101026", the VNC extension running and listening on 5917. Only `[mi] mieq` handler warnings in the log. It made `/tmp/.X11-unix/X17` and `/tmp/.X17-lock` (`/tmp` is the same directory as `/var/jb/tmp` here).
- **xdpyinfo :17:** X.Org 11.0, 1280x800, depths 24/1/4/8/16/32; 20 extensions including RANDR, RENDER, Composite, XFIXES, XTEST, XKEYBOARD, Present and TIGERVNC. **No MIT-SHM** (as built with `--disable-mitshm`).
- **xterm :17:** started and drew its window (white, with the text from its `-e` command).
- **VNC client:** the host has no VNC viewer, and I had no sudo, so I wrote a small RFB 3.8 client in Python (VncAuth, DES through `openssl enc -des-ecb -provider legacy`, raw encoding, 32 bpp) and ran it from the host over Tailscale to 100.94.183.71:5917. Security types offered: only VncAuth (2). The login succeeded, the desktop name was `mobile@iPad-di-Paolo`, size 1280x800. The saved framebuffer (host scratch, not in the repo: `/tmp/claude-1000/s/380784103538/scratchpad/vnc-xvnc-xterm.png`) shows the xterm window with "hello from xterm on Xvnc" and the uname line, black elsewhere. This covers the protocol, VncAuth, pixel format and a full raw update; typed input through the server was not tested.
- **x0vncserver (question 5):**
  - The KDE session's Xwayland (`Xwayland :0 ... -extension MIT-SHM`) was started with `-extension MIT-SHM`, which **disables** that extension: `xdpyinfo -display :0` lists no MIT-SHM (it has XIOS-IOSURFACE, XWAYLAND, XTEST and others). So the `shmget` crash does not happen; x0vncserver logged `Xlib: extension "MIT-SHM" missing`, `XShmQueryVersion() failed` and fell back to the plain Xlib image.
  - **It then dies anyway** on the first client connection: `X Error of failed request: BadMatch (invalid parameter attributes), Major opcode 73 (X_GetImage)`. Same with `-UseSHM=0` (opcode 73 again). Login (VncAuth) succeeded and the connection dropped before the ServerInit. No crash report (x0vncserver exited on the X error). So the scraping server can't read the root window of this rootless Xwayland. I did not look further (no xwd/xwininfo on the iPad). Likely cause: GetImage on the root window of a rootless Xwayland, which has no backing pixels of its own; unverified.
  - An `UseSHM` default patch is therefore not needed for this setup, and would not fix the GetImage failure.
- **Cleanup:** killed Xvnc, xterm (x0vncserver had already exited), deleted `/var/jb/var/mobile/tmp/vnc-test`, `/tmp/.X11-unix/X17` and `/tmp/.X17-lock`, purged the three tigervnc packages. `dpkg-query -W` after is identical to before. The KDE session and its Xwayland were not touched.

## Questions for the owner

1. **(low) tigervnc-xorg-extension can't be used.** `libvnc.so` is a module for an Xorg server.
   No Xorg is built here (`xorg-server` is not in the targets), and Procursus's
   `xserver-xorg-core` is 1.20, whose module ABI does not match a 21.1-built module. It was
   unusable before too. Options:
   - (a) stop building and shipping it (it is a few lines out of the recipe);
   - (b) keep it.

   Recommended: (a).
2. **(low) H.264 encoding.** 1.16 can encode H.264 with FFmpeg, which is built here. Options:
   - (a) leave it off, so Xvnc doesn't link libavcodec and its dependencies;
   - (b) turn it on, which makes Xvnc much larger but uses less bandwidth for video-like
     content.

   Recommended: (a).
3. **(low) Logging in with a user name and password (Plain, RA2) is refused.** TigerVNC's
   sources keep the PAM password check off on Apple, so these types answer "No password
   validator configured". 1.11 was the same. VncAuth (a `vncpasswd` file), TLSVnc and the RA2
   variants with a VNC password work without it. Options:
   - (a) leave it;
   - (b) patch the `__APPLE__` guards in `SSecurityPlain.cxx` and `SSecurityRSAAES.cxx` under
     `XIOS`, and check that openpam's `tigervnc` service works on the iPad.

   Recommended: (a) unless you want system passwords for VNC.
4. **(low) `vncserver` and `vncsession-start` can't run.** They need `sbin/vncsession`, which
   was never packaged; `vncsession-start` is also a systemd helper. Options:
   - (a) stop shipping both;
   - (b) ship `vncsession` as well (a root PAM session starter) and test it.

   Recommended: (a). Start `Xvnc` directly, as the test above does.
5. **(med) x0vncserver does not work against rootless Xwayland.** Tested on the iPad. The MIT-SHM worry did not apply: the session's Xwayland is started with `-extension MIT-SHM`, which turns the extension off, so x0vncserver falls back to Xlib images. It then dies on `X_GetImage` of the root window with BadMatch (with and without `-UseSHM=0`). Options:
   - (a) leave it: Xvnc is the working server (the test above), and x0vncserver was never usable against this desktop;
   - (b) investigate the GetImage failure (Xwayland's root has no pixels in rootless mode; scraping would need another capture path), or stop shipping `tigervnc-scraping-server`.

   Recommended: (a); then (b) only if screen sharing of the running desktop is wanted. `w0vncserver` needs PipeWire, which is not packaged.

## Files the owner deletes (tracked; I cannot delete them)

These are out of `series`, and the sync already removed them from Procursus `build_patch/tigervnc`:

- `x11/ports/tigervnc/patches/0001-Update-CMakeLists.txt.patch`
- `x11/ports/tigervnc/patches/0002-Update-vncsession.c.patch`
- `x11/ports/tigervnc/patches/0003-fix-makefile.am.patch`
- `x11/ports/tigervnc/patches/0004-cmake4-policy-minimum.patch`
