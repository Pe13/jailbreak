# An iOS target in upstream code

We build Linux desktop software with an Apple triple (`aarch64-apple-ios`, Darwin). Upstream
code and build systems see "Apple" and take their macOS or UIKit branches, though the program
runs on Wayland with PulseAudio and D-Bus. Most of these failures are silent: a feature isn't
compiled, a path is empty, a file isn't installed.

Sources: build probe `jg-macros.c` (`jg-macros-results-2026-12-02.txt`) for the compiler
macros and SDK contents; file:line citations in the pristine upstream trees (Qt 6.10.3, KF6
6.30.0) for the rest. Runtime symptoms ("Log Out did nothing") are observations from ports.

**Short version:** when a Linux program misbehaves only here, grep the source and build files
for `__APPLE__`, `TARGET_OS_*`, `Q_OS_IOS`/`Q_OS_MAC`/`Q_OS_APPLE`, CMake `APPLE`/`IOS`, and
Meson `host_machine.system() == 'darwin'`. Decide for each branch whether it describes the
*platform* (Mach-O, `.dylib` names, Darwin libc: keep it) or the *desktop* (AppKit, UIKit,
Metal, the menu bar, sandbox, `.app` bundles: take the Linux side).

## Compiler macros

- `TARGET_OS_OSX` is **defined as 0** on iOS, so `#ifdef TARGET_OS_OSX` is true. Use `#if`
  (both SDKs, `usr/include/TargetConditionals.h:143,166`; `jg-macros`).
- `__APPLE__`, `__MACH__`, `TARGET_OS_MAC` and `TARGET_OS_IOS` are 1 (`jg-macros`), so code with one Apple branch takes the macOS
  one (FIX_STRATEGIES 8.41: zero-ad linked `osx_*` symbols while compiling only the Unix
  sources).
- `__unix__` (and `__unix`) is **not** defined on Darwin (`jg-macros`;
  `build_base/.../include/EGL/eglplatform.h:112,122`). Khronos/ANGLE `eglplatform.h` picks X11 native
  types only for `USE_X11` or `__unix__`, so X11+EGL code gets `void *` types:
  `incompatible integer to pointer conversion assigning to 'EGLNativeWindowType'`. Define
  `USE_X11` before the EGL includes in X11-only sources (FIX_STRATEGIES 8.38).
- `__MAC_OS_X_VERSION_MIN_REQUIRED` is undefined on iOS, so tests of it are false (only
  `__ENVIRONMENT_IPHONE_OS_VERSION_MIN_REQUIRED__` is set; `jg-macros`).
- The iOS SDK lacks AppKit, FSEvents and ApplicationServices; iconv is a separate library
  (`-liconv`) (FIX_STRATEGIES 8.41).

## Qt

- `Q_OS_MAC`, `Q_OS_APPLE` and `Q_OS_DARWIN` include iOS
  (`qtbase/src/corelib/global/qsystemdetection.h:55,57,70,75,156`); Qt defines `Q_OS_IOS` for any iOS
  target, whatever the platform plugin. An app then references AVAudioSession or idle-timer
  functions, uses the native menu bar and macOS sandbox code (FIX_STRATEGIES 8.73). Code for
  the Mac wants `Q_OS_MACOS`.
- **Qt Quick picks Metal on Apple platforms.**
  - **Source:** `qtdeclarative/src/quick/scenegraph/qsgrhisupport.cpp:84-103` (Metal when
    `QT_CONFIG(metal)`, unless `QSG_RHI_BACKEND` says otherwise).
  - **You see:** a crash in `objc_msgSend` under `QRhi::updateSwapChainProxyData` (from
    `QBackingStoreRhiSupport::swapChainForWindow`) on the first frame (observed).
    **Unverified:** that it's because Qt treats the window id as a UIView.
  - **In code:** `QSG_RHI_BACKEND=opengl` in the environment of every Qt process, including
    those D-Bus activates, which get the bus's environment, not the session's
    (FIX_STRATEGIES 8.49, 8.68).
- **`QStandardPaths` follows UIKit.** Qt's UIKit build (`qstandardpaths_mac.mm:90-108`):
  - returns an **empty** `ApplicationsLocation`, so `locate()` never finds `.desktop` files
    (KWin showed the Wayland logo for GTK windows). Patched:
    `x11/ports/qtbase/patches/0003-ios-applications-location.patch` (FIX_STRATEGIES 8.66);
  - takes user folders (Documents, Music, ...) from the OS (`/var/mobile/...`), not `$HOME`.
    Patched for every Qt app: `0004-ios-user-folders-under-home.patch` (FIX_STRATEGIES 8.73).
    Config, data and cache locations still come from the OS; the KDE session depends on that.
  When another Qt location acts empty on iOS, read that file's UIKit branch first.

## CMake and KDE (ECM)

- CMake sets `APPLE`. Procursus passes `CMAKE_SYSTEM_NAME=Darwin` (`Makefile`), so `IOS` is
  unset unless a recipe sets the system name to `iOS`. Upstream `if (APPLE)` defaults apply:
  - **KConfig is built without D-Bus** (`USE_DBUS` off on Apple; `kconfig/CMakeLists.txt:44-48`), so settings changes reach
    running programs only after a restart; nothing fails. Pass `-DUSE_DBUS=ON`
    (`kconfig.mk`, FIX_STRATEGIES 8.64). Check other frameworks for the same pattern when a
    cross-process signal never arrives.
  - **ECM builds executables as `.app` bundles** (`KDECMakeSettings.cmake:245`,
    `KDEInstallDirsCommon.cmake:240`, `KDEInstallDirs6.cmake:314-318`): `bin/<tool>` becomes
    `Applications/KDE/<tool>.app/<tool>`, while D-Bus `.service` and `.desktop` files still name
    the Linux path. You see: something D-Bus should start never appears; the bus log says the
    program doesn't exist (Log Out did nothing). Link the bundled tools back to the paths
    their services name (FIX_STRATEGIES 8.67).
- Hiding `APPLE` and `IOS` from an app's CMake with a build option makes its Linux branches
  apply; keep the real `__APPLE__` where it describes the platform (FIX_STRATEGIES 8.73,
  Mixxx's `ios-desktop` branch).

## Meson

- `host_machine.system()` is `'darwin'` (**Unverified** by a run; implied by the guards that
  fire). Upstream often skips desktop data on Darwin
  (`gnome-text-editor/data/meson.build:1`: `if host_machine.system() not in ['windows', 'darwin']`): the app runs from a shell but no
  launcher shows it, and its deb has no `.desktop` file (`gnome-text-editor`). Patch the
  condition (FIX_STRATEGIES 8.62). To find others, list GUI debs without a `.desktop` file.
- Meson's GNU-ld-only options (`--version-script`) need a Darwin guard: `linking-and-dyld.md`.
