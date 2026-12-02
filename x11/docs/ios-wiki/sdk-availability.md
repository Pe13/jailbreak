# SDKs, headers and availability annotations

**Short version:** an annotation or a missing declaration is a claim to check on the device,
not a fact. If the device has the symbol, patch the SDK (`x11/ports/ios-sdk`), not the port.
Recipes on the 27.2 SDK must keep `build_base`'s include directory off their path.

`API_AVAILABLE(ios(17.0))` in an SDK header says when Apple made a symbol public, not when it
appeared. `API_UNAVAILABLE(ios)` says Apple doesn't support it on iOS, not that iOS lacks it.
Older iOS versions often export and honour symbols the SDK hides or dates later, and a newer
SDK can even re-date a symbol an older SDK declared. Before writing a fallback for a "missing"
API, check the device: `dlsym` the symbol in its framework and *use* it in a small probe. The
reverse also happens: a symbol can exist and do nothing.

**You see:** `'X' is only available on iOS 17.0 or newer [-Werror,-Wunguarded-availability-new]`
(Firefox builds with that warning as an error), `'X' is unavailable: not available on iOS`,
or a declaration missing from the header altogether.

## SDKs in use

- `~/cctools/SDK/iPhoneOS.sdk`: Theos's iPhoneOS 16.4/16.5 SDK, used by most Procursus recipes.
- `~/xios-toolchains/swift-6.4.3/sdk/iPhoneOS27.2.sdk`: the Xcode 27.2 SDK from
  `x11/tools/make-swift-sdk.sh`, used by Swift and by Firefox. It is a **git repository**: the
  download is the first commit, then one commit per patch step (`git -C <SDK> log`).

## `build_base` headers break a build on the newer SDK

- **You see:** errors inside system headers, e.g. `build_base/.../usr/include/time.h:198: error:
  a type specifier is required for all declarations`, `sys/_types/_fd_def.h: expected function
  body` after `zlib.h`, or CMake's `Host compiler appears to require libatomic`.
- **Fact:** Procursus's `setup` copies `time.h`, `unistd.h` and `spawn.h` from the target
  SDK into `build_base/.../include` with `__IOS_PROHIBITED`/`__TVOS_PROHIBITED`/
  `__WATCHOS_PROHIBITED` stripped (`Procursus-roothide/Makefile:1572-1582`), and a few others
  (FSEvents, `objc-runtime.h`, stdatomic) from the macOS sysroot (`:1476`, `:1534`, `:1546`);
  the default `CFLAGS` put that directory before the SDK (`:562`). Against the 27.2 SDK these
  16.4-era copies shadow its own headers. CMake's `find_package(ZLIB)` returns that directory
  too. (This page said "macOS libc headers" until 2026-12-02.)
- **Source:** citations above (`jg` audit, 2026-12-02); the errors observed building
  `swift-toolchain` (FIX_STRATEGIES 8.75).
- **In code:** FIX_STRATEGIES 8.75 (empty CMake flags, `CMAKE_FIND_ROOT_PATH` = the SDK,
  private copies of the few dependency headers needed).

## A stub can promise symbols the device lacks

The SDK's `.tbd` files are the link-time stand-ins for the device's libraries. A newer SDK's
stub may list symbols that an older iOS doesn't have, and if no availability annotation
covers them the program **links fine and dies at launch** (`dyld: Symbol not found`).

- **You see:** a clean build, then `dyld: Symbol not found: __ZNSt3__13pmr15memory_resourceD2Ev`
  (or another symbol) when the program starts on the iPad.
- **Fact:** the 27.2 SDK's `libc++.tbd` and `libc++abi.tbd` listed 101 symbols iOS 16.6's
  libc++ lacks (`std::pmr`, `bad_expected_access<void>`, some codecvt and typeinfo-name
  entries); libc++ can't annotate `std::pmr` (a clang bug breaks `std::string` when it does).
  The 16.4 SDK's stub never listed them, so there it was a link error.
- **Source:** `cxx-tbd-symbols.py`, `cxx-tbd-check.c`, `cxx-tbd-results-2026-12-02.txt` (every
  stub symbol looked up on the device); `cxx-pmr-link.sh`,
  `cxx-pmr-link-results-2026-12-02.txt` (link behaviour before and after the fix).
- **Fixed** by `ios-sdk` patch 0003: the stubs list only what iOS 16.6 has.
- **In code:** other stubs can do the same. When code meets a newer SDK or newer headers, run
  `x11/tools/check-device-libcxx.sh <device> <build_stage dir>` on the result: it asks the
  device's libc++ for every `std::` symbol the binaries import. For another library, the
  same check is `cxx-tbd-check.c` with its path changed.

## When the annotation is wrong: patch the SDK

Header fixes go in `x11/ports/ios-sdk/patches` (with a `series` file); each patch header says
how the fact was checked. `make-swift-sdk.sh` applies them, and `install-swift-toolchain.sh`
refreshes an installed toolchain's copy when the patch level changes. Don't work around a
wrong annotation in each port (aliases with `__asm__` labels, `-Wunguarded-availability`
pragmas, `dlsym` wrappers).

The SDK copied by hand to the iPad for on-device Swift
(`/var/jb/var/mobile/theos/sdks/iPhoneOS27.2.sdk`) does not get these patches automatically.

## Known cases (iOS 16.6)

| Symbol | SDK says | On the device | Probe | Fix |
|---|---|---|---|---|
| VideoToolbox `kVTVideoDecoderSpecification_Enable/RequireHardwareAcceleratedVideoDecoder`, `kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder` | 27.2: `ios(17.0)`; 16.4: `ios(8.0)` (originals: `git -C <27.2 SDK> show 61eba407`) | exported and honoured (the `UsingHardware…` property isn't answered, see `videotoolbox.md`) | `vtkeys.c`, `jg-vt.c` | `ios-sdk` 0001 |
| VideoToolbox `kVTVideoEncoderSpecification_Enable/RequireHardwareAcceleratedVideoEncoder`, `kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder` | 27.2: `ios(17.4)`; 16.4: `ios(8.0)` | exported and honoured | `vtkeys.c` | `ios-sdk` 0001 |
| `posix_spawn_file_actions_addchdir_np` | unavailable on iOS (both SDKs) | in libsystem_kernel, works | `sysapis.c` | `ios-sdk` 0002 |
| `mach_vm_map`, `mach_vm_deallocate`, `mach_vm_read_overwrite` (`<mach/mach_vm.h>`) | the header is an `#error` on iOS (both SDKs) | in libSystem; called, work | `jg-sdkapis.c` | Ladybird port patch 0002 redeclares them; not yet moved to the SDK |
| `VTRegisterSupplementalVideoDecoderIfAvailable` | `ios(26.2)` | **absent** | `vtkeys.c` | right |
| `pthread_jit_write_protect_np` | unavailable on iOS (both SDKs) | **absent** | `sysapis.c`, `jg-sdkapis.c` | right |
| `pthread_jit_write_protect_supported_np`, `pthread_jit_write_with_callback_np` | 16.4: unavailable / not declared; 27.2: `ios(17.4)` | **absent** on 16.6 | `sysapis.c`, `jg-sdkapis.c` | right for 16.x |
| `system` | `__IOS_PROHIBITED` (both SDKs) | present, returns 127 (no `/bin/sh`) | `ports-libc.c` | right in practice; libiosexec's `system` → `ie_system` works |
| `fork` | available (prohibited only on watchOS/tvOS) | works under Dopamine | `ports-libc.c` | nothing to fix |
| `kIOMainPortDefault` / `kIOMasterPortDefault` | Main: `ios(15.0)`; Master: unavailable on iOS | both exported | `libc-symbols.c` | right; the trouble is `build_base`'s old IOKit header (`c-and-cxx-libraries.md`) |
| floating-point `std::to_chars` (used by `std::format`) | libc++: iOS 16.3 | present and correct on 16.6 | `cxx-runtime-symbols.cpp` | annotation right for a 16.0 target |
| `responsibility_spawnattrs_setdisclaim` | not declared (Firefox declares it for macOS) | **absent** | `sysapis.c` | right |
| `accept4`; the `SOCK_CLOEXEC` socket flag | not declared | **absent**; `socket()` rejects `SOCK_CLOEXEC` (EPROTONOSUPPORT) | `sysapis.c` | right |

Probes are in `x11/linux-build/probes-ios-platform/`, results in the `*-results-<date>.txt`
files next to them. Which functions and frameworks exist, SDK aside: `libsystem-and-frameworks.md`.
