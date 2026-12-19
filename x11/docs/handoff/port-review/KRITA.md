# Krita: Qt 6.6-era patches dropped (question 62, work queue item 18, 2026-12-08)

Status: **built and tested on the iPad (2026-12-08), passed.** See "Device test" below. The iPad had gone offline during the build; the test ran once it was back (100.94.183.71, Tailscale).

## Result

- **krita 6.1.0~prealpha+git20260730.5ea9d77+ios7** built with `make rebuild-krita-package` (87.5 MB deb in `build_dist/iphoneos-arm64-rootless/1900/krita/`).
- `otool -L` on all 157 Mach-O files in the deb: 0 link `OpenGLES.framework`, 157 link `/var/jb/lib/angle/libGLESv2.dylib`; `krita.real` links ANGLE GLESv2 and EGL (qt6-base 6.10.3-2+ios9 patch 0005).
- Control: `qt6-base (>= 6.10.3)`. New `build_info/krita.changelog` (earlier versions have no entry).

## Dropped (removed from `series`; sync removed them from Procursus `build_patch/krita`)

Evidence for each: Qt 6.10.3 headers in `build_base`, and a `-fsyntax-only` compile of the affected translation units against them, with the series minus these patches applied to fresh krita sources, and with the `-include QtCore/qtclasshelpermacros.h` flag (patch 0008) removed from the compile line. All of these compiled with exit 0: `KoSvgTextShapeMarkupConverter.cpp`, `KoCssTextUtils.cpp`, `kis_painting_assistant.cc`, `KoColorSpaceRegistry.cpp`, `KisSurfaceColorimetry.cpp`, `kkeysequencewidget.cpp`, `KisShortcutsEditor_p.cpp`, `KisOpenGLModeProber.cpp`, `kis_opengl.cpp`, `kis_image.cc` (the last three include `KisSurfaceColorSpaceWrapper.h` and `kis_lockless_stack.h`). The real build compiled all 3,524 steps too.

| Patch | Why obsolete |
|---|---|
| 0004 colorspace-compat | Changed `< 6.0` to `< 6.8`; both are false for Qt 6.10, so the same branch compiles. |
| 0005 debug-optional-compat | Qt 6.10 `qdebug.h` has `operator<<(const std::optional<T> &)`. |
| 0006 string-view-compat | Qt 6.10 compares `QStringView` with string literals and `QChar` directly; the compile above uses the original code. |
| 0007 header-compat | Hunk 1 undoes a 0006 line. Hunk 2 added `qtclasshelpermacros.h` to `kis_lockless_stack.h`; Qt 6.10's `qglobal.h` includes it, and the header already includes `QAtomicPointer`. |
| 0008 class-helper-macros | Forced `-include qtclasshelpermacros.h` for Qt 6.6; same reason as 0007. Compiled without the flag. |
| 0011 bt2100-compat | `QColorSpace::Bt2100Pq` is in Qt 6.10 `qcolorspace.h`, and the `>= 6.8` guard is true. |
| 0012 painting-assistant-string-view | Same as 0006. |

Full repo-relative paths for the lead to delete with `git rm` (I cannot delete tracked files):

- `x11/ports/krita/patches/0004-qt66-colorspace-compat.patch`
- `x11/ports/krita/patches/0005-qt66-debug-optional-compat.patch`
- `x11/ports/krita/patches/0006-qt66-string-view-compat.patch`
- `x11/ports/krita/patches/0007-qt66-header-compat.patch`
- `x11/ports/krita/patches/0008-qt66-class-helper-macros.patch`
- `x11/ports/krita/patches/0011-qt66-bt2100-compat.patch`
- `x11/ports/krita/patches/0012-qt66-painting-assistant-string-view.patch`

## Kept

- **0003 `qt66-ios-widget-compat` (shortened).** Qt 6.10.3 still has `QT_FEATURE_printdialog -1` on iOS (`QtPrintSupport/qtprintsupport-config.h`), so `<QPrintDialog>` and the shortcut-list printing code must stay compiled out. Its Qt 6.6 hunk (kkeysequencewidget `< 6.7`) is removed; the header comment says so. The file name is now misleading (question 1).
- 0001, 0002, 0009, 0010, 0013-0020: not Qt 6.6 patches (iOS, lcms 2.12, GSL, ANGLE tokens, single instance). 0014 and 0016 stay as written for Apple's GL header branch (see QT-FIXES.md, question 50 note).
- The recipe had no seds of that era. The series applies to fresh sources with `patch -p1` (all 13 patches, rc 0).

## Extra change the build needed

The first rebuild failed at configure: the stock `libfftw3-dev` in the sysroot (autotools, 2026-11-15) ships `FFTW3Config.cmake`, which includes a missing `FFTW3LibraryDepends.cmake`, so krita's `find_package(FFTW3)` errors. The 2026-11-13 krita build predates that fftw and has no libfftw3 load command, so FFTW was never part of the package. `krita.mk` now passes `-DCMAKE_DISABLE_FIND_PACKAGE_FFTW3=TRUE`, which keeps the package as it was (no new dependency).

## Device test (2026-12-08, iPad13,16, KDE session, 100.94.183.71)

- **Install** from the LAN repo: `apt-get install krita` pulled in three packages that were not installed: libquazip1-qt6 1.4+ios1, libunibreak7 7.0+ios1 and libturbojpeg0 3.1.1+ios1 (88 MB download, 247 MB on disk). `dpkg-query -W` was saved before (876 packages).
- **Start:** `krita` as mobile in the KDE session (`WAYLAND_DISPLAY=kwin-ios-test`, HOME, XDG_* and CFFIXED_USER_HOME under `/var/jb/var/mobile`). The start page drew about 25 s after launch; the log has only a QML binding-loop warning, a fontconfig locale warning and the missing xkb Compose file, plus `iosc_egl: window surface 1280x960 (3 IOSurface buffers)` and the GPU fence line.
- **Canvas:** File > New, default 2480x3508 RGB/8-bit, created. Paint Layer 1 and Background showed.
- **Brush strokes:** injected with `iosc-input-test`: two mouse drags (solid black lines) and one pencil stroke with a pressure ramp (the line fades in from light grey to black, so pressure reached the brush). They drew where injected, with the default Bristles-4 Glaze brush at 70 px.
- **Brush presets docker:** it was open by default; clicking the second preset changed the brush to "Bristles-3 Large Smooth" (status bar and toolbar, size 70 to 110 px).
- **Save:** File > Save, typed a path in the dialog. The injected text path mangled it (`/` became `-` and `-` became `'`), so the file is `-var-jb-var-mobile-tmp-krita'test.kra` in `/var/jb/var/mobile/Pictures` (the dialog's default folder), 523,641 bytes, not in `tmp`. That is an input-injection quirk, not a Krita bug. Everything stayed under `/var/jb`.
- **Close and reopen:** closed the document (start page, with a recent-images thumbnail of the three strokes), reopened it from Recent Images: same three strokes, same two layers, 2480 x 3508.
- **Crash reports:** `/var/mobile/Library/Logs/CrashReporter` listing before and after are identical (the only krita reports are from 2026-11-05 and 11-06).
- **Screenshots** (host scratch, not in the repo): `/tmp/claude-1000/s/380784103538/scratchpad/s4.png` (strokes), `s5.png` (preset changed), `s11.png` (reopened file).
- **Not tested:** the Ctrl+S shortcut (an injected Ctrl chord did nothing, as already known), filters, other brush engines, FFTW (off), printing (compiled out).
- **Cleanup:** Krita stopped (kill, its only process), `.kra` and test log deleted, `apt-get purge krita libquazip1-qt6 libunibreak7 libturbojpeg0`. `dpkg-query -W` after is identical to the list before. Krita's own settings written by the run (kritarc, recent files) are under `/var/jb/var/mobile` and were left.

## Questions

1. **(low) Rename patch 0003?** Options: (a) keep the name (no deletes needed); (b) `git mv` it to e.g. `0003-ios-no-printdialog-shortcuts.patch` and update `series`. Recommended: (b) at the next krita change.
2. **(low) FFTW.** Options: (a) keep it off, as built (same as before); (b) fix the fftw package so its CMake config is complete (ship an empty `FFTW3LibraryDepends.cmake`; krita's `FindFFTW3.cmake` rebuilds the targets itself), then enable FFTW in krita for faster convolution, and add `libfftw3-double3`/`libfftw3-single3` to its Depends. Recommended: (a) now; (b) is a feature, so do it only if wanted.
3. **(info) Disk.** `/tmp` (tmpfs) was full from other jobs during this work; my scratch was on `/home` and is deleted.
