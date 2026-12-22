# Fix Strategies

Accepted fixes for problems that recur when porting software to rootless iOS: symptom, root
cause, strategy. Moved out of `AGENT_GUIDE.md` (where they were section 8) on 2026-12-01; the
numbers are unchanged, so a reference like "guide 8.45" in a recipe, patch or doc means entry
8.45 here.

- Add an entry only after the owner has approved the strategy, with the next free number and
  the same three headings.
- Facts about iOS itself (what an API does, what the kernel allows, what the SDK gets wrong,
  how upstream build systems treat an iOS target) belong in the iOS reference wiki,
  `x11/docs/ios-wiki/`. An entry's **Root Cause** names the fact in a sentence and links the
  wiki page; it doesn't restate the measurement. (The existing entries were converted on
  2026-12-01.)
- Merged entries keep no stub: 8.35 and 8.55 were folded into 8.26 (2026-12-02).

### 8.1 Proxy-Libintl & Gettext Symbol Bridge (`libgtkintl`)
- **Symptoms**: Link failure with `Undefined symbols for architecture arm64: _g_libintl_bindtextdomain`, `_g_libintl_gettext`, `_g_libintl_dgettext`, etc.
- **Root Cause**: GLib built on iOS bundles proxy-libintl, redirecting gettext functions to `g_libintl_*`. Upstream GNU gettext (`libintl8`) only provides un-prefixed `libintl_*`.
- **Strategy**:
  1. Have the recipe depend on `libgtkintl` (`makefiles/libgtkintl.mk`).
  2. `libgtkintl.dylib` wraps GNU gettext's `libintl.8.dylib`, provides `g_libintl_*`, and re-exports `libintl.8`.
  3. Relink consumer Mach-Os onto `@rpath/libgtkintl.dylib` in the recipe install step:
     ```makefile
     for f in $$(find $(BUILD_STAGE)/<pkg>/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
             $(BUILD_STAGE)/<pkg>/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin -type f 2>/dev/null); do \
         $(I_N_T) -change @rpath/libintl.dylib @rpath/libgtkintl.dylib $$f 2>/dev/null || true; \
     done
     ```
  4. Ensure `libgnome-desktop-4-2.control` or consumer package control files include `libgtkintl` in `Depends:`.

### 8.2 Meson Host Codegen Bypass (`gdbus-codegen`)
- **Symptoms**: Cross-compilation failure with `error: call to undeclared function 'g_variant_builder_init_static'` in Meson-generated DBus code.
- **Root Cause**: Meson queries host `cross-pkg-config --variable=gdbus_codegen gio-2.0`, resolving host `/usr/bin/gdbus-codegen` (GLib 2.84), which ignores `PATH` and produces code incompatible with target GLib 2.78 headers.
- **Strategy**:
  Explicitly specify `gdbus-codegen` in the recipe's generated `cross.txt` under `[binaries]`:
  ```ini
  [binaries]
  c = '$(CC)'
  cpp = '$(CXX)'
  pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'
  gdbus-codegen = '$(BUILD_TOOLS)/gdbus-codegen'
  ```

### 8.3 Darwin Extended Locale API (`xlocale.h`)
- **Symptoms**: `error: unknown type name 'locale_t'`, `error: call to undeclared function 'newlocale'` or `'freelocale'`.
- **Root Cause**: The 16.x SDK declares the extended locale API only in `<xlocale.h>`, not `<locale.h>` (the 27.2 SDK's `<locale.h>` has it; the functions exist on the device; fact: `x11/docs/ios-wiki/c-and-cxx-libraries.md`).
- **Strategy**:
  Add a Darwin-specific patch or header guard to include `<xlocale.h>`:
  ```c
  #if defined(__APPLE__) && defined(__MACH__)
  #  include <xlocale.h>
  #endif
  ```

### 8.4 Double-Application of Port Patches on Symlinks
- **Symptoms**: `Reversed (or previously applied) patch detected! Skipping patch.` during `DO_PATCH`.
- **Root Cause**: A directory within a source tarball is a symlink pointing to another directory in the tree (e.g. `subprojects/extensions-app/subprojects/shew -> ../../shew`). If a patch contains diff hunks for both the symlinked path and the canonical path, the second hunk fails because the underlying file was already modified.
- **Strategy**:
  Inspect the patch and remove the redundant hunk targeting the symlinked path, keeping only the canonical real file path.

### 8.5 Port Series Pruning of Upstream Procursus Patches
- **Symptoms**: Obsolete or duplicate Procursus patches fail to apply after an upstream package version bump.
- **Root Cause**: Procursus's `DO_PATCH` executes `for PATCHFILE in *; do`, blindly attempting to apply every file left in `build_patch/<pkg>/`.
- **Strategy**:
  Use `sync-procursus.py --only <pkg>` (or full sync), which automatically prunes any patch file in `build_patch/<pkg>/` that is not explicitly registered in `x11/ports/<pkg>/patches/series`. Pruning only happens when the port has a `series` file. If you delete a port or its `series`, its old patches stay in `build_patch/<pkg>/` and `DO_PATCH` keeps applying them, so remove those files too. A renumbered patch needs the same check.

### 8.6 Rust Linker Flags in Cargo RUSTFLAGS
- **Symptoms**: `error: failed to run rustc to learn about target-specific information`, `error: multiple input filenames provided (first two filenames are '-' and '<path>')`.
- **Root Cause**: Cargo splits `RUSTFLAGS` on whitespace. Passing `-Clink-args=-isysroot <path>` causes Cargo to treat `<path>` as a bare positional input file instead of an argument to `-Clink-args`.
- **Strategy**:
  Always use repeated singular `-Clink-arg=` flags in `RUSTFLAGS`:
  ```bash
  export RUSTFLAGS="-Clink-arg=-isysroot -Clink-arg=@TARGET_SYSROOT@"
  ```

### 8.7 Meson Build Directory Collisions with Source Folders
- **Problem**: Some projects (such as GJS) include an in-tree `build/` directory containing helper scripts (e.g. `build/symlink-gjs.py`). Having a recipe do `rm -rf build && mkdir -p build` clobbers the project's own source files, leading to `ERROR: Program 'build/symlink-gjs.py' not found or not executable`.
- **Strategy**:
  When recipes use out-of-tree Meson directories, name the directory `_build` or `builddir` instead of `build`.

### 8.8 C++ Immovable Synchronization Primitives in Templates
- **Symptoms**: `error: call to implicitly-deleted copy constructor of 'Mutex'` or `error: reference to non-static member function must be called` in C++ template move constructors.
- **Root Cause**: In older C++ codebases (e.g., SpiderMonkey 115), classes wrapping POSIX mutexes (`pthread_mutex_t`) may contain unused move constructors that attempt `std::move(lock)`. Because mutexes cannot be moved in memory, modern Clang (18+) checks uninstantiated template members strictly and fails compilation.
- **Strategy**:
  Match upstream Mozilla (Bug 1894423) and remove the dead/unused move constructor and move assignment operator.

### 8.9 X11 / Xtrans Local Transport vs UNIX Domain Sockets on Darwin
- **Symptoms**: `Xtranslcl.c:234:12: error: conflicting types for 'signal'` (`extern PFV signal();` conflicting with Darwin's `<sys/signal.h>` declaration `void (*signal(int, void (*)(int)))(int)`).
- **Root Cause**: In X11 / xtrans terminology, `--enable-local-transport` (`LOCALCONN`) enables archaic SysV/Solaris STREAMS/PTS connection handling (`Xtranslcl.c`), which contains obsolete K&R C declarations incompatible with modern Clang on Darwin. On Darwin/iOS, local connections are handled via UNIX domain sockets (`--enable-unix-transport` -> `Xtranssock.c`) and launchd (`--with-launchd=yes`).
- **Strategy**:
  In `libx11.mk` (and any other recipe using xtrans), pass `--disable-local-transport`. Never pass `--enable-local-transport`.

### 8.10 SpiderMonkey / mozjs Header Isolation vs System ICU Headers
- **Symptoms**: Downstream ICU consumers (such as `libical`) fail at link time with undefined symbols like `_u_strFromUTF8Lenient_<old_version>` when system `icu4c` exports `<new_version>`.
- **Root Cause**: SpiderMonkey bundles an internal copy of ICU (e.g., ICU 73 in `mozjs115`). If `recipes/mozjs.mk` stages headers directly into `$(BUILD_STAGE)/mozjs$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/`, `AFTER_BUILD,copy` overwrites the clean system `unicode/` headers in `build_base` with mozjs's bundled ICU headers. Downstream packages compile against the bundled headers but link against `libicuuc.dylib`, causing symbol mismatch.
- **Strategy**:
  Always stage SpiderMonkey headers into `include/mozjs-<version>/` matching `mozjs-<version>.pc` (`Cflags: -isystem ${includedir}/mozjs-<version>`). Never copy bundled headers directly into root `include/`.

### 8.11 Xwayland GPU Backend Selection on Darwin (GBM vs IOSurface)
- **Symptoms**: `xwayland-glamor-gbm.c: error: call to undeclared function 'gbm_device_get_backend_name'`.
- **Root Cause**: Upstream Xwayland glamor assumes Linux DRM/GBM. On iOS, Xwayland uses Apple ANGLE-Metal + IOSurface via `xwayland-glamor-iosurface.c`. If `gbm.pc` exists in `build_base` (from Mesa or other packages), Meson may detect GBM and mistakenly attempt to build `xwayland-glamor-gbm.c`. No DRM or GBM on iOS: `x11/docs/ios-wiki/gpu-and-egl.md`.
- **Strategy**:
  In `meson.build`, ensure `gbm_dep` is not resolved on Darwin (`if host_machine.system() != 'darwin'`), and unconditionally set `build_iosurface = build_glamor`.

### 8.12 Darwin/Mach-O Binary Inspection Toolchain (`otool` vs `ObjectDump`)
- **Symptoms**: `ObjDump failed: unknown option` or `not a mach-o object file`.
- **Root Cause**: The LLVM/Apple cctools toolchain on the host provides specialized binaries:
  - `/home/pi/cctools/bin/aarch64-apple-darwin-ObjectDump` (capital O and D) inspects relocatable `.o` object files.
  - `/home/pi/cctools/bin/aarch64-apple-darwin-otool` (`-hv`, `-L`, `-l`) inspects dynamic libraries (`.dylib`) and executables. More: `x11/docs/ios-wiki/linking-and-dyld.md`.
- **Strategy**:
  Never use generic host `llvm-objdump` or `objdump`. Always use `aarch64-apple-darwin-otool` for `.dylib` and executables, and `aarch64-apple-darwin-ObjectDump` for relocatable object files.

### 8.13 Darwin ld64 Transitive ICU Linkage in CMake (`pkg_check_modules`)
- **Symptoms**: Undefined symbols like `ld: undefined symbol: "_u_strFromUTF8_78" in libcamel...` when linking Darwin dylibs or binaries with CMake.
- **Root Cause**: ld64 doesn't let a dylib keep undefined symbols (Linux linkers allow that in shared libraries), and `icu-i18n`'s pkg-config entry doesn't put `icu-uc` on the link line (fact: `x11/docs/ios-wiki/linking-and-dyld.md`).
- **Strategy**:
  In `CMakeLists.txt` (via patch), check both components explicitly:
  ```cmake
  pkg_check_modules(ICU REQUIRED icu-i18n icu-uc)
  ```

### 8.14 Mandatory `AFTER_BUILD,copy` for Library Staging into Sysroot
- **Symptoms**: Downstream packages fail with `fatal error: 'libxml2/...' file not found` or `Package <foo> was not found in the pkg-config search path` despite `<foo>` having previously built successfully.
- **Root Cause**: In Procursus, bare `$(call AFTER_BUILD)` only creates the `.build_complete` sentinel in `$(BUILD_WORK)/<pkg>/`. To copy headers, `.pc` files, and `.dylib` files from `$(BUILD_STAGE)/<pkg>` into `$(BUILD_BASE)` (the target sysroot), the macro must be invoked with the second argument `,copy`:
  ```makefile
  $(call AFTER_BUILD,copy)
  ```
- **Strategy**:
  Any library recipe whose development headers (`include/`), pkg-config files (`lib/pkgconfig/`), or shared libraries (`lib/*.dylib`) are needed by downstream recipes must use `$(call AFTER_BUILD,copy)`.

### 8.15 iOS Desktop Compatibility Stubs (`xios-desktop-stublibs`)
- **Symptoms**: Desktop components and system panels (e.g. `gnome-control-center`) depend on Linux-specific hardware subsystems: `gudev-1.0`, `libudev`, `libpwquality`, `libgsound`.
- **Root Cause**: iOS has no udev, Linux PAM/pwquality or libcanberra backends (fact: `x11/docs/ios-wiki/platform-basics.md`).
- **Strategy**:
  Provide a native Procursus recipe `recipes/xios-desktop-stublibs.mk` that copies source files (`.c` and `.h`) into `$(BUILD_WORK)/xios-desktop-stublibs/`, compiles minimal stub Mach-O dylibs returning empty enumerations or safe success defaults, generates valid `.pc` metadata, and stages them into `build_base` via `$(call AFTER_BUILD,copy)`.

### 8.16 Meson Git Subproject Wrap Drift and Version Pinning
- **Symptoms**: A subproject cloned via Meson wrap (e.g. `subprojects/tecla.wrap` in `gnome-control-center`) fails compilation with `error: use of undeclared identifier 'GDK_KEY_dead_hamza'`.
- **Root Cause**: Upstream projects often specify `revision = main` in their `.wrap` files. Over time, the subproject's `main` branch evolves toward newer upstream desktop releases (e.g. GNOME 48/51 requiring GTK 4.16+), whereas the parent package and sysroot target an earlier stable release (e.g. GNOME 46 with GTK 4.14).
- **Strategy**:
  Patch the `.wrap` file (or add a patch in `x11/ports/<pkg>/patches/`) to pin `revision` to the exact matching release tag (e.g. `revision = 46.0`).

### 8.17 Clang ARM64 `__has_builtin(__yield)` without `<arm_acle.h>`
- **Symptoms**: `error: implicitly declaring library function '__yield' with type 'void ()' [-Werror,-Wimplicit-function-declaration]`.
- **Root Cause**: In Clang, `__has_builtin(__yield)` evaluates to true on ARM targets, but `__yield()` is part of the ARM ACLE standard and is only declared if `<arm_acle.h>` is included. Calling it without the header causes `-Wimplicit-function-declaration`, which fails with `-Werror`.
- **Strategy**:
  In `qyieldcpu.h` (or similar spinlock/yield implementations on ARM), check and prefer the compiler builtin `__builtin_arm_yield()`:
  ```c
  #if __has_builtin(__builtin_arm_yield)
      __builtin_arm_yield();
  #elif __has_builtin(__yield)
      __yield();
  ```

### 8.18 Darwin IOKit `kIOMainPortDefault` vs `kIOMasterPortDefault`
- **Symptoms**: `use of undeclared identifier 'kIOMainPortDefault'; did you mean 'kIOMasterPortDefault'?` (with the 16.x toolchain), or `'kIOMasterPortDefault' is unavailable: not available on iOS` (against an SDK's own header).
- **Root Cause**: `build_base/.../include/IOKit/IOKitLib.h` is an old copy that declares only `kIOMasterPortDefault`, and it comes before the SDK on the include path. The SDKs themselves declare `kIOMainPortDefault` (iOS 15.0+) and mark the Master name unavailable; the device exports both (fact: `x11/docs/ios-wiki/c-and-cxx-libraries.md`). Until 2026-12-02 this entry blamed the SDK.
- **Strategy**:
  With `build_base` on the include path (most recipes), rename to the old name, which that header declares and the device exports: `qtbase.mk` step 16 seds `kIOMainPortDefault` to `kIOMasterPortDefault`. Against an SDK's own header (recipes that keep `build_base/include` off the path, 8.75), use `kIOMainPortDefault` and alias the old name to it.

### 8.19 Stale Sysroot CMake Target Metadata Poisoning Across Major Upgrades
- **Symptoms**: `ld: can't link with bundle (MH_BUNDLE) only dylibs (MH_DYLIB) file '.../libqmlmetaplugin.dylib'`, or CMake errors like `set_property could not find TARGET ...` when configuring or linking downstream packages.
- **Root Cause**: When a major framework (such as Qt 6.6.3 -> 6.10.3) reorganizes plugins into shared libraries or renames/removes plugins, `$(call AFTER_BUILD,copy)` copies new staged files into `build_base` via `cp -af`. However, `cp` does not prune removed files. Stale CMake import files (e.g. `Qt6Qml/QmlPlugins/Qt6QmlMetaTargets.cmake` defining `Qt6::QmlMeta` as a bundle plugin instead of the new `Qt6QmlMeta/` package defining it as `libQt6QmlMeta.dylib`) persist in `$(BUILD_BASE)/.../lib/cmake/`. Downstream CMake configurations (`find_package(...)`) scan all `*Targets.cmake` files and load the stale target definitions, forcing the linker to link against obsolete bundles or deleted symbols.
- **Strategy**:
  When performing major version bumps across large modular frameworks (such as Qt, GNOME, or KDE), prune stale previous-version `.dylib` binaries, orphan `*Targets.cmake` / `*Config.cmake` files, and deprecated plugin bundles in `$(BUILD_BASE)` before building downstream modules. Ensure CMake target exports match the active version's stage directories.

### 8.20 Darwin Visibility Aliases (`__attribute__((alias(...)))`)
- **Symptoms**: `error: aliases are not supported on darwin` in C files generating symbol aliases (e.g. `libxfce4panel-aliasdef.c`).
- **Root Cause**: Mach-O has no symbol aliases (fact: `x11/docs/ios-wiki/linking-and-dyld.md`).
- **Strategy**:
  Pass `--disable-visibility` to `./configure` (or configure with `-Dvisibility=hidden` / patch the alias macro to expand to nothing or direct calls).

### 8.21 Darwin Missing `<byteswap.h>` and C11 `<threads.h>` / `<uchar.h>`
- **Symptoms**: `fatal error: 'byteswap.h' file not found`, `fatal error: 'threads.h' file not found`, or `fatal error: 'uchar.h' file not found`.
- **Root Cause**: Darwin's libc has none of the three headers (fact: `x11/docs/ios-wiki/c-and-cxx-libraries.md`).
- **Strategy**:
  - For `<byteswap.h>`: Include `<libkern/OSByteOrder.h>` and map `bswap_16`, `bswap_32`, `bswap_64` to `OSSwapInt16`, `OSSwapInt32`, `OSSwapInt64`.
  - For `<threads.h>`: Provide a lightweight inline shim mapping `mtx_*` and `cnd_*` functions to POSIX `<pthread.h>` (`pthread_mutex_*` and `pthread_cond_*`).
  - For `<uchar.h>`: Define `typedef uint_least32_t char32_t; typedef uint_least16_t char16_t;` backed by `<stdint.h>`.

### 8.22 GNU ld `--version-script` Flags on Apple ld64
- **Symptoms**: Linker failure with `ld: unknown option: --version-script` or `ld: unknown option: -Wl,--version-script`.
- **Root Cause**: ld64 has no version scripts (fact: `x11/docs/ios-wiki/linking-and-dyld.md`).
- **Strategy**:
  Patch the build configuration to conditionally disable version scripts when targeting Darwin:
  ```meson
  if host_machine.system() != 'darwin'
    lib_ldflags += ['-Wl,--version-script=' + version_script]
  endif
  ```

### 8.23 Autotools Runtime Command Path Probing (`AC_PATH_PROG`)
- **Symptoms**: `./configure` halts with `configure: error: <tool> missing, please check your X11 installation` (e.g. `iceauth` in `xfce4-session`), or hardcodes host paths like `/usr/bin/<tool>` into target binaries.
- **Root Cause**: `AC_PATH_PROG([VAR], [tool])` probes the host `$PATH` at build time to determine a runtime target path. When cross-compiling on Linux for iOS, the tool might not exist on the host, or if it does, the host path `/usr/bin/<tool>` is incorrect for rootless iOS (`/var/jb/usr/bin/<tool>`).
- **Strategy**:
  Explicitly pass the target runtime path to `./configure` on the command line:
  ```makefile
  VAR=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/tool
  ```
  This satisfies Autoconf without probing the host `$PATH` and bakes the correct `/var/jb/usr/bin/tool` path into the target binary.

### 8.24 Meson `g-ir-scanner` Introspection False-Positive on Darwin
- **Symptoms**: Disabling introspection (`-Dintrospection=false`) still triggers introspection generation, failing with Linux ld flags (`-Wl,--no-as-needed`).
- **Root Cause**: Upstream `meson.build` calls `gir = find_program('g-ir-scanner', required: get_option('introspection'))` and then tests `if gir.found()`. Even if `required: false` is set by disabling the option, `find_program` succeeds if host `/usr/bin/g-ir-scanner` exists on PATH, activating the branch.
- **Strategy**:
  Patch `meson.build` to explicitly check the boolean option:
  ```meson
  if get_option('introspection') and gir.found()
  ```

### 8.25 Vala Cross-Transpilation API Discovery (`XDG_DATA_DIRS` & `$(BUILD_TOOLS)/vapi`)
- **Symptoms**: `valac` fails during cross-compilation with `error: Package '<pkg>' not found in specified Vala API directories` (e.g. `gee-0.8` in `folks`, or `gtk4`/`libadwaita-1` in `baobab`).
- **Root Cause**: Host `valac` defaults to probing host directories (`/usr/share/vala/vapi/`). It cannot find target `.vapi` packages staged in the cross sysroot (`build_base`), nor vendored arch-neutral `.vapi` bindings.
- **Strategy**:
  1. Synchronize vendored `.vapi` files to `$(BUILD_TOOLS)/vapi` via `sync-procursus.py`.
  2. In `cross.txt` under `[built-in options]`, configure:
     ```ini
     [built-in options]
     vala_args = ['--vapidir=$(BUILD_TOOLS)/vapi', '--vapidir=$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/vala/vapi']
     ```
  3. Export `XDG_DATA_DIRS="$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share:/usr/share:$${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"` and matching `VALAFLAGS` during build.
  4. For applications where developer documentation is not packaged, pass `-Ddoc=false` to avoid invoking host `valadoc`.

### 8.26 C++20/23 Library Features Missing From the 16.x SDK's libc++
- **Symptoms**: Against `~/cctools/SDK/iPhoneOS.sdk` (libc++ 15 headers): `no member named 'format' in namespace 'std'`; `invalid operands to binary expression ('std::string_view' and 'std::string_view')` on `<=>`; `no member named 'keys'` in `std::ranges::views`; `no member named 'contains'` / `'fold_left'` in `std::__1::ranges`; `no template named 'make_unique_for_overwrite'`; `'expected'` or `'memory_resource'` file not found.
- **Root Cause**: Most of these are header-only templates that work on iOS 16 with newer headers; `std::format` and floating-point `to_chars` need iOS 16.3 (above our 16.0 target); `std::pmr` isn't in iOS 16's libc++ at all (fact and probes: `x11/docs/ios-wiki/c-and-cxx-libraries.md`).
- **Strategy**:
  1. Compile with the private libc++ 23 headers over the system dylib: depend on `$(WEBKIT_LIBCXX_DIR)/.complete` and pass `-DCMAKE_CXX_COMPILER=$(WEBKIT_LIBCXX_DIR)/bin/cxx` (plus `CMAKE_OBJCXX_COMPILER` for Objective-C++), from `cxx-modern-libcxx.mk`; drop compat patches. `kwin.mk` and `xdg-desktop-portal-kde.mk` are the pattern.
  2. After the build, run `x11/tools/check-device-libcxx.sh <device> <build_stage dir>`: it asks the device's `libc++.1.dylib` for every `std::` symbol the binaries import. Against the 16.x SDK a missing symbol already fails at link time; the check also covers code built against other stubs.
  3. What the headers can't give at a 16.0 target stays rewritten in a port patch: `std::format` → `snprintf` into a buffer (`fmt::runtime` for libfmt, 8.30), `std::pmr` containers → ordinary ones (`x11/ports/kate/patches/0001-ios16-replace-pmr-with-std-allocator.patch`). Grep the whole tree for these up front: ninja stops at the first failing files.

### 8.27 Qt6 `rcc` Missing Feature Symbol (`_qt_resourceFeatureZstd`)
- **Symptoms**: `ld: undefined symbol: _qt_resourceFeatureZstd` when linking binaries using `Qt6::rcc` (e.g. `ksyntaxhighlighting`).
- **Root Cause**: When `CMakeLists.txt` invokes `Qt6::rcc` directly via `add_custom_command` rather than CMake's `AUTORCC`, host `rcc` defaults to zstd compression. This emits code referencing `_qt_resourceFeatureZstd`. However, cross-compiled iOS `QtCore` is built with zlib compression only (`_qt_resourceFeatureZlib`) and does not export the zstd symbol.
- **Strategy**:
  Pass `--no-zstd` to direct `Qt6::rcc` invocations:
  ```cmake
  COMMAND Qt6::rcc --no-zstd --name <name> ...
  ```

### 8.28 Darwin Missing C11 `<uchar.h>` and `<threads.h>` (Portable Shim)
- **Symptoms**: `fatal error: 'uchar.h' file not found` or `fatal error: 'threads.h' file not found` in Linux/Wayland utilities (e.g. `foot`, `fuzzel`, `basu`).
- **Root Cause**: The same libc gap as 8.21 (fact: `x11/docs/ios-wiki/c-and-cxx-libraries.md`).
- **Strategy**:
  Provide an in-tree compatibility header (or add to a force-included `-include` compat header like `fuzzel-compat.h`):
  - In `uchar.h`: define `char16_t` and `char32_t` via `<stdint.h>`. Map `mbrtoc32` and `c32rtomb` to `mbrtowc` and `wcrtomb` (valid on Darwin where `sizeof(wchar_t) == 4` and UTF-32 is standard).
  - In `threads.h`: provide lightweight inline wrappers mapping `thrd_*`, `mtx_*`, `cnd_*` to standard POSIX `pthread_*` functions.

### 8.29 Meson Duplicate Option Files Collision (`meson.options` and `meson_options.txt`)
- **Symptoms**: Meson configuration halts with:
  ```
  ERROR: meson.options and meson_options.txt both exist, but are not the same file.
  ```
- **Root Cause**: Upstream projects using modern Meson (>= 1.1) provide `meson.options`. Older iOS portability patches added duplicate `meson_options.txt` files to adapt options. Modern Meson reads `meson.options` natively and throws a hard error when both filenames exist with differing content.
- **Strategy**:
  Drop legacy `meson_options.txt` patches from the patch series. Modify only the canonical in-tree `meson.options`.

### 8.30 `fmt::format` Consteval Failure on Dynamic / Runtime Format Strings
- **Symptoms**: Clang compilation errors in logging or string formatting code:
  ```
  error: call to consteval function 'fmt::basic_format_string<...>::basic_format_string<...>' is not a constant expression
  ```
- **Root Cause**: In C++20 and modern `libfmt`, format strings are checked at compile time via `consteval`. Passing a dynamic runtime variable (such as `const char*` or `std::string`) or using compatibility shims aliasing `std::format` to `fmt::format` triggers this failure.
- **Strategy**:
  Wrap runtime format strings with `fmt::runtime(...)`:
  ```cpp
  fmt::format(fmt::runtime(fmt_str), args...)
  ```
  Or overload compatibility shims with `std::string_view` calling `fmt::runtime(...)`.

### 8.31 KF6 / Plasma Cross-Compilation Host Tooling Targets (`kcmdesktopfilegenerator`)
- **Symptoms**: Downstream KDE/Plasma builds (`breeze`, `kscreen`, `systemsettings`) fail during CMake desktop file generation with:
  ```
  /bin/sh: line 1: .../var/jb/usr/libexec/kf6/kcmdesktopfilegenerator.app/kcmdesktopfilegenerator: cannot execute binary file: Exec format error
  ```
- **Root Cause**: `kcmutils` cross-compiles `kcmdesktopfilegenerator` (a metadata converter from JSON to `.desktop` files) as an ARM64 Mach-O binary. When downstream consumers build on a Linux host, CMake invokes this ARM64 binary directly on the Linux host.
- **Strategy**:
  Build `kcmdesktopfilegenerator` natively on the host into `$(BUILD_TOOLS)/kf6-host/bin/kcmdesktopfilegenerator` (linking against host `QtCore`). Export `$(BUILD_TOOLS)/kf6-host/lib/cmake/KF6KCMUtilsToolingTargets.cmake` so CMake resolves `KF6::kcmdesktopfilegenerator` to the host executable via `KF6_HOST_TOOLING`.

### 8.32 Outdated Autotools Architecture Triples (`config.sub` & `config.guess`)
- **Symptoms**: `./configure` fails with:
  ```
  Invalid configuration 'aarch64-apple-darwin': machine 'aarch64-apple' not recognized
  ```
- **Root Cause**: Legacy source archives (predating 2020) bundle ancient `config.sub` / `config.guess` scripts that do not recognize Apple Silicon triples (`aarch64-apple-darwin`). Copying from hardcoded host paths like `/usr/share/misc/config.sub` fails on distros (e.g. Arch Linux) where the file lives in a different location.
- **Strategy**:
  Refresh outdated scripts using the portable copies bundled with Procursus in `$(BUILD_MISC)/`:
  ```makefile
  find $(BUILD_WORK)/<pkg> -name config.sub   -exec cp -f $(BUILD_MISC)/config.sub {} \;
  find $(BUILD_WORK)/<pkg> -name config.guess -exec cp -f $(BUILD_MISC)/config.guess {} \;
  ```

### 8.33 Recipe Variable Scope Pollution in Global Procursus Namespace
- **Symptoms**: Defining helper or fallback variables at top-level in one recipe (e.g., `XIOS_CXX19 ?= $(CXX)`) unexpectedly triggers conditional branches or toolchain overrides in completely unrelated packages (e.g., activating `KF6_MODEB_FLAGS` across all KF6 recipes).
- **Root Cause**: Procursus includes all `makefiles/*.mk` into a single global Makefile scope. Top-level variables leak globally across all recipes.
- **Strategy**:
  Always prefix package-specific variables with the package name (e.g., `WEBKIT_CC19 ?= ...`), or use target-specific variables:
  ```makefile
  <pkg>: VAR := value
  ```
  Never assign fallback defaults for shared/global variables (`XIOS_*`, `KF6_*`) at the top level of an individual package recipe.

### 8.34 Darwin libSystem UUID vs OSSP `uuid.pc`
- **Symptoms**: `uuid.h: error: typedef redefinition with different types ('struct uuid_st' vs '__darwin_uuid_t')`, or `error: use of undeclared identifier 'uuid_parse'` / `'uuid_generate'` / `'uuid_unparse'` (e.g. `gnome-terminal`).
- **Root Cause**: libSystem provides the util-linux UUID API, and `build_base`'s OSSP `uuid.pc` shadows it under the same name (fact: `x11/docs/ios-wiki/c-and-cxx-libraries.md`).
- **Strategy**:
  Darwin's libSystem already provides the util-linux-compatible API in `<uuid/uuid.h>`. Via a port patch, on Darwin replace `dependency('uuid')` with `declare_dependency()` and include `<uuid/uuid.h>`; do not link OSSP uuid:
  ```meson
  if host_machine.system() == 'darwin'
    uuid_dep = declare_dependency()  # uuid_* live in libSystem
  else
    uuid_dep = dependency('uuid')
  endif
  ```

### 8.36 Guard Hand-Generated CMake Imported Targets (`KF6::kcmdesktopfilegenerator`)
- **Symptoms**: CMake configure fails with `add_executable cannot create imported target "KF6::kcmdesktopfilegenerator" because another target with the same name already exists` (e.g. `plasma-desktop`, `kcms/recentFiles`).
- **Root Cause**: A hand-generated `*ToolingTargets.cmake` declares its IMPORTED target unconditionally. Upstream target files are guarded, so projects may call `find_package()` on them more than once. Extends 8.31.
- **Strategy**:
  Wrap every hand-generated IMPORTED target in `if(NOT TARGET <ns>::<tool>) ... endif()`. When the generating rule sits behind a parse-time wildcard guard, delete the generated file in `build_tools` (not `build_base`) so that the rule runs again.

### 8.37 Stale Dependency Build After a Recipe Change
- **Symptoms**: CMake or Meson can't find a component or version (e.g. `QCoro6Qml`, `KF6PulseAudioQt >= 1.6`, `libdisplay-info >= 0.2.0`) even though the dependency's current recipe provides it.
- **Root Cause**: The dependency's `.build_complete` predates the recipe change (a version bump or a new option). Its parse-time guard prints "Using previously built" and `build_base` keeps the old output. A repacked deb can even carry the new version label over the old bytes.
- **Strategy**:
  Compare the date of `build_work/.../<dep>/.build_complete` with the recipe's last change (`git log -1 -- x11/linux-build/recipes/<dep>.mk`). If the build is older, run `make rebuild-<dep>-package`.

### 8.38 Darwin EGL Native Types with ANGLE `eglplatform.h`
- **Symptoms**: `incompatible integer to pointer conversion assigning to 'EGLNativeWindowType' (aka 'void *') from 'Window'` in X11+EGL code.
- **Root Cause**: Darwin doesn't define `__unix__`, so `eglplatform.h` picks the `void *` native types; clang 15+ makes int-conversion an error (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`).
- **Strategy**:
  In a port patch, `#define USE_X11` before the EGL includes in X11-only sources. Don't use `-Wno-int-conversion`.

### 8.39 Legacy Hand-Rolled Makefiles (`glew`)
- **Symptoms**: `cc: error: unrecognized command-line option '-arch'`, or a `.pc` file with a `build_stage` path baked into `libdir`.
- **Root Cause**: `config/Makefile.<sys>` hardcodes `CC = cc`, and one prefix variable (`GLEW_DEST`) serves as both the install root and the `.pc` prefix.
- **Strategy**:
  Pass `CC`, `LD`, `AR` and `STRIP` on the make command line. Set the prefix variable to the runtime prefix and install with `DESTDIR=$(BUILD_STAGE)/<pkg>`. Stage with `$(call AFTER_BUILD,copy)` instead of a second install into `BUILD_BASE`.

### 8.40 Nested Tarball Re-Extracted Over a Patched Tree (`zero-ad` / `fcollada`)
- **Symptoms**: A resumed (non-rebuild) build fails with errors the port patches already fix, even though every patch has a `.done` marker.
- **Root Cause**: The recipe re-extracts a nested tarball on every run, overwriting patched sources. `DO_PATCH` sees the `.done` markers and doesn't re-apply them.
- **Strategy**:
  Guard nested extraction with `[ -f <tree>/<marker-file> ] || tar -xf ...`, so that extracting and patching each happen exactly once per work tree.

### 8.41 iOS Takes the macOS Code Path While the Build Compiles Only Unix Sources (`zero-ad`)
- **Symptoms**: The link fails with undefined `osx_*` / `os_cpu_*` / `sys_*` symbols in a cross build configured as Linux/Unix.
- **Root Cause**: `__APPLE__`/`__MACH__` send the code's OS macros to the macOS branch while the build compiles only the Unix sources (fact, with the SDK's missing frameworks and separate iconv: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`).
- **Strategy**:
  Compile the macOS platform sources, and exclude or guard only the AppKit, FSEvents and ApplicationServices pieces, which the iOS SDK lacks. Link `-framework Foundation -framework CoreFoundation` and `-liconv` explicitly, because iconv is a separate library in the iOS SDK.

### 8.42 Ruby 3.4 Split `erb` Out of Core Ruby (`webkitgtk`, called `webkitgtk-modern` until 2026-12-08)
- **Symptoms**: `cannot load such file -- erb (LoadError)` from `*.rb` code generators, e.g. WebKit's `GeneratePreferences.rb`.
- **Root Cause**: On Arch/CachyOS, Ruby 3.4 ships `erb` as a separate package instead of bundling it.
- **Strategy**:
  This is a missing host tool, so ask the user to install `ruby-erb` with pacman. Never `gem install` into `~` or vendor the gem.

### 8.43 Version Bump Over a Reused Work Tree Builds the Old Source
- **Symptoms**: A package carries the new version but behaves like the old one. OpenSSL labelled 3.6.3 was really 3.5.3 (`0x3050003f`), and sshd's version check then refused to start, which cut off SSH. poppler-qt6 and some KDE apps were mislabelled the same way.
- **Root Cause**: `EXTRACT_TAR` does nothing when `build_work/<pkg>` already exists, so plain `make <pkg>-package` after a version bump compiles the old tree under the new label. Extends 8.37.
- **Strategy**:
  After any upstream version change use `make rebuild-<pkg>-package`, then check the version in the built bytes, not just in the deb name. Treat `openssl` and anything sshd links as high risk: test SSH after installing them, and keep another way into the device.

### 8.44 `-liosexec` Links Need an Explicit Rpath
- **Symptoms**: A binary dies at launch with `dyld: Library not loaded: @rpath/libiosexec.1.dylib`. It shows up as a helper crash loop, and the session then fails further along (a crashing broker meant `wayland-0` never appeared).
- **Root Cause**: `libiosexec` is installed as `@rpath/...`, and out-of-recipe build scripts that add `-liosexec` often pass no `-rpath` (fact: `x11/docs/ios-wiki/linking-and-dyld.md`).
- **Strategy**:
  Pass `-Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib` wherever `-liosexec` is linked, and check with `aarch64-apple-darwin-otool -l`.

### 8.45 GLES Links Resolve to Mesa Instead of ANGLE
- **Symptoms**: A compositor or EGL client links Mesa's `libGLESv2` from `build_base` instead of ANGLE, then fails or renders badly on the device.
- **Root Cause**: Both exist in the sysroot under the same names, and the Mesa directory comes first on the search path. Fact: `x11/docs/ios-wiki/linking-and-dyld.md`.
- **Strategy**:
  Put the ANGLE directory first (`-L$ANGLE_LIB` before `-L$PREFIX/lib`) or link by full path. Confirm with `otool -L`. The `iosc` and EGL shim builds do this.

### 8.46 apt Is Satisfied but dyld Is Not
- **Symptoms**: Everything installs, then a program fails with a missing library. Procursus `libtiff5` needs `libjpeg.62`, for example, and Procursus has only `libjpeg.8`.
- **Root Cause**: apt checks `Depends:` only, never what a binary links. `-undefined dynamic_lookup` hides missing symbols at link time as well. Package names also drift: `libtiff6` vs `libtiff5`, `libicu74` vs `libicu78`. Fact: `x11/docs/ios-wiki/linking-and-dyld.md`.
- **Strategy**:
  Scan with the tools in section 11 (`x11/tools/scan-deb-links.py`, `scan-device-links.py`). To fix: add the real dependency (also when another dependency already brings it in: AGENT_GUIDE section 11, "Declare every direct dependency"), rename a stale one, add `Provides:` where the library really is there (`libwebp7` provides `libwebpmux3`), or build a local recipe against the right soname (`libtiff.mk`, 4.2.0-1+ios1).

### 8.47 iOS's Default of 256 Open Files
- **Symptoms**: Unrelated errors appearing together: FreeType error 1 (cannot open resource), SQLite error 14 ("unable to open database file"), then a crash. Krita hit this at startup because it holds every font file open, and iOS exposes about 1,385 fonts to fontconfig.
- **Root Cause**: The soft `RLIMIT_NOFILE` is 256 (hard unlimited, 10240 per process); VTE's `fdwalk` also fails on Darwin when it derives its range from the limit (fact: `x11/docs/ios-wiki/platform-basics.md`).
- **Strategy**:
  Test the theory first by running under `ulimit -n 10240`. To fix a program that really needs many descriptors, raise the limit in its launcher: `ulimit -n 10240 2>/dev/null || true`.

### 8.48 Moving a Binary Breaks Paths Relative to the Executable
- **Symptoms**: An app starts but reports missing plugins or resources that are in the package ("The Krita LittleCMS color management plugin is not installed").
- **Root Cause**: Krita looks in `applicationDirPath/../lib*/kritaplugins` and `../share/krita`. A wrapper recipe had moved the binary to `libexec/kde/`, so both lookups missed. `KRITA_PLUGIN_PATH` would only have fixed the plugins.
- **Strategy**:
  Keep the real binary next to its wrapper, e.g. `bin/krita.real` beside `bin/krita`. Before relocating any binary, grep its source for `applicationDirPath`.

### 8.49 Qt Picks Metal on a Wayland Window
- **Symptoms**: A crash in `objc_msgSend` under `QRhi::updateSwapChainProxyData`, called from `QBackingStoreRhiSupport::swapChainForWindow`, on the first flush of a window containing a `QQuickWidget`.
- **Root Cause**: Qt defaults to Metal on Apple platforms and treats the window id as a UIView; a Wayland window isn't one. The session sets the backend, but anything started outside it doesn't get it (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`, "Qt").
- **Strategy**:
  Export `QSG_RHI_BACKEND=opengl` in the launcher (`krita.mk`). If this recurs for other apps, set it at a shared layer.

### 8.50 First-Run State From a Broken Run Outlives the Fix
- **Symptoms**: A fixed app still fails the same way on the same account ("You don't have any resource bundles enabled").
- **Root Cause**: A failed run wrote a bad database or config (Krita's `resourcecache.sqlite`), and the app trusts it from then on. Root and `mobile` have separate state: `x11/docs/ios-wiki/filesystem-and-users.md`.
- **Strategy**:
  Retest with fresh state before concluding that a fix failed: move the app's data aside rather than deleting it, and tell the owner. Per-app state is per-user, so root and `mobile` each have their own copy (section 12).

### 8.51 GSettings Defaults and Missing Schemas
- **Symptoms**: `kgx` dies in `g_settings_new` with a GLib trap, or an override has no effect.
- **Root Cause**: GLib aborts when a schema is missing, and schemas only count once compiled. An override file shipped without a compile step is ignored.
- **Strategy**:
  Declare the schema package in `Depends:` (`gnome-console` needs `gsettings-desktop-schemas`). Ship overrides as `share/glib-2.0/schemas/zz-xios-*.gschema.override` with a postinst that runs `glib-compile-schemas`. See `xios-session.mk`.

### 8.52 Vendored Vala Bindings
- **Symptoms**: `valac` can't find `.vapi` files for libraries built without introspection (`gmime-3.0`, `goa-1.0`, `gsound`, `gcr-3`, `gck-1`, `gspell-1`, `libhandy-1`, `libsecret-1`), for example when building `geary`.
- **Root Cause**: `.vapi` files are generated from GIR data, which these cross builds don't produce. They only describe the API at compile time and ship nothing to the device. Extends 8.25.
- **Strategy**:
  Vendor them in `x11/linux-build/vapi/` (see its README; they come from Debian bookworm). A vendored binding can be older or newer than the target library, so check the symbols it uses against the built dylib.

### 8.53 Repack-Only Recipes for Prebuilt Packages
- **Symptoms**: A prebuilt package allowed by section 1 needs a metadata change, such as an added dependency.
- **Strategy**:
  Fetch by pinned SHA-256, change only `DEBIAN/control`, leave the binary bytes untouched and don't re-sign. Mark the version with `+iosN`. See `com.max.xios.mk`; `xios-launcher-tools.mk` shows mixing pinned payloads with locally built binaries.

### 8.54 WebKitGTK Toolchain
- **Strategy**:
  WTF includes `<expected>` unconditionally, so WebKitGTK compiles with the private libc++ 23 headers (8.26, `cxx-modern-libcxx.mk`). CMake 4 also fixes a target's naming style when `add_library` runs, so port patch `0040` sets `APPLE` around `add_library` to get Mach-O dylib names. Details are in `x11/docs/webkitgtk-toolchain-plan.md`, section 15.

### 8.56 libffi Closures: Remap a Dylib's Whole `__TEXT`
- **Symptoms**: SIGBUS (`EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE`) with the PC in a `mapped file` region marked `r--`, one frame above GLib or libffi, whenever a closure runs. GJS callbacks and Python `ctypes` callbacks crash, as root too. Re-signing doesn't help.
- **Root Cause**: A single remapped page of signed code is mapped `r--` whatever `vm_remap` reports, while a whole remapped `__TEXT` stays executable (fact: `x11/docs/ios-wiki/jit-memory.md`, "Remapping signed code"; libffi PR #621).
- **Strategy**:
  Use `x11/ports/libffi/patches/0001-ios-whole-dylib-trampolines.patch`, which ships `libffi-trampolines.dylib` in `libffi8` and remaps its whole `__TEXT` per table, with the size read from the dylib's header. For any similar problem, first test on the device with a small probe that prints `vm_region`: the return values of `vm_remap` can't be trusted.

### 8.57 A Deb Containing a Symlink to a Host Path
- **Symptoms**: `dyld: Library not loaded` with `(no such file)` for a library whose package is installed. `dpkg -L` lists it, `ls` shows a dangling link. `libmozjs-115-0` shipped this way.
- **Root Cause**: The build leaves a symlink into `build_work`, and `cp -a` copies the link. apt is satisfied, and the deb scanner can't see it because the name is right. Fixing it can also expose an empty `Depends:`, because the packager now finds a real Mach-O to scan.
- **Strategy**:
  Copy with `cp -aL` in both the stage and package rules, and declare the library's real dependencies. To find others, list each deb with `dpkg-deb -c` and search for ` -> /home/` and ` -> /tmp/`.

### 8.58 Typelibs Load Libraries the Link Scanner Can't See
- **Symptoms**: GJS fails with `Unsupported type void, deriving from fundamental void` or `Typelib file for namespace 'X' not found`, while the scanner in section 11 reports nothing.
- **Root Cause**: A typelib names its library in `shared-library=`, and it's loaded at runtime, so it's in no link command. A library that exists only in a `-dev` package, or a missing typelib, passes every check. `gjs` also needs its own `GjsPrivate-1.0.typelib`, which the cross build can't generate.
- **Strategy**:
  On the device, run `g-ir-generate <typelib>` for each typelib, take `shared-library=`, and check that the library exists. Move runtime dylibs out of `-dev`. Typelibs are generated on a device, so they may be taken from a pinned deb under the data-only exception in section 1 (`xios-gnome-typelibs.mk`, `gjs.mk`).

### 8.59 Running a Session as `mobile`
- **Symptoms**: A session that works as root fails as `mobile`, often with a permission error on a leftover file, or a helper that exits at once.
- **Root Cause**: `/var/jb/tmp` is sticky, so `mobile` can't replace what root left, and dbus-daemon admits only its own uid (fact: `x11/docs/ios-wiki/filesystem-and-users.md`). iosc must hand its Wayland socket to `mobile`.
- **Strategy**:
  Drop privileges once, with `xios-user-shell <cmd>`, and never per app. While still root, the launcher removes leftovers `mobile` must recreate, or chowns files `mobile` must rewrite in place. Open logs in the root parent and let children inherit them, and don't reopen them by path as `mobile`. When a check on uid no longer identifies a trusted peer, identify it by its executable (`peer_is_input_proxy` in `xios_input_socket.c`) rather than removing the check.

### 8.60 Hang in `glClientWaitSync` on ANGLE/Metal
- **Symptoms**: An app freezes with no CPU use, the main thread in `glClientWaitSync` under `rx::mtl::CommandQueue::waitUntilSerialCompleted`. Console froze this way when its last tab closed, because libadwaita renders a thumbnail off screen.
- **Root Cause**: An infinite wait with flags `0` on a fence that was never flushed; off-screen renders have no buffer swap to flush them (fact: `x11/docs/ios-wiki/gpu-and-egl.md`, "No native fences").
- **Strategy**:
  Pass `GL_SYNC_FLUSH_COMMANDS_BIT` when waiting (`x11/ports/gtk4/patches/0003-gskglframe-flush-before-waiting-on-fence.patch`). To diagnose an app that looks hung, attach with `lldb` on the device and read `thread backtrace all`.

### 8.61 SVG Icons Blurry or Missing: `gdk-pixbuf` Loaders Not Registered
- **Symptoms**: GTK and GNOME Shell icons look low-res or fall back, with no error. `GdkPixbuf.Pixbuf.get_formats()` lists only built-in formats, with no `svg`. Qt apps look fine because Qt has its own SVG support.
- **Root Cause**: Optional loaders register through `lib/gdk-pixbuf-2.0/2.10.0/loaders.cache`, which `librsvg2-common`'s postinst writes with `gdk-pixbuf-query-loaders`. That tool shipped only in `-dev`, and the postinst skips quietly when it's missing.
- **Strategy**:
  Ship the tool in `libgdk-pixbuf-2.0-0` and make `librsvg2-common` depend on that version. Check with `loaders.cache` on the device and a load of an SVG at a large size. In general, read what a maintainer script's `command -v` guard skips: it can hide a package that never does its job.

### 8.62 Upstream Meson Skips Desktop Files on Darwin
- **Symptoms**: An app is installed and runs from a shell, but no launcher shows it. Its deb has no `.desktop` file, and neither does `build_stage`. `gnome-text-editor` did this.
- **Root Cause**: Upstream wraps its desktop data in `if host_machine.system() not in ['windows', 'darwin']`, and an iOS target counts as Darwin (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`, "Meson").
- **Strategy**:
  Patch that condition in the port so the block runs (`x11/ports/gnome-text-editor/patches/0002-ios-install-desktop-file.patch`). To find others, list GUI debs with no `.desktop` file. Don't hand-write the entry: the patch keeps upstream's translations.

### 8.63 GPU Buffers in KWin Without dmabuf
- **Symptoms**: A KWin feature takes focus or runs but draws nothing, with `QRhiGles2: Failed to create temporary context` or `Failed to create RHI`. Or a crash on a null `drmDevice()`, or a null `dmabufAttributes()`.
- **Root Cause**: Upstream assumes a DRM device and dmabufs; iOS has neither (fact: `x11/docs/ios-wiki/gpu-and-egl.md`). The original port cut whatever hit this, which is how Qt Quick inside KWin lost its OpenGL context.
- **Strategy**:
  Use the IOSurface route the compositor's own output already uses, in `kwin-ios-gpu/iosc_gpu_support.h` and `kwin-ios-gpu-backend.sh` ("Qt Quick inside KWin"):
  - Allocate with `ioscGpuAllocator()` in format `DRM_FORMAT_ARGB8888`, modifier `DRM_FORMAT_MOD_LINEAR`. It accepts nothing else. Don't take formats from the EGL display: ANGLE has no dmabuf queries, so the list is empty.
  - Import with `importIoscBufferAsTexture()`.
  - **Turn off upstream's vertical flips.** IOSurface textures are GL origin, while dmabuf textures carry a FlipY content transform. Keep a flip and the content is upside down.
  - **Flush explicitly with `glFlush()`.** ANGLE has no native fences, so `EGLNativeFence` does nothing, including the flush upstream relies on it for.
  - Add `KWIN_EXPORT` to any helper used from outside libkwin, such as the QPA plugin.

### 8.64 KDE Settings Apply Only After a Restart: KConfig Built Without D-Bus
- **Symptoms**: A System Settings page saves its file, but running programs, KWin included, don't react until they restart. The keyboard page's Apply changed nothing live.
- **Root Cause**: Upstream turns `USE_DBUS` off on Apple platforms, an iOS target included, so the change notification isn't compiled (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`, "CMake and KDE").
- **Strategy**:
  Pass `-DUSE_DBUS=ON` in `x11/linux-build/recipes/kconfig.mk`. Check other KDE frameworks for the same `if (APPLE)` default when a cross-process signal never arrives.

### 8.65 Slow Icon Lookups: No `icon-theme.cache`
- **Symptoms**: Anything that shows many icons stalls the first time, with high CPU and no error. KRunner and the launcher's search paused 1 to 2 s on the first key.
- **Root Cause**: Without `icon-theme.cache`, Qt finds each icon by checking files directory by directory, and Breeze has about 54,000 files. The tool that writes the cache, `gtk-update-icon-cache`, was never installed, and the scripts that call it check with `command -v` and skip quietly.
- **Strategy**:
  Ship the tool in its own `gtk-update-icon-cache` package, with a trigger on `share/icons` and a postinst that rebuilds the cache of every theme with an `index.theme` (`x11/linux-build/build_info/gtk-update-icon-cache.*`). The cache counts only if it's newer than the theme's directories, so rebuild it after any icon change. `KIconLoader` ignores this cache; `x11/ports/kiconthemes/patches/0001` gives it cached directory listings instead.

### 8.66 Qt Finds No Desktop Files: Empty `ApplicationsLocation` on iOS
- **Symptoms**: KWin shows the Wayland logo for GTK windows in the switcher and Overview, and anything else in Qt that looks up a `.desktop` file finds nothing, with no error. Qt apps look fine because they send their own window icon.
- **Root Cause**: Qt's UIKit `QStandardPaths` returns an empty `ApplicationsLocation`, so `locate()` never searches `share/applications`; KWin reads a GTK window's icon from its desktop file this way (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`, "Qt").
- **Strategy**:
  Port patch `x11/ports/qtbase/patches/0003-ios-applications-location.patch` maps it to `Application Support/applications` (the KDE session links it to `/var/jb/usr/share/applications`) and also searches `<Qt prefix>/share/applications`. When another Qt location acts empty on iOS, check that file's UIKit branch first.

### 8.67 D-Bus Services That Point at Missing Programs: ECM `.app` Bundles
- **Symptoms**: Something KDE starts over D-Bus never appears, with no error on screen. Log Out from the KDE menu did nothing because `org.kde.LogoutPrompt` couldn't start. The bus log says the service's program doesn't exist.
- **Root Cause**: ECM builds executables as `.app` bundles on Apple platforms, while `.service` and `.desktop` files name the Linux path (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`, "CMake and KDE").
- **Strategy**:
  Link each bundled tool back to the path its service names, in the package rule (`plasma-workspace-ios-package-fixes.sh` links every bundled tool in `bin` and `libexec`; `knighttime.mk` links its daemon). To find others, read every `Exec=` in `share/dbus-1/services` and `share/applications` of a deb and check the path exists in it.

### 8.68 Apps Started by D-Bus Crash on Their First Frame: Missing Qt Render Settings
- **Symptoms**: A Qt Quick program started by D-Bus activation crashes on its first frame (`QRhi::updateSwapChainProxyData`), while the same program started from a shell works. The logout dialog did this.
- **Root Cause**: The session bus starts services with its own environment, not the session's, so Qt Quick falls back to Metal (fact: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`, "Qt").
- **Strategy**:
  Pass the Qt render variables to `dbus-update-activation-environment` together with `WAYLAND_DISPLAY`, before anything can be activated (`run-kde-plasma.sh`). When adding a variable a Qt app needs to run here, add it to that list too.

### 8.69 Reading the iOS Pasteboard: Not From the App, and Entitlements for Tools
- **Symptoms**: The Xios app shows "Allow Paste" for every copy made in another app, and nothing pastes even after Allow. A command-line tool (`pbpaste`) prints `(null)`, triggers a prompt naming pids, or `pbcopy` logs `pasteboard name com.apple.UIKit.pboard.general is not valid`.
- **Root Cause**: The sandboxed app can't read other apps' copies on iPadOS 16, tools need two pasteboard entitlements, and UIKit writes are asynchronous (facts: `x11/docs/ios-wiki/pasteboard.md`).
- **Strategy**:
  The app only writes (`ClipboardLink`, `readsPasteboard = false`) and tags its items `com.max.xios.from-desktop`. Reads happen in `xios-clipboard-bridge --ios` (`wayland/xios-pasteboard.m`, `xios-clipboard-bridge-ent.xml`), which skips tagged items. A tool that writes reads `changeCount` before exiting (`ports/pasteboard-utils/patches/0001`). A long-running reader must spin its run loop (`CFRunLoopRunInMode(..., 0, true)`) or `changeCount` never changes.

### 8.70 Installing `iosc` Breaks Desktops Already Running
- **Symptoms**: After installing an `iosc` package, a desktop that was already running shows black. iosc's log repeats `xios: app client attached` and `client fd=N dropped` about twice a second, and its status says `no display clock from the app`. Older app builds behave the same, so it isn't the app.
- **Root Cause**: The package restarts the `xios-metal-event-broker` LaunchDaemon. A running compositor registered its GPU fence with the old broker, so the app's fence import fails and the app drops the connection (invariant 10).
- **Strategy**:
  After installing `iosc`, start a new desktop instead of reattaching the old one. Before installing, check whether the owner has a desktop open.
  The same happens when the broker dies for any other reason: it was SIGKILLed once (2026-11-24 21:07, launchd status -9, no jetsam report, cause unknown). Not fixed, by the owner's choice (2026-12-03); the fix would be a desktop that registers its fence again with a new broker. Separately, after the app restarts a running desktop shows black until it next repaints.

### 8.71 The Single-Quoted Block in `run-kde-plasma.sh`
- **Symptoms**: A KDE desktop starts KWin but no `plasmashell`, `kde-plasma-<slot>.log` doesn't exist, and helpers meant to run as `mobile` run as root. `bash -n` passes.
- **Root Cause**: About 330 lines of `run-kde-plasma.sh` are one `bash -lc '...'` string passed to the session as `mobile`. An apostrophe in a comment there ("KWin's") ends the string early; the rest still parses, so nothing reports an error. Variables reach that block only through the `env` list before it.
- **Strategy**:
  Never write an apostrophe between `bash -lc '` and the closing `' >"$KDE_LOG"`. Count the single quotes in that range after an edit: it should be exactly the opening and the closing one. Pass new variables through the `env` list, as `IOS_INPUTD_BIN` and `CLIPBOARD_BRIDGE_BIN` are.

### 8.72 A Qt OpenGL App Says "EGL not available" and Falls Back to No GL
- **Symptoms**: A Qt program that draws with OpenGL (`QOpenGLWidget`, Qt Quick) prints `qt.qpa.wayland: EGL not available`, then runs without GL. Mixxx logged `Initializing without OpenGL` and showed a "Direct rendering is not enabled" box. Plasma's own Qt programs on the same desktop are fine.
- **Root Cause**: Three things must hold for the process that creates the GL display, and a hand-started or newly packaged app misses some of them. (1) It is signed with the GPU client entitlements, not `general.xml`: without `iosc-gpu-client-ent.xml` ANGLE answers `EGL_NO_DISPLAY` (`docs/qtwayland-angle-iosurface.md`), and this was the step that fixed Mixxx. (2) ANGLE's `libEGL` (the iosc shim) is found before Mesa's, which cannot make a Wayland display (8.45). The session exports `DYLD_LIBRARY_PATH=/var/jb/usr/lib:/var/jb/lib/angle`; Mixxx had it set during the fix but was not tested without it. (3) Qt is told to use the Wayland EGL path and the OpenGL backend (8.49). ANGLE also allows only one Metal display per process. Facts: `x11/docs/ios-wiki/gpu-and-egl.md`.
- **Strategy**:
  Sign with `$(call SIGN,<pkg>,iosc-gpu-client-ent.xml,,,nogeneral)` and ship a wrapper that exports `QT_QPA_PLATFORM=wayland-egl`, `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION=wayland-egl`, `QSG_RHI_BACKEND=opengl`, `DYLD_LIBRARY_PATH` with `/var/jb/lib/angle`, and `ulimit -n 10240` (8.47). The real binary keeps its place next to `../share/<app>` as `<app>.real`: `krita.mk` and `mixxx.mk` are the pattern. To check a run, use `QT_LOGGING_RULES=qt.qpa.wayland=true`: a working start logs `iosc_egl: bound iosc_iosurface on wl_display=...` and `iosc_egl: window surface ... IOSurface buffers`.

### 8.73 A Desktop Qt App Takes the UIKit or macOS Paths: `Q_OS_IOS`, `__APPLE__` and `QStandardPaths`
- **Symptoms**: A Linux-style Qt application behaves like an iOS or macOS one: it references AVAudioSession or idle-timer functions at link time, uses the native menu bar and the macOS sandbox code, and its default user folders (Music, Documents) and file dialogs open in `/var/mobile/...`, outside the `/var/jb` prefix the session lives in. A Qt file dialog whose start directory does not exist falls back to `/var/mobile/Documents`, which looks like the app ignoring its own default.
- **Root Cause**: Every platform check in an app takes its iOS or macOS branch (`__APPLE__`, `Q_OS_IOS`, CMake `APPLE`), and Qt's UIKit `QStandardPaths` takes user folders from the OS, not `$HOME` (facts: `x11/docs/ios-wiki/apple-target-in-upstream-code.md`).
- **Strategy**:
  Per application (what Mixxx's `ios-desktop` branch does; its own standard-paths helper is gone now that the Qt fix below is in): a build option that hides `APPLE` and `IOS` from the app's CMake so its Linux branches apply, plus app-level macros that replace `Q_OS_IOS` and `__APPLE__` for behaviour (menu bar, sandbox, vsync, key handling, default API). Keep the real `__APPLE__` where it describes the platform (`.dylib` library names, the Darwin hidapi API). Map the standard locations to `$HOME` with one helper, and create the default folders (`~/Music`) before showing a chooser. The Qt-wide fix is in: `x11/ports/qtbase/patches/0004-ios-user-folders-under-home.patch` (`qt6-base 6.10.3-2+ios5`) puts Documents, Music, Movies, Pictures, Downloads, Desktop, Public and Templates under `$HOME` for every Qt app. Config, data and cache locations still come from the OS paths (the KDE session depends on them). Only `qtbase` had to be rebuilt: the change is inside `libQt6Core` and the ABI is the same.

### 8.74 A Stock Launcher Wraps the App in `pasuspender`
- **Symptoms**: Expected, not observed: audio from other programs, or from the app itself, stops while the app runs, because the `xios` sink is suspended. The app's upstream `.desktop` file (Mixxx) has `Exec=sh -c "pasuspender -- mixxx || mixxx"`.
- **Root Cause**: `pasuspender` suspends every PulseAudio sink and source for as long as the command runs, so that a program can use ALSA directly. Here PulseAudio is the only route to the iPad's speakers and microphone.
- **Strategy**:
  Replace the line in the package step: `sed -i 's|^Exec=.*|Exec=<app> %F|' $(BUILD_DIST)/<pkg>/.../share/applications/<id>.desktop`. Check the `Exec` lines of any audio application's desktop file before packaging it.

### 8.75 `build_base` Headers Break a Build Against a Newer SDK (`swift-toolchain`)
- **Symptoms**: A recipe that compiles against another SDK than `~/cctools/SDK/iPhoneOS.sdk` (the iPhoneOS27.2 SDK of `swift-toolchain`) fails in system headers, e.g. `build_base/.../usr/include/time.h:198: error: a type specifier is required for all declarations` (`__API_AVAILABLE(macosx(...))` not understood), `sys/_types/_fd_def.h: expected function body` after `zlib.h`, or CMake reports `Host compiler appears to require libatomic` because its test program failed the same way.
- **Root Cause**: Procursus's `setup` copies 16.4-era headers into `build_base/.../include` (the target SDK's `time.h`/`unistd.h`/`spawn.h` with the iOS prohibitions stripped, a few macOS ones), ahead of the SDK on the include path; against a newer SDK they shadow its own (fact: `x11/docs/ios-wiki/sdk-availability.md`). CMake's `find_package(ZLIB)` brings that directory back too.
- **Strategy**:
  For a recipe on another SDK, keep `build_base/.../include` off the include path: empty `CMAKE_C_FLAGS`/`CMAKE_CXX_FLAGS` instead of `$(CFLAGS)`, `CMAKE_FIND_ROOT_PATH` set to that SDK alone (zlib then comes from the SDK), and only the headers of the dependencies it really uses, copied into a private directory under its work tree (`deps-include` for zstd) and passed explicitly (`-Dzstd_INCLUDE_DIR=...`, `-Dzstd_LIBRARY=...`). Libraries can still come from `build_base/.../lib` (`-L`), which shadows nothing. Headers the SDK lacks altogether may be added as a private system include directory, as `swift-toolchain` patch 0002 does for lldb.

### 8.76 A Program Cannot Start a Shell Script (`#!`) on the iPad
- **Symptoms**: A program that starts a script fails although the script runs fine from a shell: the child exits 127, or the caller reports `posix_spawn failed: No such file or directory` (`ENOENT`) or `Operation not permitted` (`EPERM`). Seen with `ioscd` launching `.desktop` targets that are scripts (crispy-doom, openttd, imv, systemsettings) and with clang running a linker wrapper script (`swift-toolchain`, `clang: error: unable to execute command: posix_spawn failed`).
- **Root Cause**: The kernel resolves a script's interpreter literally and rootless has no `/bin/sh`; Procursus programs avoid this because they link `libiosexec` (fact: `x11/docs/ios-wiki/filesystem-and-users.md`, "There is no `/bin/sh`").
- **Strategy**:
  If the caller is ours, start children through libiosexec's exec entry points (`x11/apps/iosc-desktop/src/xios-iosexec.h`, used by `ioscd` and `xios-launcher-sync`; link `-liosexec` with the rpath of 8.44). If the caller is someone else's, as when clang runs `ld`, make the helper a compiled program instead of a script (`swift-toolchain` patch 0001: `xios/ld-wrapper.c` and `xios/tool-wrapper.c`, built in the stage with `ios-clang`). Don't test this from an interactive shell: the shell's own libiosexec hides the failure; start the helper from the real caller, or from a small program that calls `posix_spawn`.

### 8.77 Configure Fails: KF6WindowSystem "could not be found because dependency X11 could not be found"
- **Symptoms**: CMake configure of a KDE package stops with `Could NOT find KF6 (missing: ... WindowSystem)` (or `KIO`, which depends on it) and `KF6WindowSystem could not be found because dependency X11 could not be found`, though `kf6-windowsystem` is built.
- **Root Cause**: `kf6-windowsystem +ios3` builds its X11 half (KWin's Xwayland). Upstream then links `X11::X11` PUBLIC and its installed config runs `find_dependency(X11)`, and ECM disables `find_package(X11)` on Apple unless `APPLE_FORCE_X11` is set.
- **Strategy**:
  Fixed at the source since `kf6-windowsystem +ios4` (owner, 2026-12-06): `ports/kwindowsystem/patches/0001` links X11 PRIVATE and keeps `find_dependency(X11)` for static builds only, so consumers configure as they did before the X11 half. A consumer that uses the X11 API (`kkeyserver_x11.h`, `netwm.h`, `KX11Extras`: kwin, xdg-desktop-portal-kde) passes `-DAPPLE_FORCE_X11=ON -DAPPLE_SUPPRESS_X11_WARNING=ON` and links X11 itself.
  Don't turn the X11 lookup on for KDE consumers in general (tried 2026-12-06 through `KF6_CMAKE_FLAGS`): each package's own `find_package(X11)` then enables its X11 code (plasma-desktop's pager failed on `xwindowtasksmodel.h`), and the public link put libX11 into a dozen Plasma libraries.

### 8.78 A Package Ships an Older Upstream Version Than Its Recipe: Stale `build_work` Tree
- **Symptoms**: the deb's version says one upstream release, the program reports an older one (`curl --version` showed `nghttp2/1.61.0` in `libnghttp2-14 1.70.0+ios1`). Found the same way, 2026-12-06: exiv2 (0.28.3 for 0.28.9), gmime (3.2.7 for 3.2.15), libpng16 (1.6.50 for 1.6.59), sqlite3 (3.52.0 for 3.53.4).
- **Root Cause**: Procursus's `EXTRACT_TAR` extracts only when `$(BUILD_WORK)/<tree>` does not exist. After a version bump, a `make <pkg>` (not `rebuild-`) that reaches setup keeps building the old tree, and PACK labels it with the new version.
- **Strategy**:
  `procursus-common-edits.py` (2026-12-06) makes `EXTRACT_TAR` record the tarball name in `<tree>/.xios-source` and wipe and re-extract a tree whose record names another tarball, with a message. `bin/sync-procursus.py` runs the common edits only on its first sync, so after changing `procursus-common-edits.py` run it yourself from the Procursus root (`python3 <jailbreak>/x11/linux-build/procursus-common-edits.py --target iphoneos-arm64-rootless --cfver 1900`), with no build running, since it can rerun setup. A tree extracted before that change has no record and is not checked: rebuild such packages with `make rebuild-<pkg>-package` after any version change, which is the rule anyway (AGENT_GUIDE section 1, Clean Rebuilds). To look for stale trees, compare a sample of files from the tarball with the tree (the 2026-12-06 scan did this for every recipe whose version string was not in its tree's configure, meson.build or CMakeLists.txt).

### 8.79 A Port Needs a Function iOS's libSystem Lacks (`pipe2`, `thrd_create`, `c16rtomb`, `wordexp`, `timer_create`, `reallocarray`, `sem_init`)
- **Symptoms**: `call to undeclared function 'pipe2'`, `'threads.h' file not found`, `'uchar.h' file not found`, `'wordexp' is unavailable: not available on iOS`, `incomplete type 'struct itimerspec'`, `use of undeclared identifier 'timer_create'`, or `sem_init` failing with ENOSYS at run time.
- **Root Cause**: These functions are absent from libSystem on iOS 16.6 (fact: `x11/docs/ios-wiki/libsystem-and-frameworks.md`; `reallocarray`, `pthread_mutex_timedlock` and `dup3` also checked absent with `dlsym` on 2026-12-06, `mkostemp` present). A newer SDK doesn't help: the 27.2 SDK declares `pipe2` as `ios(27.0)` and still has no `threads.h` or `uchar.h`.
- **Strategy**:
  Use the shared recipe `xios-compat` (owner, question 21, 2026-12-06; a library since 2.0.0, owner 2026-12-21) instead of a per-port copy. The functions are in `libxios-compat.1.dylib` (package `libxios-compat1`, install name `@rpath/libxios-compat.1.dylib`); the headers (source `x11/packages/xios-compat/include/xios-compat/`, installed to `<prefix>/include/xios-compat/`, deb `xios-compat-dev`) hold only declarations, types and constants, plus a macro from the standard name to `xios_<name>`, and ask the linker for the library themselves (`.linker_option "-lxios-compat"`, honoured only when a symbol is used). They are `xios-pipe2.h`, `xios-stdlib.h` (reallocarray), `xios-threads.h`, `xios-uchar.h`, `xios-timers.h` (struct itimerspec, timer_t, timer_create...), `xios-wordexp.h`, `xios-semaphore.h`, `xios-socket.h` (`SOCK_CLOEXEC`/`SOCK_NONBLOCK` in `socket()`/`socketpair()`, `accept4`), `xios-memfd.h` (`memfd_create` on `shm_open`: sizes once, `MAP_SHARED` only), `xios-popen.h` (8.80), and from 2.1.0 `xios-string.h` (strchrnul below iOS 18.4, memrchr, explicit_bzero), `xios-random.h` (getrandom), `xios-poll.h` (ppoll, signal mask honoured) and `std/endian.h`, `std/byteswap.h` (macros only). The umbrella `xios-compat.h` has all but the semaphore, socket, memfd and popen ones. Each turns itself off on non-Apple targets, with `XIOS_COMPAT_NATIVE_<X>` (`XIOS_COMPAT_NATIVE_TIMERS` keeps just the struct), and natively where the deployment target has the function (pipe2 from iOS 27, strchrnul from 18.4). A package whose binaries import the library gets `Depends: libxios-compat1` from PACK (common edit `xios_compat_link`). In a recipe:
  1. Add `xios-compat` to the build rule's prerequisites.
  2. Force-include only what the port needs, with the full path from the recipe variable `XIOS_COMPAT_INC`, added to the shared flags: `CFLAGS="$(CFLAGS) -include $(XIOS_COMPAT_INC)/xios-pipe2.h"`, in front of `meson` or `./configure`, or as `-DCMAKE_C_FLAGS` for CMake. Not through `c_args` in Meson's cross file, as this entry used to say: that replaces `CFLAGS` (8.81).
  3. If the sources `#include <threads.h>` or `<uchar.h>`, add `-I$(XIOS_COMPAT_INC)/std` instead of patching the includes.
  4. Take the port's own copy out of its patch series (or recipe), bump, rebuild. Check with `nm -u` that the binary imports `_xios_<name>` and not the standard name, and that the deb depends on `libxios-compat1`.
  5. Before force-including `xios-socket.h`, check that the port calls `socket()` directly: its function-like `socket(d,t,p)` macro misses a function pointer (`= socket;`, wayland) and breaks a method named `socket()` (Qt's `QSocketNotifier::socket()`, kwin: include it, then `#undef socket`).
  Models: `grim.mk` (wordexp only), `fuzzel.mk` (threads, uchar, pipe2, timers, semaphore, reallocarray), `foot.mk`, `basu.mk`. The 2026-12-22 migration of every port's copies is listed in `xios-compat-candidates.md`. Things to know: `xios-semaphore.h` renames `sem_t`, so a file that also uses `sem_open` must not include it; the emulated `pipe2` sets `O_CLOEXEC` after `pipe()` (not atomic); `xios-wordexp.h` never runs commands (`$(...)` gives `WRDE_CMDSUB`); `mtx_timedlock` polls. A shim missing from the set goes into xios-compat (`src/<name>.c`, the declaration in a header, the symbol in `src/exports.txt`) with a test in `x11/packages/xios-compat/tests/` (run `build-tests.sh`, then the binary on the iPad) rather than into another port.

### 8.80 A Program's Own Commands Do Nothing: `popen()` or a Built-In `/bin/sh`
- **Symptoms**: a program works until it runs a command itself: a pipe, filter, pager, compressor or `!cmd` gives empty output, often with no error, or fails with `No such file or directory`. Seen with `tar --zstd`, gawk's pipes, `zless`, sed's `e`, m4's `syscmd`, Python's `shell=True`, and nano and vi with `$SHELL` unset.
- **Root Cause**: rootless has no `/bin/sh`. libiosexec covers `#!` scripts (8.76) and `system()`, but not `popen()` or a program that starts `/bin/sh` by path, and `popen()` doesn't report the failure (fact: `x11/docs/ios-wiki/filesystem-and-users.md`, "There is no `/bin/sh`").
- **Strategy**:
  Fix each program, not libiosexec (owner, 2026-12-13), with two headers of `xios-compat` (8.79):
  1. Look for both causes: `nm -u <binary> | grep popen`, and `grep -rn '/bin/sh\|_PATH_BSHELL' <source>`.
  2. If upstream has a switch for the shell, use it and skip the patch (`m4.mk`: `--with-syscmd-shell`).
  3. Otherwise add `xios-compat` to the prerequisites, `$(XIOS_SHELL_CFLAGS)` to `CPPFLAGS` and `$(XIOS_SHELL_LIBS)` to `LIBS`. They name the right shell on rootless, rootful and roothide (roothide not built yet).
  4. `popen()` needs nothing since 2026-12-21 (owner: "fix this also here"): build_base's `<stdio.h>` includes `xios-popen.h`, which maps `popen`/`pclose` to libxios-compat1 and links it by itself (common edit `xios_compat_link`; `MEMO_NO_IOSEXEC` opts out); PACK adds the dependency. clang-21 on the device does the same. A package built before that date has libSystem's until it is rebuilt: `nm -u <binary>` shows `_popen` (old) or `_xios_popen` (new). Patches that include `<xios-compat/xios-popen.h>` themselves still work. For a shell path, use `XIOS_SHELL_PATH` from `xios-shell.h` as the fallback and keep `$SHELL` first where upstream reads it.
  5. Test on the iPad with `$SHELL` set and unset, and add a check to `x11/tools/nightly-updates/shell-smoke.sh`, which the nightly updater runs.
  Models: `less` (popen) and `tar` (shell path). The prefix expands where `XIOS_SHELL_PATH` is used, so a source that defines `var` or `jb` as a macro changes it: vi looked for `/extern/jb/bin/sh` until its patch read the path above that definition.

### 8.81 A Recipe Replaces the Shared Compiler Flags Instead of Adding to Them
- **Symptoms**: none at first; the package builds and runs. Its objects are compiled for another iOS version than the rest (16.5, the SDK's, instead of 16.0) and without our `-Os` and search paths. The link then warns `object file (...) was built for newer iOS version (16.5) than being linked (16.0)`, which is fatal in some projects (8.82). Code compiled for a newer iOS than the target can use functions the target lacks without any warning. Meson recipes without `--buildtype` were compiled without any optimisation: its default is a debug build, and no `-Os` came after it to override that (mutter shrank from 4.7 to 3.4 MB when fixed).
- **Root Cause**: the iOS target, SDK, optimisation and search paths are in the Procursus Makefile's `CFLAGS`, `CXXFLAGS`, `CPPFLAGS`, `LDFLAGS`, `ASFLAGS`, `DEFAULT_RUST_FLAGS` and `DEFAULT_GOLANG_FLAGS`. Each build system has its own way to drop them. Found 2026-12-19 in 35 recipes:
  - **Meson**: `c_args`, `cpp_args`, `c_link_args` or `cpp_link_args` in the cross file replace the matching variable; they aren't added to it.
  - **Make and hand-run compilers**: `make CFLAGS="-O2 -fPIC"`, or `$(CC) -dynamiclib ...` without flags. The cross compiler doesn't add a target of its own.
  - **CMake**: a project that sets `CMAKE_OSX_DEPLOYMENT_TARGET` itself (sfml 13.0, portmidi 10.9) wins over our flag. Assembler files use `CMAKE_ASM_FLAGS`, which `DEFAULT_CMAKE_FLAGS` doesn't set.
  - **Rust**: without `IPHONEOS_DEPLOYMENT_TARGET` in cargo's environment, rustc targets iOS 10.0. A `-miphoneos-version-min` link argument only marks the result.
  - **Go**: without `CGO_CFLAGS`, the C parts get `-g -O2` and no target.
- **Strategy** (owner, 2026-12-19):
  1. Add to the shared variable, don't replace it. Meson: leave the `*_args` out of the cross file and put `CFLAGS="$(CFLAGS) -include foo.h" LDFLAGS="$(LDFLAGS) -lobjc"` in front of `meson`. Objective-C takes `OBJCFLAGS`. Plain make and hand-run compilers: `CFLAGS="$(CFLAGS) -fPIC"`, `$(CC) $(CFLAGS) $(LDFLAGS) ...`.
  2. CMake: `-DCMAKE_OSX_DEPLOYMENT_TARGET=$(IPHONEOS_DEPLOYMENT_TARGET)` when the project sets its own, and `-DCMAKE_ASM_FLAGS="$(ASFLAGS)"` when it has assembler files.
  3. Rust: put `$(MEMO_DEPLOYMENT)` in cargo's environment, or use `$(DEFAULT_RUST_FLAGS)`. Go: `$(DEFAULT_GOLANG_FLAGS)`.
  4. A full override is fine when a recipe has to change most of the flags and doesn't need the rest. It must then set the essential ones itself, taken from the Makefile's variables and not typed in: `$(PLATFORM_VERSION_MIN)` (or `$(IPHONEOS_DEPLOYMENT_TARGET)`), `-arch $(MEMO_ARCH)` and `-isysroot $(TARGET_SYSROOT)`. The Mozilla recipes do this in their mozconfig. Tools that run on this machine, and wasm, must not get our flags at all.
  5. To raise the target of one package, substitute it in the shared flags, as `noctalia.mk` and `luciole.mk` do for 16.3.
  6. Change the variable in the main Makefile only if almost every package needs the flag, and with great care: it affects every rebuild.
  7. Check an object, not the program. The program's version comes from the link, so it can say 16.0 while the code inside is 16.5: `aarch64-apple-darwin-otool -l <file>.o | grep -A3 LC_BUILD_VERSION`. In Rust archives, the objects of the standard library (`core`, `std`, `compiler_builtins`, ...) always say 10.0, because rustup ships them built.
  Models: `grim.mk` (Meson, C), `swayimg.mk` (Meson, C and C++), `libgrapheme.mk` (make, with generators for this machine), `sfml.mk` (CMake), `librsvg.mk` (Rust), `nwg-look.mk` (Go).

### 8.82 Link Fails With `-fatal_warnings` Since Meson 1.12
- **Symptoms**: every file compiles, then the link stops with `ld: fatal warning(s) induced error (-fatal_warnings)` in a recipe that used to build.
- **Root Cause**: since Meson 1.12 (here from 2026-12-17), `werror=true` also makes linker warnings errors. It is a documented change, not a bug to patch in Meson. Many projects set `werror=true` in their `meson.build`, and `-Wno-error` in `CFLAGS` doesn't reach the linker.
- **Strategy**:
  1. Read the `ld: warning:` lines above the error and fix their cause. `built for newer iOS version` is 8.81.
  2. Use `-Dwerror=false` only when the warning is known to be harmless and can't be avoided, with a comment that says which warning it is.

### 8.83 A Program Crashes When a Child Exits: `epoll_pwait()` Returns Events Together With a Signal
- **Symptoms**: a program with its own epoll loop crashes now and then, mostly when a child process ends. The crash log shows a jump to address 0, or to garbage, from the event loop.
- **Root Cause**: on Linux, `epoll_pwait()` with a signal mask returns either `EINTR` or events. `epoll-shim` can run the signal handler and return events in the same call. A program that handles the signal first may free objects that the returned events still point to. In foot, SIGCHLD and the terminal's hang-up arrive together when the shell exits (36 crashes in 60 runs, none in 60 after the fix).
- **Strategy**: in the program, after running its signal handlers, return to the loop without using the events of that call. This is safe only if every descriptor is level-triggered (no `EPOLLET` or `EPOLLONESHOT`), because only those are reported again. Model: foot patch `0006-epoll-shim-signal-with-events.patch`. Look for `epoll_pwait` with a non-NULL mask in new ports.
