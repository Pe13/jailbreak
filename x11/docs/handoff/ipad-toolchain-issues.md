# On-iPad Toolchain Issues

Every problem met while building on the iPad itself with the packaged toolchain (R28, CERN
ROOT, from 2026-12-03), so the owner can decide which deserve a fix in a package. Each entry:
what was seen, the cause, the workaround in use, and where a real fix would go. Workarounds
live in `~/root/env.sh` and `~/root/build.sh` on the iPad (`/var/jb/var/mobile/root`).

**Status:** *open* (workaround only), *fixed* (package changed and installed), *upstream*
(not ours; nothing to fix in the toolchain), *note* (worth knowing, probably no fix).

## Toolchain

### T1. clang targets iOS 27.2 by default (fixed)
- **Seen:** a plain `clang++ hello.cpp` gives `LC_BUILD_VERSION minos 27.2, sdk 27.2`, triple
  `arm64-apple-ios27.2.0`. The binary still ran on 16.6, but nothing would warn about APIs
  newer than 16.6. `xcrun --show-sdk-path` also answers the 27.2 SDK.
- **Cause:** `clang`, `clang++`, `clang-21` are `xios-tool-wrapper` (package `libllvm21`,
  `recipes/swift-toolchain.mk`), which hard-codes `theos/sdks/iPhoneOS27.2.sdk`; the toolchain's
  `xcrun.c` the same. No default deployment target, so clang takes the SDK's version.
- **Workaround:** `SDKROOT=~/theos/sdks/iPhoneOS16.5.sdk`, `IPHONEOS_DEPLOYMENT_TARGET=16.0`.
- **Fix (owner, 2026-12-03: keep the SDK choice, take the version from the running iOS):**
  patch `ports/swift-toolchain/patches/0006`: `xios-tool-wrapper` sets
  `IPHONEOS_DEPLOYMENT_TARGET` from `sysctl kern.osproductversion` (16.6 here) when it isn't
  set; `-target`/`-m*-version-min` still win. Installed `21.1.6+ios4`/`6.4.3+ios5` 2026-12-03:
  a plain `clang a.c` now gives `minos 16.6, sdk 27.2`.

### T2. clang crashes on deeply nested code: stack overflow (fixed)
- **Seen:** SIGSEGV (exit 139) compiling LLVM's `lib/BinaryFormat/Dwarf.cpp` and `ELF.cpp`,
  every time; crash report: 511 frames of `EmitLValue`/`EmitCallExpr` recursion ending on the
  stack guard page.
- **Cause:** `clang-21` has `stacksize 0` in LC_MAIN, so it gets iOS's small default main
  stack, and clang compiles on the main thread. Its guard
  (`StackExhaustionHandler::runWithSufficientStackSpace`) reads `RLIMIT_STACK` (8 MiB, as on
  macOS), thinks there is room, and never moves to a bigger stack.
- **Workaround:** a copy with LC_MAIN set to 8 MiB (`x11/linux-build/tools/macho-stack-size.py`,
  re-signed with `ldid -S`) at `~/root/toolchain/clang-21`, run by `~/root/bin/clang`/`clang++`
  with `-resource-dir` of the real one. It compiles both files. ROOT's executables (Cling
  recurses the same way) are linked with `-Wl,-stack_size,0x800000`.
- **Fix (owner, 2026-12-03):** `swift-toolchain.mk` links every toolchain executable with
  `-Wl,-stack_size,0x800000` (cctools ld64 on the host honours it). Installed `21.1.6+ios4`
  2026-12-03: `clang-21` has `stacksize 8388608`, and the stock `clang++` compiles
  `Dwarf.cpp` with ROOT's flags (no copy, no `-resource-dir`). Not
  checked: whether swift-frontend had the same problem on deep Swift code.

### T3. `install_name_tool` leaves an invalid signature (open)
- **Seen:** a test linked to `~/root/lib/libtbb.12.dylib` was killed at launch, exit 137:
  `SIGKILL - CODESIGNING`, "Invalid Page", inside dyld loading the library. `ldid -S` run on
  the library in place was killed the same way.
- **Cause:** CMake's install step rewrites the install rpath with `install_name_tool`, which
  warns "changes being made to the file will invalidate the code signature" and doesn't
  re-sign (Apple's re-signs ad hoc). The kernel caches the old signature for that file, so
  signing it in place doesn't help either.
- **Workaround:** `build.sh` re-signs every Mach-O a step installs on a new inode: copy,
  `ldid -S` the copy, move it over the original.
- **Fix:** cctools' `install_name_tool` (and probably `strip`, `lipo`) re-sign ad hoc after
  editing, as Apple's do.

### T4. LTO links fail: ld uses LLVM 16's libLTO (fixed)
- **Seen:** `ld: could not parse object file ...: 'Unknown attribute kind (86) (Producer:
  'LLVM21.1.6' Reader: 'LLVM 16.0.0')'` linking anything compiled with `-flto`.
- **Cause:** `ld64 951.9` loads `/var/jb/usr/lib/libLTO.dylib`, which belongs to stock
  Procursus `llvm-dev` 16 (link to `llvm-16/lib/libLTO.dylib`). Our LLVM 21 packages ship no
  libLTO.
- **Workaround:** no `-flto` (civetweb's C++ wrapper turns it on by default:
  `-DCIVETWEB_CXX_ENABLE_LTO=OFF`).
- **Real cause:** LLVM 21's libLTO *is* packaged (`/var/jb/usr/lib/swift-6.4.3/lib/libLTO.dylib`),
  but clang never passes `-lto_library` for it. clang adds linker flags by the linker version
  it was built for (`HOST_LINK_VERSION`: `-lto_library` from 133, `-platform_version` from
  520), and on the Linux build host CMake ran the host's GNU ld to find it and stored `2.47`.
  So the link line also had the old `-iphoneos_version_min`.
- **Fix:** patch `ports/swift-toolchain/patches/0007` lets the recipe name the iPad's ld64
  (`CLANG_TARGET_LINK_VERSION=951.9`). Installed `21.1.6+ios4` 2026-12-03: the link line has
  `-lto_library` and `-platform_version`, and a two-file `-flto` program links and runs.

### T5. CMake takes the processor to be `iPad13,16` (fixed)
- **Seen:** `CMAKE_HOST_SYSTEM_PROCESSOR` and `CMAKE_SYSTEM_PROCESSOR` are `iPad13,16` in every
  CMake project. ROOT then printed "Found an x86_64 system" and refused Ninja ("does not
  support iPad13,16").
- **Cause:** on Darwin CMake runs `uname -m`, which on iOS prints the model (`hw.machine`), not
  the architecture.
- **Workaround:** CMake's own `CMAKE_APPLE_SILICON_PROCESSOR=arm64`, honoured after
  `sysctl -q hw.optional.arm64` prints 1 (`sysctl` from `system-cmds`, in `/var/jb/usr/sbin`).
- **Fix:** `ports/cmake/patches/0002`: a device model (`iPad13,16`, `iPhone...`) is taken as
  `arm64`. Installed `cmake 4.5.1+ios2` 2026-12-03: without `CMAKE_APPLE_SILICON_PROCESSOR`,
  both processors are `arm64`.

### T6. `configure` runs `/bin/sh`, which doesn't exist (fixed)
- **Seen:** GSL's configure: `cannot run /bin/sh .../config.sub`.
- **Cause:** every autoconf-generated `configure` contains `SHELL=${CONFIG_SHELL-/bin/sh}` and
  `ac_config_sub="$SHELL config.sub"` (autoconf's `m4sugar/m4sh.m4`, line 269 on the iPad).
  The user's `$SHELL` is overwritten on purpose. `configure` itself starts fine because
  libiosexec rewrites its `#! /bin/sh` line to `/var/jb/bin/sh`, but a program executed by its
  path is not rewritten.
- **Workaround:** `CONFIG_SHELL=/var/jb/bin/sh`.
- **Fixed (owner's choice, 2026-12-03):** `xios-desktop-defaults 1.1.19` sets `CONFIG_SHELL=/var/jb/bin/sh` in `profile.d/xios.sh`, which `/var/jb/etc/profile` and `zprofile` load; checked in zsh and bash login shells. Not covered: shells that read no profile (a plain `ssh host cmd` with zsh reads only `zshenv`).
- **Other options considered:** (a) libiosexec maps exec of `/bin/sh` (and its other shebang paths) as it
  maps `#!` lines: fixes every program, not just configure; (b) `CONFIG_SHELL` in the system
  profile. Patching autoconf only helps projects that regenerate `configure` with
  `autoreconf`: release tarballs (GSL's says "Generated by GNU Autoconf 2.71") ship their own.

### T7. `config.guess` says 32-bit ARM (open)
- **Seen:** `arm-apple-darwin22.6.0`.
- **Cause:** `uname -p` prints `arm` on iOS; `config.guess` maps that to 32-bit ARM.
- **Workaround:** `--build=aarch64-apple-darwin22`.
- **Fix:** same place as T6 (system environment, e.g. a `CONFIG_SITE` file setting
  `build_alias`), or Procursus's `uname`. Newer `config.guess` versions may handle it: not
  checked.

### T8. Development tools aren't installed with the compiler (note)
- **Seen:** no `pkg-config`, autoconf, automake, libtool, m4, meson or `patch`; runtime
  libraries without their headers (`libX11.6.dylib` but no `X11/Xlib.h`).
- **Fix:** installed with apt (owner's rule: what is packaged comes from apt). Possibly a
  meta-package for "build on the iPad"; owner's call.

### T9. lldb's prompt: Tab inserts a tab, cursor in the wrong column (fixed)

- **Symptom:** in `lldb` (fish or zsh alike), Tab put a literal tab in the line instead of
  completing, and after it the cursor was drawn in the wrong column.
- **Cause:** `swift-toolchain` built lldb with `LLDB_ENABLE_LIBEDIT=OFF`, so lldb read lines
  with `fgets` and left editing to the terminal's cooked mode. The SDK has a system
  `libedit.tbd` but no `histedit.h`.
- **Fix (`21.1.6+ios5`, 2026-12-13):** lldb links Procursus's libedit (built here from the stock
  `libedit.mk`, same version as the iPad's `libedit0`); `histedit.h` goes into the recipe's
  private `deps-include`. `liblldb-21` depends on `libedit0`. Rebuilt incrementally: reconfigured
  the existing build tree, `ninja` relinked only lldb, `ninja install-{liblldb,lldb,lldb-server,
  lldb-dap,lldb-argdumper,lldb-mcp}` into the stage, then `swift-toolchain-package`.
- **Tested** on the iPad through a pty: `breakpo`+Tab completes to `breakpoint `, cursor movement
  inserts in the right place. A pty with a 0x0 window size still gets the old `fgets` prompt
  (lldb requires a nonzero width to call it a real terminal), which a real terminal never has.
- **`gui` (`21.1.6+ios6`, 2026-12-13):** `LLDB_ENABLE_CURSES=ON` against Procursus's ncursesw and
  panelw (headers: `curses.h`, `panel.h` and `include/ncursesw/` in `deps-include`); `liblldb-21`
  depends on `libncursesw6`, which ships `libpanelw`. Same incremental rebuild (727 steps, lldb
  only). Tested through a 120x40 pty: `gui` on a target draws the menu bar and the Sources,
  Threads and Variables panes. Not tried in a desktop terminal app yet.

### T10. C++17 parallel algorithms (`std::execution`) look missing (note)

- **Symptom:** `std::sort(std::execution::par, ...)` fails with "no member named 'par' in
  namespace 'std::execution'", on the iPad and with the host cross compiler.
- **Cause:** nothing is missing. The SDK's libc++ has the parallel algorithms with Apple's
  libdispatch backend (`__config_site`: `_LIBCPP_PSTL_BACKEND_LIBDISPATCH`), but libc++ still
  calls them experimental: `<execution>` declares the policies only with
  `-fexperimental-library`, which also links the SDK's `libc++experimental.a`, where the backend's
  two compiled functions (`__dispatch_apply`, `__partition_chunks`) live. iOS's own libc++.1 does
  not export them.
- **Measured (2026-12-13, probe `probes-ios-platform/cxx17-parallel-algorithms.cpp`):** with the
  flag it builds for iOS 16.0 (three ld warnings: `libc++experimental.a` objects "built for newer
  iOS version (27.2)"; the backend only calls `dispatch_apply`) and runs on the iPad, built here and
  with clang++-21 on the iPad: 50 M doubles, sort 2818 -> 1278 ms, reduce 47 -> 17 ms, transform
  225 -> 68 ms (`par_unseq`), 8 threads, results equal to `seq`.
- **Use:** clang++-21 passes `-fexperimental-library` by default since LLVM 21.1.6+ios8
  (`-fno-experimental-library` turns it off from +ios9), with Xios's shared
  `libc++experimental1` (T14); elsewhere add the flag. oneTBB is not involved: libc++'s
  backends are serial, std::thread and libdispatch; TBB is libstdc++'s.
- **Everything else the flag enables (2026-12-13, `probes-ios-platform/cxx-experimental-*`,
  results in `cxx-experimental-results-2026-12-13.txt`):** `std::osyncstream` works (8 threads, no
  garbled lines), `std::optional` as a range works, the hardening "observe" semantic works (logs
  the failed assertion and continues). Time zones (`current_zone`, `tzdb`, `zoned_time`) are absent
  on every iOS: the headers hide them below iOS 18.4, and Apple's libc++ exports none of their
  symbols even in the 27.2 SDK. `libc++experimental.a` needs only `dispatch_apply_f` and a few
  libc/libc++abi symbols, all on iOS 16.

### T11. SwiftPM on the iPad (swiftpm-6.4.3, 2026-12-13)

- **Works (6.4.3+ios2, iPad, mobile):** `swift package init --type executable`, `swift build`
  (2.1 s), `swift run` ("Hello, world!").
- **Fixed on the way** (`x11/ports/swiftpm/patches/`): process spawning compiled out on iOS in
  SwiftPM's AsyncProcess, swift-build's build server and package collections (0003); llbuild
  without posix_spawn on iOS, "process spawning is unavailable" (0006); Swift Build as the
  default build system, "Unknown toolchain layout for host operating system: unknown" (0007: the
  native build system is the default on iOS); XMLDocument (0005); swift-syntax reconfigure (0004).
- **dsymutil:** debug links run `dsymutil` (swift-driver, any `-g` link on Darwin, `swiftc -g` as
  well): "unableToFind(tool: "dsymutil")" without llvm-21. To do in the toolchain split: ship
  `T/bin/dsymutil` in swift-6.4.3 rather than llvm-21.
- **Dependencies:** git fetches them, but cloning the cached repository into `.build/checkouts`
  failed: Procursus's git runs `git-upload-pack` through SHELL_PATH `/bin/sh` ("cannot run
  git-upload-pack ... No such file or directory"). Fixed in our git 2.39.1+ios1
  (`recipes/git.mk`, `ports/git/patches/0001`; per-package fix, no libiosexec change; also
  `-std=gnu17` for clang 23 and kernel.org's prebuilt man pages, no asciidoc here). Verified
  2026-12-13: local `git clone` works; a package depending on swift-argument-parser 1.8.2
  resolves, `swift run Dep --name iPad --loud` prints "HELLO, IPAD!", and
  `swift build -c release --product Dep` builds a 2.1 MB binary that runs.
- **Package plugins written for macOS/Linux don't compile:** plugins build for the host (iOS),
  and swift-argument-parser's `GenerateManual` uses `Foundation.Process`, which Apple's Foundation
  has only on macOS ("cannot infer contextual base in reference to member 'exit'"). So plain
  `swift build` (all targets) fails for that package; `--product <name>` works. Not fixable in
  SwiftPM; such plugins need iOS-aware code.
- **Open:** `swift test`: no `Testing` (swift-testing) or `XCTest` module on the iPad; Apple ships
  both only in Xcode's platform Developer directory. Needs a swift-testing (and
  swift-corelibs-xctest?) port. Macros in packages: untested.

### T12. Full toolchain rebuild: LLVM 21.1.6+ios7, Swift 6.4.3+ios6 (2026-12-13)

Owner's list (Python in lldb, libxml2, libedit, man pages, wasm, SourceKit, SwiftPM), installed
on the iPad and tested as mobile:
- **lldb Python:** `script` runs Python 3.14.10 with the `lldb` module (liblldb-21 ships
  `lib/python3.14/site-packages/lldb`).
- **Man pages:** `man clang-21`, `lldb-21`, `swift-6.4.3`, `dsymutil-21`, `llvm-nm-21`, ... (each
  in its program's package; `packages.txt`).
- **Default entitlements:** a clang-21 program carries exactly the four short keys;
  `XIOS_SIGN_FULL=1` gives the full 193-key set.
- **dsymutil:** now in swift-6.4.3 (Replaces/Breaks llvm-21 << +ios7); `swiftc-6.4.3 -g` makes a
  `.dSYM`.
- **WebAssembly:** `clang-21 --target=wasm32-wasip1` (C) and `clang++-21 ... -fno-exceptions` (C++)
  build with wasi-libc 31+ios2 and libc++-21-dev-wasm32 21.1.6+ios2; both run under Node's WASI
  ("hello wasm", 55). Two fixes on the way: the config file must be named after the normalized
  triple (`wasm32-unknown-wasip1.cfg`), and clang's wasm driver needs an `include/c++/v1` to find
  the per-target libc++ headers.
- **SourceKit:** in-process only (`sourcekitdInProc.framework`); the XPC service is off
  (`HAVE_XPC_H=OFF`: `xpc_main` is unavailable on iOS, the first full rebuild failed there).
- **Missing-SDK warning:** not shown on this iPad because the wrapper finds the SDK at the fixed
  candidate `/var/jb/var/mobile/theos/sdks`; the warning itself was tested with a test build.
- **`sourcekitd-repl`** (swift-6.4.3, in `/var/jb/usr/lib/swift-6.4.3/bin` only): fixed in
  6.4.3+ios7. It links `@rpath/libedit.0.dylib` but its only run path was
  `@executable_path/../lib`; step 3 now adds `$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib`. Tested: a
  `cursorinfo` request on `print` returns the declaration and its documentation.

### T13. sourcekit-lsp on the iPad (sourcekit-lsp-6.4.3 6.4.3+ios2, 2026-12-13)

- **Works** (iPad, mobile, `Hello` SwiftPM package, LSP over stdio from a Python client):
  `initialize` 0.1 s; hover on `print` gives its declaration and documentation as Markdown
  (0.4 s); go to definition opens the generated `Swift` interface; completion 200 items (0.1 s);
  clean shutdown. Editors run `sourcekit-lsp` (update-alternatives -> `sourcekit-lsp-6.4.3`, the
  toolchain wrapper, so SDKROOT is set).
- **Recipe:** `recipes/sourcekit-lsp.mk`, on SwiftPM's build tree (its libraries are
  swiftpm-6.4.3's); builds swift-lmdb and indexstore-db; libraries in `lib/swiftpm`, the SourceKit
  plugins in the toolchain's `lib/`. The swift-syntax modules need `-I` each (CMAKE_Swift_FLAGS).
- **Patches** (`x11/ports/sourcekit-lsp/patches/`): 0001 find `sourcekitdInProc.framework`; 0002
  indexstore-db without FSEvents on iOS (no watcher, as on Linux: unit files written by other
  processes are not picked up while it runs); 0003 `XiosProcess`, Foundation.Process on
  posix_spawn, and `JSONRPCConnection.start` for iOS (clangd, external build servers); 0004 doc
  comments to Markdown on XMLParser (no XMLDocument on iOS); 0005 home directory
  (`NSHomeDirectory()`) and no OSLog scraper in `sourcekit-lsp diagnose` on iOS.
- **Untested:** C/C++ through clangd (clangd-21 is a Recommends, not installed on this iPad),
  background indexing of a larger package, the SourceKit plugins.

### T14. libc++experimental and time zones (libc++experimental1 22.1.6+ios3, tzdata 2026f+ios1, 2026-12-13)

- **What:** `libc++experimental1`, libc++'s experimental library from LLVM 22.1.6 (the SDK
  headers' version; their tzdb and PSTL headers are identical) as a shared, dead-strippable dylib
  for iOS 16.0: the PSTL libdispatch backend, the hardening failure logger and the C++20 time zone
  database. `libc++experimental-dev` has the `libc++experimental.dylib` link that
  `-fexperimental-library` (`-lc++experimental`) finds before the SDK's archive. `tzdata`: IANA
  2026f as `tzdata.zi` and `leap-seconds.list` in `/var/jb/usr/share/zoneinfo`.
- **Port** (`x11/ports/libcxx-experimental/patches/0001`): `tzdb.cpp` had a database path for
  Linux only. Now: the newer of `/usr/share/zoneinfo/tzdata.zi` (iOS's time zone update) and the
  tzdata package's (by their version line; the system's on a tie), the current zone from
  `/var/db/timezone/localtime`, leap seconds from zic's `leapseconds` when there is no
  `leap-seconds.list`. Roothide finds the package's copy with `jbroot()`.
- **Why a tzdata package after all:** iOS's time zone updates ship `tzdata.zi`, but the OS
  image's copy (`/usr/share/zoneinfo.default`, 2022a on iOS 16.6) has none, so a device that never
  got an update (OTA blocked, for instance) would have no database.
- **SDK:** ios-sdk patch 0004 (`_LIBCPP_HAS_TIME_ZONE_DATABASE 1`, TZDB availability
  unconditional); `make-swift-sdk.sh` stamp `.xios-patched-5`. Applied to the host SDKs
  (`~/.cache/xios-swift-dl`, `~/xios-toolchains/swift-6.4.3/sdk`) and to the iPad's
  (`theos/sdks/iPhoneOS27.2.sdk`, the two files and the stamp copied as in port review O9). The
  libc++ 23 headers of `cxx-modern-libcxx.mk` get the same two changes
  (`setup-webkit-libcxx.sh`).
- **Verified on the iPad** (iOS 16.6, mobile, built with clang++-21 on the iPad,
  `probes-ios-platform/cxx-tzdb-full.cpp`): 345 zones, 253 links, 27 leap seconds (1972-07-01 to
  2017-01-01), current zone Europe/Rome, New York EDT/EST and Rome CEST conversions, the
  `US/Eastern` link, `utc_clock` leap seconds, the missing-zone error, `nonexistent_local_time`
  for 2026-03-29 02:30 in Rome. Database selection: package copy newer, older and absent (with a
  test prefix). Parallel algorithms through the dylib: 8 threads, results equal to `seq`. A
  program linked with `-fexperimental-library` that uses none of it has no load command for it.
- **Toolchain:** clang++ passes `-fexperimental-library` by default (swift-toolchain patch 0011,
  in the command wrapper; not for other targets or system roots); clang-21 depends on
  `libc++experimental-dev`. LLVM 21.1.6+ios8 / Swift 6.4.3+ios7, which also fixes
  `sourcekitd-repl`'s run path (T12). clang has no `-fno-experimental-library`: it accepts the
  flag and ignores it with an "unused argument" warning, so in +ios8 it did not turn the default
  off. From LLVM 21.1.6+ios9 the wrapper reads it: when it is the last of the two flags the
  default is left out and the flag is not passed on.
- **Verified on the iPad (LLVM 21.1.6+ios9):** plain `clang++-21 -std=c++23` builds and runs
  `cxx-tzdb-full.cpp` (linked to `@rpath/libc++experimental.1.dylib`); with
  `-fno-experimental-library` it fails (`unknown type name 'tzdb'`); `-fno-... -f...` builds
  again; a hello world built with the default does not load the dylib; `std::execution::par`
  works without flags; `--target=wasm32-wasip1` does not get the flag.

## Packages and repo

### P1. `libx11-dev` couldn't be installed (fixed)
- **Seen:** `trying to overwrite '/var/jb/usr/include/X11/extensions/XKBgeom.h', which is also
  in package x11proto-dev 2024.1+ios1`; dpkg then left 48 packages unconfigured.
- **Cause:** `--enable-legacy` makes xorgproto install kbproto's old `XKBgeom.h`, which libX11
  1.8 ships itself.
- **Fix:** `x11proto-dev 2024.1+ios2` leaves it out (`recipes/xorgproto.mk`). Installed.

### P2. The LAN repo hadn't indexed a built package (open, known)
- **Seen:** apt offered `libfreetype-dev 2.14.3+ios2` and would have downgraded the installed
  `libfreetype6 2.15.0+ios1`, though the 2.15.0 debs were in `build_dist`.
- **Cause:** the R22 bug: `bin/serve-lan-repo.py` misses a deb written in the same second as its
  index rebuild. `touch` on the debs fixed it.

### P3. Stock `llvm-dev` 16 headers shadow any other LLVM (open)
- **Seen:** ROOT's Cling failed at step 2,832: `Specifiers.h: unknown type name
  'LLVM_PREFERRED_TYPE'` (a macro of newer LLVM).
- **Cause:** Procursus's `llvm-dev 16.0.0~5.9.2` links `/var/jb/usr/include/llvm` and `llvm-c` to
  LLVM 16's headers. Every dependency found in `/var/jb/usr/include` (45 cache entries in ROOT:
  OpenSSL, zstd, X11, ...) adds `-I/var/jb/usr/include`, which comes before ROOT's own LLVM
  (`-isystem`), so `#include "llvm/..."` gets LLVM 16. Any project bundling LLVM hits it.
  `llvm-dev` can't be removed: `ld64` and `odcctools` depend on it (for `libLTO.dylib`), and
  apt would remove 20 packages, the toolchain among them.
- **Workaround:** `~/root/sysinc` is `/var/jb/usr/include` as symlinks without `llvm` and
  `llvm-c`; `CMAKE_INCLUDE_PATH` points there and `PKG_CONFIG_SYSTEM_INCLUDE_PATH` drops
  `-I/var/jb/usr/include` from pkg-config. Cost: ROOT recompiled from the start.
- **Fix options:** our own `llvm-dev` that ships `libLTO.dylib` only (pointing at LLVM 21's; it
  would also make ld64 find the right libLTO without clang's help, T4) and no headers in
  `/usr/include`; LLVM 21's headers stay under the toolchain's prefix. Owner's call.

## Upstream (not ours)

- **VDT 0.4.6:** `cmake_minimum_required` below 3.5, rejected by CMake 4
  (`-DCMAKE_POLICY_VERSION_MINIMUM=3.5`, now passed to every CMake step); its
  `exec_program()` generator step doesn't run (ran `signatures_generator.py` by hand); `-msse`
  by default (`-DSSE=OFF`; its NEON switch is `-mfpu=neon`, 32-bit only).
- **civetweb 1.16:** the same CMake minimum; its SSL API options default to 1.1, so asking for
  3.0 fails until 1.1 is turned off. ROOT needs 1.16 plus three upstream PRs (`X_DOM_SOCKET`):
  ROOT's `builtin_civetweb` instead.
- **ROOT:** `cmake/modules/SetUpMacOS.cmake` treats any Darwin as macOS (Cocoa default, `-m64`);
  its Ninja check fails through T5. Packaged versions TIFF and GLU were missing at first
  (installed with apt).

## Notes (warnings seen, no action)

- GSL: "-undefined dynamic_lookup is deprecated on iOS" (libtool's Darwin link flags).
- oneTBB: "cannot export hidden symbol `typeinfo for tbb::detail::r1::unsafe_wait`".
- Over SSH as root, `PATH` lacks `/var/jb/usr/sbin`, so `sysctl` looked missing; it isn't.

## Questions for the owner (2026-12-13, swift-toolchain 21.1.6+ios7 / 6.4.3+ios6 work)

Open questions about the same toolchain, still in `PORT_REVIEW.md`: 66 (package the iPad's SDK),
67 (entitlements for programs linked on the iPad), 68 (make's `$(SHELL)`).

1. **Swift for WebAssembly beyond Embedded Swift.** With the WebAssembly backend in, clang and
   lld (`wasm-ld`) can target wasm, and Embedded Swift for `wasm32-unknown-none-wasm` already ships
   in `swift-6.4.3-embedded`. C and C++ programs for WASI also need a sysroot: wasi-libc and
   compiler-rt's wasm builtins (both small, built here with our clang). Full Swift for WASI
   (standard library and Foundation) needs a Swift SDK for wasm: (a) build it here from source (a
   project of its own, like the toolchain); (b) use swift.org's prebuilt Swift SDK for WASI (wasm
   archives, no Mach-O; needs your OK under the binary rules); (c) not now. Recommended: build the
   WASI sysroot now, and (c) for the Swift SDK until there is a use for it.
   **Answered (owner, 2026-12-13): the WASI sysroot only, for now.**
2. **Documentation scope.** The rebuild makes man pages (clang, lldb, llvm tools, dsymutil, swift),
   linked as `man clang-21`, `man lldb-21`, `man swift-6.4.3`. HTML manuals (LLVM, clang, lldb,
   Swift's design notes, several hundred MB) are left out. Recommended: man pages only.
   **Answered (owner, 2026-12-13): man pages only.**
3. **(PORT_REVIEW 67) Which entitlements to drop from programs linked on the iPad.** Today the ld
   wrapper signs every user program with Procursus's `general.xml` (193 keys). Proposed default:
   - **Keep:** `platform-application`, `com.apple.private.security.no-container`,
     `com.apple.private.skip-library-validation`, and `get-task-allow` (today only with
     `XIOS_SIGN_DEBUG=1`; on by default it lets lldb debug what you build). Whether the first three
     are needed is **unverified**: each stays only if the test below fails without it.
   - **Remove:** the 104 `com.apple.private.security.storage.*` and about 60
     `com.apple.rootless.storage.*` keys (direct access to other apps' and system daemons' data:
     Siri, Screen Time, Face ID, mobile assets...), `com.apple.rootless.install` and
     `.install.heritable` (writing to the system volume), `com.apple.rootless.critical`, the six
     `com.apple.rootless.volume.*` (Preboot, Recovery, Update, VM...), `rootless.datavault.metadata`,
     `rootless.restricted-block-devices`, `private.security.disk-device-access` (raw disks),
     `storage-exempt.heritable`, `MobileContainerManager.allowed` and `container-manager`.
   - **Test on the iPad before switching:** C, C++, Swift (Foundation), Rust and Go programs that
     read and write in `~` and `/var/jb`, load a dylib built on the iPad, fork and spawn, open a
     socket, and are launched and attached to by lldb; as root and as mobile.
   - **Opt-in:** `XIOS_SIGN_ENTITLEMENTS=<plist>` signs with a given file, `XIOS_SIGN_FULL=1` with
     `general.xml` as today.
   Recommended: this set; it's a repack of the toolchain (the wrapper), no rebuild.
   **Answered (owner, 2026-12-13): yes.** Done as swift-toolchain patch 0010 (in 21.1.6+ios7).
   Measured first on the iPad: a C program signed with no entitlements at all, with the four keys,
   with three (no platform-application) and with general.xml behaved the same as root and as
   mobile (files in ~ and /var/jb, dlopen of a dylib built on the iPad, fork, posix_spawn, TCP to
   localhost, getaddrinfo, listing /var/mobile/Library/Preferences, lldb launch); a Swift
   Foundation program ran with none and with the four; lldb attached to a running mobile program
   that had none (debugserver may attach to anything on the jailbreak). So under Dopamine none of
   the four was needed by these tests; they are kept as the agreed margin. Rust and Go programs
   were not tested separately: they link through the same clang-21 ld.
4. **(PORT_REVIEW 68) make and `$(SHELL)`, the context.** A rootless jailbreak has no `/bin/sh`.
   GNU make runs every recipe line that needs a shell through `/bin/sh`, and CMake's Makefiles (and
   many hand-written ones) say `SHELL = /bin/sh`; that is the breakage make patch 0001 fixed: make
   now runs those lines with `/var/jb/bin/sh`. What is left: inside a recipe, the text `$(SHELL)`
   still expands to `/bin/sh`, so a line like `$(SHELL) ./script.sh` or `@$(SHELL) -c "..."` is
   run by the right shell but then asks it to start `/bin/sh` by path, which fails ("not found",
   Error 127). Hit only by Makefiles that set `SHELL = /bin/sh` and call `$(SHELL)` themselves;
   autotools Makefiles get the prefix shell from configure, CMake's don't call it. Options: (a) make
   stores `/var/jb/bin/sh` in the variable when a Makefile assigns exactly `/bin/sh` (small; the
   only visible change is what `$(SHELL)` prints); (b) make starting `/bin/sh` by path work for
   every program, in libiosexec (broader; what libiosexec does with a direct `/bin/sh` today is
   **unverified**). Recommended: (a) now as make +ios2, and look at (b) on its own.
   **Owner (2026-12-13):** (a) must stay right for rootful and rootless; (b) may be the right fix,
   since much software is already patched to use libiosexec, which has a build per jailbreak type.
   - (a) already is: the recipe passes `MAKE_DEFAULT_SHELL=$(MEMO_PREFIX)/bin/sh`, so on rootful
     it is `/bin/sh` and the rewrite does nothing.
   - (b), measured on the iPad (libiosexec 1.3.1, a program linked with `-liosexec`):
     `system()` works; `popen()` fails (status 127: libSystem's popen starts `/bin/sh` itself, and
     libiosexec has no popen); `execv("/bin/sh", ...)` fails with ENOENT, because libiosexec retries
     only on EPERM/ENOEXEC (its `#!` handling), never with the prefix for a missing file.
   - Proposed (b): in libiosexec's prefixed (rootless) build only, (1) when an exec or spawn of an
     absolute path outside the prefix fails with ENOENT and `<prefix><path>` exists, run that
     instead, as it already does for `#!` interpreters; (2) add `ie_popen` (and the header macro), so
     popen finds the shell. That covers make's `$(SHELL)`, popen in every program using libiosexec,
     and scripts or tools that run `/bin/sh` or `/usr/bin/env` by path; rootful builds are
     unchanged. It means our own build of `libiosexec1` replacing Procursus's, the library nearly
     every package links, so it gets its own test pass (shells, apt and dpkg scripts, make, a KDE
     session) before it ships. If (b) works, make's patch keeps only its default-shell part.
   **Answered (owner, 2026-12-13): (a); libiosexec is not modified, and the patch must suit
   rootful, rootless and roothide.** Done as make 4.4.1+ios2: patch 0001 redone so that a
   Makefile's `SHELL = /bin/sh` is stored as the jailbreak's shell (variable.c), as make already
   does on MS-DOS and Windows. The shell is `$(MEMO_PREFIX)/bin/sh` from the recipe (rootless), or
   `jbroot("/bin/sh")` at start-up when the recipe sees a roothide target
   (`MAKE_DEFAULT_SHELL_JBROOT`, `-lroothide`; this tree has no roothide target, so that path is
   neither built nor tested); rootful keeps `/bin/sh`. Tested on the iPad as mobile: `$(SHELL)`
   prints `/var/jb/bin/sh`, `@$(SHELL) -c "... | cat"` works, a CMake project (Unix Makefiles)
   builds and runs. Left: `SHELL = $(SH)` (set through another variable) still prints `/bin/sh`;
   its recipe lines run with the right shell, but a recipe calling `$(SHELL)` itself would fail.
5. **C++17 parallel algorithms by default?** They work with `-fexperimental-library` (T10), and
   so does everything else the flag enables on iOS 16 except time zones, which the headers keep
   hidden (no harm). (a) The clang++ wrapper adds the flag to every C++ compile and link, so
   `<execution>` and `<syncstream>` work as on Linux; the cost is three "built for newer iOS
   (27.2)" ld warnings on every C++ link, which could confuse configure scripts that look at
   linker output, and the flag is unused (a warning) on plain compiles of C files through
   clang++. (b) Leave it opt-in, documented.
   Cleaner than hiding the warnings: build `libc++experimental.a` here for iOS 16.0 from libc++'s
   own sources (`src/pstl/libdispatch.cpp`, `src/experimental/{keep,log_hardening_failure}.cpp`;
   three small files; LLVM 21 source vs the SDK's libc++ 22.1.6 headers, to be checked) and put it
   in the SDK (a `make-swift-sdk.sh` step and commit, so it travels with the SDK repository).
   Restamping Apple's objects with vtool fails ("not enough space to hold load commands").
   Optional on top: **time zones**, from the same sources (`tzdb.cpp`, `time_zone.cpp`,
   `tzdb_list.cpp`), plus an ios-sdk header patch moving TZDB's availability to iOS 16 and a
   `tzdata` package with IANA's `tzdata.zi` (iOS has only compiled zoneinfo files; libc++'s
   `__libcpp_tzdb_directory()` is weak, so it can point at `/var/jb/usr/share/zoneinfo`).
   Recommended: (a) with the rebuilt library; time zones as a separate step.
   **Owner (2026-12-13): look at what the flag enables and what exists on the iPad first** (done
   above).
   **Answered (owner, 2026-12-13): go ahead, after the toolchain and SwiftPM builds**, as a
   *shared* library: `libc++experimental` built from LLVM 22.1.6's libc++ sources (the SDK headers'
   version) for iOS 16.0, with a versioned install name, in /var/jb/usr/lib (its own package):
   parallel-algorithms backend, hardening logger and the time zone database, patched to read the
   local zone from `/var/db/timezone/localtime`; a `tzdata` package with IANA's `tzdata.zi` in
   /var/jb/usr/share/zoneinfo; an ios-sdk patch for `_LIBCPP_HAS_TIME_ZONE_DATABASE 1` and TZDB
   availability from iOS 16; then the clang++ wrapper passes `-fexperimental-library` by default.
   noctalia patch 0003 can go once it works.
   **Done (2026-12-13), T14.** Changed from the plan: the tzdata package is a fallback, as iOS's
   time zone updates ship `tzdata.zi` too (the newer copy is read); the library is
   dead-strippable, so the default flag adds no dependency to programs that use none of it.
6. **Wiki facts.** Add to `c-and-cxx-libraries.md`, each with its probe: (i) C++17 parallel
   algorithms, `std::osyncstream`, `optional` as a range and the hardening observe semantic work on
   iOS 16 with `-fexperimental-library` (libdispatch backend; the SDK's `libc++experimental.a`);
   (ii) `std::chrono` time zones are absent on every iOS (no tzdb symbols in Apple's libc++, headers
   gate them at 18.4). Recommended: yes.
   **Answered (owner, 2026-12-13): yes.** Added to `ios-wiki/c-and-cxx-libraries.md` and the symptom
   index. Corrected while writing it: the 18.4 annotation never applies; `__config_site` sets
   `_LIBCPP_HAS_TIME_ZONE_DATABASE 0`, which hides time zones for every target.
