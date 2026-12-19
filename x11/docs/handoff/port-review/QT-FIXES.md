# Qt fixes from the port review (2026-12-07)

The owner approved PORT_REVIEW questions 49-54 and 63-65 (fourth round). This file records what was
done for each, what was measured, what is left, and the new questions (numbered at the end).
Work queue item 14. The coordinator added one item: the host-wrapper `qtpaths` in qt6-base-dev.

## Summary

| item | question | state |
|---|---|---|
| typeinfo comparison for `std::any` | 49 | **not done**: the define is not a proper fix (question 1) |
| FindGLESv2 uses ANGLE | 50 | qt6-base 6.10.3-2+ios9 (patch 0005); sweep done; mixxx +ios15 relinked |
| `FEATURE_metal=OFF` | 54a | qt6-base +ios7 onwards; tested |
| default platform `wayland;offscreen` | 54b | **not done**: no CMake spelling exists (question 2) |
| qtbase Wayland fix script into port patches | O3 q4 | patches 0006-0008 |
| qt6-declarative: Flickable hunk dropped, patches moved | 51, 52 | qt6-declarative 6.10.3+ios5, installed |
| session `QT_QPA_PLATFORM=wayland` | 63 | xios-session 1.0.86-40, installed; mixxx wrapper |
| host Qt Linguist tools | 65 | `host-qttools` rule; kf6-codecs 6.30.0+ios2 installed as the example |
| no host-wrapper `qtpaths` in qt6-base-dev | coordinator | qt6-base-dev +ios7 onwards, qt6-tools 6.10.3+ios3 |

Versions: qt6-base went +ios7, +ios8, +ios9 in one evening. +ios7 and +ios8 were built on the host
and never installed: +ios7's FindGLESv2 did not work in Qt module builds, +ios8's not in Mixxx
(details under 50). The KDE tests below ran on +ios8; +ios9 (same libraries, only the installed
`FindGLESv2.cmake` differs) was installed afterwards and is what the iPad has now, with Mixxx +ios15.

## Mixxx 2.6.0~alpha+ios15 (50, 63)

- `make rebuild-mixxx-package` against qt6-base +ios9: the cache has
  `GLESv2_LIBRARY=.../var/jb/lib/angle/libGLESv2.dylib`, and `mixxx.real` links
  `/var/jb/lib/angle/libGLESv2.dylib` and `libEGL.dylib`, no OpenGLES.framework (+ios14 linked it and
  bound `glClear`/`glClearColor` there, O3). The wrapper sets `QT_QPA_PLATFORM=wayland`.
- On the iPad, in the KDE session, with a 20 s test tone loaded from the command line: no "EGL not
  available" or "without OpenGL" in its log; while playing, the scrolling waveform drew on a clean
  background with no trails (screenshot). Before/after is not a strict comparison: the +ios14
  screenshot was taken paused, and both paused screenshots look the same (the striped area left of
  the cue is Mixxx's pre-track marking, present in both). Test files deleted afterwards.

## 49: `std::any` across images (not done, question 1)

The approval was conditional: "yes, if it is the proper fix and not a workaround", and the task
said to verify that `-D_LIBCPP_TYPEINFO_COMPARISON_IMPLEMENTATION=2` matches how libc++ defines the
setting and that every consumer of Qt's headers gets the same value. Neither holds:

- **libc++ defines it as a whole-toolchain (vendor) setting.** The SDK's
  `usr/include/c++/v1/typeinfo:171-188` says "This value can be overriden in the __config_site", and
  picks 3 (`NonUniqueARMRTTIBit`) for Apple arm64. Mode 3 is tied to how clang emits RTTI for this
  target: for a type whose `type_info` would be a weak default-visibility symbol, clang makes it
  hidden and sets bit 63 of the name pointer. Checked in the IR of a test TU with the cross clang
  (`typeid(Tpl<int>)`: `ptrtoint(@_ZTS3TplIiE) + 0x8000000000000000`). Only mode 3 strips that bit.
  In mode 2 `type_info::name()` returns the tagged pointer, and `==`, `before()` and `hash_code()`
  dereference it. That works only if the CPU ignores the top byte for user loads (not checked on the
  iPad), and passing such a pointer to the kernel would fail.
- **Consumers would not get the same value.** Qt does not export the define (it is not in
  `Qt6Core`'s interface definitions), so every consumer's inline `type_info` code stays in mode 3
  while QtWaylandClient's is in mode 2. `hash_code()` of the same type then differs between images.
- **Why mode 2 would still fix this one case:** the roles are pointers to incomplete Wayland
  structs (`xdg_toplevel *`). Clang gives their RTTI internal linkage in every translation unit, so
  there is no bit and the names compare by string. That is exactly the case the "unique RTTI"
  assumption of modes 1 and 3 gets wrong, in every TU, not only across dylibs.

Nothing was changed for 49. The popup `void *` workaround stays (now port patch 0007).

## 50: FindGLESv2 uses ANGLE, and the sweep

- **Patch** `x11/ports/qtbase/patches/0005-ios-findglesv2-angle-not-opengles-framework.patch`: when
  `<prefix>/lib/angle/libGLESv2.dylib` exists next to Qt, `find_library`/`find_path` look only there
  (`NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH`), never at `OpenGLES.framework`. The prefix is taken
  from the file's installed place (`<prefix>/usr/lib/cmake/Qt6`) and from `QT_BUILD_INTERNALS_PATH`.
  It took three tries:
  - +ios7 used only `CMAKE_CURRENT_LIST_DIR`. Qt **module** builds load FindGLESv2 from the qtbase
    source tree (`QT_SOURCE_TREE/cmake`, recorded in `QtBuildInternalsExtra.cmake`), where that
    guess points nowhere; qt6-declarative +ios4 still linked the framework in 50 dylibs.
  - +ios8 added `QT_BUILD_INTERNALS_PATH`; qt6-declarative +ios5 links ANGLE (0 of 95 dylibs link
    the framework; `libQt6Quick` links `/var/jb/lib/angle/libGLESv2.dylib`).
  - +ios9 tests `CMAKE_SYSTEM_NAME STREQUAL "Darwin"` instead of `APPLE AND NOT IOS`: Mixxx's
    `IOS_DESKTOP` sets `APPLE OFF`, so its configure still took the framework.
  - The three contexts (installed file, module build, no ANGLE) were checked with a small CMake
    project on the host before +ios8 and +ios9.
- **`qopengl.h` is left alone.** Making it include ANGLE's Khronos headers is not clean today:
  `recipes/kwin-ios-fixes.sh` (the `OpenGLES.framework` guards it pre-defines, lines 149 and 992-1011)
  and `ports/krita/patches/0014-opengles-desktop-token-compat.patch` are written against Apple's
  header branch, so the change would have to go with kwin and krita rebuilds. Not a question; noted
  for whoever next rebuilds kwin.
- **Sweep** (newest deb of every package in build_dist, `otool -L` on every Mach-O; the 0ad deb did
  not fit the scratch space and was skipped, it has no Qt):
  - 654 Mach-Os in **89 debs** link `/System/Library/Frameworks/OpenGLES.framework/OpenGLES`. Every
    one of them is a Qt6::Gui consumer; the only source is Qt's installed `FindGLESv2.cmake`.
  - No other find module, `.pc` file or meson dependency in build_base names OpenGLES (grep of
    `lib/pkgconfig`, `share/pkgconfig`, `lib/cmake`, `share/ECM`, mkspecs; the only hits are the
    find module and Qt's unused uikit mkspec). No recipe or port patch adds it.
  - Other GL oddities found, not OpenGLES and not changed: `libxios-glue0` links
    `@rpath/libGLESv2.2.dylib` with compatibility version 3.0.0 (Mesa's), but its first rpath is
    `/var/jb/lib/angle`, so ANGLE's library is loaded; gl4es, imv, SFML, GLEW, GLU and mesa-demos
    link gl4es/Mesa `libGL.1.dylib` on purpose.
- **Relinked now:** mixxx 2.6.0~alpha+ios15 (below). qt6-declarative +ios5 was rebuilt anyway (51).
  kf6-codecs +ios2 does not link QtGui.
- **Pick it up at their next rebuild** (88 debs, a dead framework load for all but Mixxx, per O3's
  bind scan): ark, breeze, dolphin, gwenview, kactivitymanagerd, kate, kcalc, kde-cli-tools,
  kdecoration, kf6-auth, kf6-bookmarks, kf6-breeze-icons, kf6-colorscheme, kf6-completion,
  kf6-config, kf6-configwidgets, kf6-crash, kf6-declarative, kf6-filemetadata, kf6-globalaccel,
  kf6-guiaddons, kf6-iconthemes, kf6-idletime, kf6-itemviews, kf6-jobwidgets, kf6-kcmutils,
  kf6-kded, kf6-kio, kf6-kirigami, kf6-kirigami-addons, kf6-kquickcharts, kf6-newstuff,
  kf6-notifications, kf6-notifyconfig, kf6-parts, kf6-prison, kf6-pulseaudio-qt,
  kf6-qqc2-desktop-style, kf6-runner, kf6-solid, kf6-sonnet, kf6-statusnotifieritem, kf6-svg,
  kf6-syntax-highlighting, kf6-texteditor, kf6-textwidgets, kf6-wallet, kf6-widgetsaddons,
  kf6-windowsystem, kf6-xmlgui, kglobalacceld, knighttime, konsole, krita, kscreen, kwayland, kwin,
  kwrite, ladybird, layer-shell-qt, libkscreen, libplasma, libpoppler-qt6-3, milou, okular,
  phonon4qt6, plasma-activities, plasma-desktop, plasma-integration, plasma-mobile, plasma-nano,
  plasma-pa, plasma-workspace, plasma5support, polkit-kde-agent-1, polkit-qt6-1, powerdevil,
  qt6-5compat, qt6-image-formats, qt6-location, qt6-positioning, qt6-shadertools, qt6-svg, qt6-tools,
  systemsettings, xdg-desktop-portal-kde. (Rebuilt here: qt6-declarative; mixxx.)

## 54: Metal off (done) and the default platform list (not done, question 2)

- `-DFEATURE_metal=OFF` needed `-DFEATURE_graphicsframecapture=OFF` too: on Apple, Qt compiles only
  the Metal backend of QGraphicsFrameCapture (Xcode frame capture), which fails without Metal; the
  first +ios7 build stopped there. QGraphicsFrameCapture is a private debugging class.
- ABI check: libQt6Gui lost 19 exports (`QMetalLayer`, `lcMetalLayer`, `QGraphicsFrameCapture::*`);
  QtCore, QtWidgets, QtOpenGL and QtWaylandClient lost none. A byte search of every Mach-O in the
  newest debs found no user of any of the 19. `Qt6::Gui` no longer carries `-framework Metal`.
- **Default platform.** There is no CMake spelling for a fallback list in Qt 6.10:
  `QT_QPA_DEFAULT_PLATFORM` reaches the C++ as `QT_QPA_DEFAULT_PLATFORM_NAME="${QT_QPA_DEFAULT_PLATFORM}"`
  in a list-valued `DEFINES` argument (`src/gui/CMakeLists.txt:285`), so `wayland;offscreen`,
  `wayland\;offscreen` and `wayland$<SEMICOLON>offscreen` all split into two broken `-D` flags
  (checked with a CMake mock of the same argument passing). `QT_QPA_PLATFORMS` only takes its first
  entry as the default. O3's "the fallback was checked" was the `QT_QPA_PLATFORM` environment
  variable, which does split on `;` at run time. The default stays `offscreen`. Two patches are
  possible, so this is question 2.
- **Tests on the iPad (qt6-base +ios8, qt6-declarative +ios5, KDE restarted):**
  - KDE came up (panel, Kickoff, System Settings drawn; screenshots looked at).
  - Qt Quick without `QSG_RHI_BACKEND`: `plasmawindowed org.kde.plasma.folder` started from an ssh
    shell as mobile with no `QSG_*` variable logged
    `Creating QRhi with backend OpenGL` and `RENDERER: ANGLE (Apple, ANGLE Metal Renderer: Apple M1 GPU ...)`.
  - The D-Bus-activated logout dialog: `QSG_RHI_BACKEND` was emptied in the bus's activation
    environment (`dbus-update-activation-environment QSG_RHI_BACKEND=`), then
    `org.kde.LogoutPrompt.promptLogout`; `ksmserver-logout-greeter` started and drew (screenshot),
    no crash report; cancelled, and the variable was restored to `opengl`.
  - Krita without its wrapper: `krita.real` with only `QT_QPA_PLATFORM=wayland` and the session's
    display variables, no `QSG_RHI_BACKEND`: the welcome window drew (it has the `QQuickWidget` that
    crashed in 8.49), OpenGL RHI on ANGLE, no crash report. Krita was installed for this and purged
    again, with the three libraries it pulled in (libquazip1-qt6, libturbojpeg0, libunibreak7).
  - A Qt tool from ssh: `qtdiag` (qt6-tools) with neither `WAYLAND_DISPLAY` nor `QT_QPA_PLATFORM`
    ran on `offscreen` and exited 0. That is the unchanged default, not a fallback.

## O3 q4: the qtbase Wayland script as port patches

`recipes/qtbase-wayland-ios-fixes.sh` is no longer called; its three edits are
`ports/qtbase/patches/0006-wayland-reattach-popup-after-role.patch`, `0007-wayland-popup-role-as-void-pointer.patch`
and `0008-wayland-no-generic-unix-theme.patch` (made with `command diff` from the script's output on
fresh 6.10.3 files; the series applies to fresh sources and gives the same files as the script).
0008's original reason is gone: qtbase.mk step 14 now builds QGenericUnixTheme (libQt6Gui exports
it), so 0008 only keeps the old behaviour (question 3). Kickoff and its cascading submenu opened as
popups after the KDE restart, so 0006 and 0007 still work.

## 51, 52: qt6-declarative 6.10.3+ios5

- `ports/qtdeclarative/patches/0001-ios-qv4-jit.patch` (the old `recipes/qtdeclarative-ios-jit.patch`
  with a header) and `0002-shortcut-ignores-hidden-windows.patch` (the QTBUG-146992 edit of
  `qtdeclarative-ios-fixes.sh`), with a `series`; the recipe calls `DO_PATCH` instead of the script
  and the hand-made `.xios-jit-applied` marker. The Flickable hunk is gone. Checked on fresh 6.10.3
  files: the series gives the script's and patch's output minus the Flickable hunk.
- +ios4 was built but linked OpenGLES.framework (50), so +ios5 is the installed one.
- **Tested:** the old crash was "real Plasma folder views corrupt the constructor return path while
  instantiating GridView/ListView". `plasmawindowed org.kde.plasma.folder` instantiated the folder
  view (window drawn, an empty `~/Desktop`), Kickoff's lists, System Settings' sidebar and the
  logout greeter all drew, and no crash report appeared. **Not tested:** flick feel. The input tool
  (`iosc-input-test`) has a slow drag and smooth-scroll events, no fling, and none of the lists
  opened here was long enough to scroll. The owner should flick a long list (System Settings >
  Shortcuts, Dolphin's places) once.

## 63: `QT_QPA_PLATFORM=wayland`

- `apps/iosc-desktop/xios-capability-profiles.sh` (iosc-client-gpu and the Plasma profile),
  `apps/iosc-desktop/xios-session-lib.sh` (both fallbacks) and `wayland/run-kde-plasma.sh` now default
  to `wayland`; `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION=wayland-egl` stays, and is now also set in the
  iosc-client-gpu profile and its fallback, which had only the platform name. xios-session
  1.0.86-40. The Mixxx wrapper changed the same way (mixxx +ios15).
- **Measured:** `kf.guiaddons: No modifierkeyinfo backend for platform "wayland-egl"` was in every
  KDE log before (3 of 3 logs); after the restart with -40 the new `kde-plasma.log` has none.
- **Workarounds that existed only for the "wayland-egl" name:** none found. Grep of every fix script,
  recipe and port patch for `wayland-egl` and for `platformName()` tests: libkscreen's
  `startsWith("wayland")` checks and KWindowSystem's are upstream code; krita patch 0020 accepts both
  names; the other hits (sdl2, sdl3, mesa-demos, firefox, wayland, mpv, ladybird) are the
  `wayland-egl` library or buffer integration, not the platform name. So nothing was reverted.
- Not checked one by one: the shortcut recorder's inhibitor, KCompletionBox and the appmenu paths
  (they now see "wayland"; no crash or new warning in the session log).

## 65: host Linguist tools

- `recipes/qt6-common.mk`: new rule `$(QT6_HOST_PATH)/bin/lrelease` and alias `host-qttools`
  (guarded like the other host rules): host qttools with `FEATURE_linguist=ON`, libclang off, the
  rest off. It installs lrelease, lconvert and lupdate into `build_tools/host-qt-6.10.3`. A cross
  build finds `Qt6LinguistTools` there by itself (Qt6Config looks up `*Tools` packages in
  `QT_HOST_PATH`); kcodecs' cache shows `Qt6LinguistTools_DIR=.../host-qt-6.10.3/lib/cmake/Qt6LinguistTools`.
- 62 recipes commented out `ecm_install_po_files_as_qm` ("ios-bringup-no-linguist"). The sed (or
  the fix-script line) is gone from all of them, and each one's `-setup` now depends on
  `host-qttools`, since the call is `REQUIRED`. The host kf6 builds in `kf6-common.mk` keep theirs.
- **Example:** kf6-codecs 6.30.0+ios2 ships 102 `share/locale/*/LC_MESSAGES/kcodecs6_qt.qm`
  (+ios1: 0). Installed on the iPad; `.../it/LC_MESSAGES/kcodecs6_qt.qm` is there. Not checked that
  a program shows Italian text from it.
- **Pick it up at their next rebuild** (their tarballs have `poqm/*.po`): karchive, kauth,
  kbookmarks, kcompletion, kconfig, kcoreaddons, kdbusaddons, kglobalaccel, kholidays, kirigami,
  kitemviews, kjobwidgets, kstatusnotifieritem, ksyntaxhighlighting, kwidgetsaddons, kwindowsystem,
  phonon, qqc2-desktop-style, solid, sonnet, libkscreen (21). The other recipes that had the sed
  have no `poqm` directory, so nothing changes for them.
- Separate, not done: breeze, kde-cli-tools, kscreen, systemsettings and plasma5support comment out
  `ki18n_install(po)`, which is gettext `.mo` and needs no Linguist (question 4).

## Coordinator item: qtpaths in qt6-base-dev

- qt6-base-dev (from +ios7) no longer ships `bin/qmake`, `qmake6`, `qtpaths`, `qtpaths6` and
  `target_qt.conf`. All four tools are 300-byte scripts that run
  `/home/pi/repos/Procursus-roothide/build_tools/host-qt-6.10.3/bin/...` through `target_qt.conf`: the
  build host's tools, useless on the iPad. They stay in the stage and so in build_base, where cross
  builds use them. `qt-cmake`, `qt-cmake-create` and `qt-configure-module` run `cmake` from `PATH`
  and stay. No other host-wrapper script is in the -dev deb's `bin/`.
- qt6-tools 6.10.3+ios3 (repackaged, no rebuild): `Replaces:` and `Breaks: qt6-base-dev (<< 6.10.3-2+ios7)`.
  On the iPad, `apt-get install -s qt6-base-dev` next to qt6-tools +ios3 installs with no conflict.

## Measurements

| what | before | after |
|---|---|---|
| Mach-Os linking OpenGLES.framework, qt6-declarative | 50 | 0 (of 95 dylibs) |
| OpenGLES.framework in `mixxx.real` | linked | not linked (ANGLE) |
| `No modifierkeyinfo backend` lines per KDE start | 1 | 0 |
| `.qm` files in kf6-codecs | 0 | 102 |
| libQt6Gui exports | 8847 | 8828 (19 Metal and frame-capture symbols, no users) |

## Packages left to rebuild

- For the OpenGLES link (50): the 88 debs listed under 50.
- For translations (65): the 21 frameworks listed under 65.
- layer-shell-qt keeps its popup `void *` side until question 1 is answered.

## Tracked files now unused (the owner deletes them; agents can't)

- `x11/linux-build/recipes/qtbase-wayland-ios-fixes.sh`
- `x11/linux-build/recipes/qtdeclarative-ios-fixes.sh`
- `x11/linux-build/recipes/qtdeclarative-ios-jit.patch`

## Questions for the owner

1. **(49) `std::any` across dylibs: the define is not proper.** `surfaceRole<xdg_toplevel>()` still
   returns null outside QtWaylandClient, so KWindowSystem's setMainWindow, xdg-foreign, xdg-dialog
   and toplevel tag/description do nothing. Options:
   - (a) build qtbase with `-D_LIBCPP_TYPEINFO_COMPARISON_IMPLEMENTATION=2` anyway. It works for
     this case, but it ignores the RTTI bit clang sets on this target and leaves consumers in mode 3
     (details above): a workaround.
   - (b) a qtbase patch so the Wayland roles do not depend on RTTI identity: QtWaylandClient returns
     each role as a `void *` plus its kind, and `surfaceRole<T>()` (an inline template in
     `qplatformwindow_p.h`) compares the kind before casting. It changes a private header, so the
     two consumers, kwindowsystem and layer-shell-qt, need a rebuild (and patch 0007 and
     layer-shell-qt's popup special case go away).
   - (c) leave it.

   Recommended: (b). Test: KWindowSystem::setMainWindow on a portal dialog, and Plasma popups.
2. **(54) Default platform with a fallback.** Qt 6.10 cannot take `wayland;offscreen` as its
   default (above). Options:
   - (a) a qtbase patch that enables Qt's own Linux selection on this build
     (`qguiapplication.cpp:1527`, `#if defined(Q_OS_UNIX) && !defined(Q_OS_DARWIN)`): with
     `WAYLAND_DISPLAY` set it tries `wayland` first and then the default, with `DISPLAY` set `xcb`,
     otherwise the default, which stays `offscreen`. That is upstream's behaviour on Linux.
   - (b) a qtbase patch that lets `QT_QPA_DEFAULT_PLATFORM` hold a list again (as Qt 5 did), passed
     with another separator and split in `createPlatformIntegration()`.

   Recommended: (a): upstream code, no connection attempt when there is no display, and the same
   result as `wayland;offscreen` inside the session.
3. **(O3 q4) Patch 0008 (no generic Unix theme).** Its reason is gone. Dropping it gives Qt apps
   started without `QT_QPA_PLATFORMTHEME` the generic/GNOME/KDE theme that Qt picks from the desktop
   (fonts, icon theme, D-Bus settings) instead of none; inside KDE the kde platform theme still wins.
   Recommended: drop it at the next qtbase rebuild and check a GTK-session Qt app and KDE.
4. **(65) `ki18n_install(po)` is commented out** in breeze, kde-cli-tools, kscreen, systemsettings and
   plasma5support, so they ship no gettext translations. That needs only the host `msgfmt`, which
   the KF6 flags already pin. Re-enable it at their next rebuilds? Recommended: yes.
