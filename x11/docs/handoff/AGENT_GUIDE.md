# AI Agent Guidelines & Repository Best Practices

This guide establishes the architecture, workflow invariants, and operational practices for AI agents working in this repository (specifically on the `x11/` Xios desktop and Procursus build tracks). Every agent must read and follow these rules.

Current work is tracked in `x11/docs/handoff/ROADMAP.md`. This guide holds what stays true; the roadmap holds what to do next.

---

## 0. Start Here

### Authority
- **This guide is the owner's and it wins.** The `AGENTS.md` files and most other docs under `x11/docs/` were written by the repo's original creator, who used a Docker and Mac workflow. Read them for facts about the code. Ignore their workflow instructions when they disagree with this guide: no Docker, no `x11/linux-build/run.sh`, no `build-*.sh` entry points, no `repo/debs` staging for local work.
- `x11/docs/handoff/INDEX.md` describes the creator's device (iPad7,12, `MaxsiPad.local`). The real device is in section 9.
- Add a fix strategy to section 8 only after the owner has approved it.

### The two trees
- `/home/pi/repos/jailbreak`: the source of truth, on branch `xios-work`. Recipes, controls, patches and app sources are edited here.
- `/home/pi/repos/Procursus-roothide`: the build tree. Files here are synced copies. Container-less: every tool is on the host (CachyOS).
- Target: `iphoneos-arm64-rootless`, CFVER 1900, iPadOS 16. Output goes to `build_dist/iphoneos-arm64-rootless/1900/<recipe>/`.

### The loop
```bash
# 1. Edit in jailbreak. If the package may be installed, bump its version and add the
#    changelog entry for it (section 10)
cd /home/pi/repos/jailbreak && python3 bin/sync-procursus.py /home/pi/repos/Procursus-roothide --only <pkg>
# 2. Build. Repack-only changes (control, wrapper, packaging rule):
cd /home/pi/repos/Procursus-roothide && make <pkg>-package
#    Source, patch or version changes:
cd /home/pi/repos/Procursus-roothide && make rebuild-<pkg>-package
# 3. Check the result
/home/pi/repos/jailbreak/bin/agent-inspect package <pkg>
# 4. Install from the LAN repo on the iPad and test there (sections 9 and 10)
```

### Standing rules
- Never `sudo` or `pacman` on the host. If a host tool is missing, ask the owner to install it.
- Never commit, push or publish unless asked. The worktree holds a large amount of uncommitted real work, so never reset, clean or revert anything you did not create. The publishing procedure in the root `AGENTS.md` does not apply to day-to-day work: packages reach the iPad through the LAN repo.
- **Never add or rely on `repo.maxleiter.com` as an apt source.** Its binaries have broken signatures and already damaged the owner's system once. Fetching a pinned deb from it at build time is allowed only under the exceptions in section 1.
- A package is not done until it works on the iPad. apt accepting it proves little (section 11).
- Prefer one fix at the right layer over a per-app workaround. When a problem would recur for future programs, fix the shared seam.

### Working with the owner
- The owner answers numbered questions by number, so number them and restate the item being answered. Check which item a short reply refers to before acting on it: "yes to all except 3" once removed the wrong package.
- Explain jargon plainly and say what a choice means in practice, including whether it fetches a prebuilt or builds from source. Lead with a recommendation.
- Ask only about decisions that are really the owner's. Test on the device yourself: you have root SSH.
- The owner often leaves long jobs running overnight. Keep going without them and report in the morning.
- Report honestly: what you tested, what you only inferred, what you could not test. Say so when a claim you made turns out to be wrong.
- Requests about dependencies are usually bounded: "fix the deps, skipping the noise, no need to check it's all correct" means exactly that.

### Subagents
- At most 4 parallel build workers, with a fresh agent per package to keep context small. Subagents report missing host tools to the orchestrator, which asks the owner.
- The batch build skips these legacy shim targets: `0ad`, `amethyst-ios`, `angle`, `atk`, `babl`, `gegl`, `gexiv2`, `gimp`, `krita-lager`, `libei`, `libreoffice`, `openjdk21`.

---

## 1. Native Procursus Architecture & Packaging Style

- **Standard Makefile Recipes**: Prefer integrating packages into native Procursus makefiles (`makefiles/<pkg>.mk` synced from `x11/linux-build/recipes/`) rather than creating or relying on monolithic out-of-tree shell build scripts (e.g. earlier `build-qt.sh` was completely replaced by native Procursus `qt*.mk` recipes).
- **Procursus Conventions**:
  - `<pkg>-setup`: Downloads source tarball to `$(BUILD_SOURCE)` and extracts to `$(BUILD_WORK)/<pkg>`, then applies patches via `$(call DO_PATCH,...)`.
  - `<pkg>`: Builds and installs into `$(BUILD_STAGE)/<pkg>`, writing `$(BUILD_WORK)/<pkg>/.build_complete` upon success.
  - `<pkg>-package`: Stages files into `$(BUILD_DIST)` and generates `.deb` packages using `dpkg-deb`.
  - `rebuild-<pkg>`: Whipes `$(BUILD_WORK)/<pkg>` and then calls `make <pkg>`, this way `<pkg>-setup` is called again and then the build starts.
- **Target Invocations**:
  - Always invoke `make` from within the Procursus directory (`cd /home/pi/repos/Procursus-roothide`).
  - **Never use `make -C /path/to/Procursus-roothide`**: In Procursus's `Makefile`, `BUILD_ROOT ?= $(PWD)`. Make evaluates `$(PWD)` from the calling shell's environment variable. If invoked with `make -C` while the working directory is `jailbreak`, Make will set `BUILD_ROOT=/home/pi/repos/jailbreak` and create untracked `build_*` directories in the jailbreak repo. Always use `cd /home/pi/repos/Procursus-roothide && make [rebuild-]<pkg>-package`.
  - Do **not** pass `MEMO_TARGET=iphoneos-arm64-rootless` or `MEMO_CFVER=1900` on the CLI. The common edits script already configures the default target and CoreFoundation version in `Makefile`. Use bare `make <pkg>` or `make [rebuild-]<pkg>-package`.
- **Providing Compatibility Files and Headers**:
  - Always create needed compatibility files, shims, and headers using **patches in `x11/ports/<pkg>/patches/` (recommended)**. Quilt patches apply cleanly to `$(BUILD_WORK)/<pkg>` via `$(call DO_PATCH,...)` (thanks to the sync script) during package setup and keep source trees self-contained without polluting shared directories.
  - Alternatively, in exceptional cases where a file must be external, companion files can be placed in `x11/linux-build/recipes/` to be synced to `$(BUILD_FIXES)/` in Procursus **(not recommended, but possible in rare/strange cases)**.
  - **Never place headers in `build_info/`**: `build_info/` is strictly reserved for Debian packaging metadata (`.control` files, maintainer scripts, and triggers).
- **Local Source Builds Invariant**:
  - Packages must **always be built locally from source** instead of pulled or downloaded from the remote APT repository whenever possible.
  - **Binary Exception**: The only binaries that may come from elsewhere are `default.metallib` and `Assets.car` in `com.max.xios` (they need Apple's shader and asset compilers; the app's Swift and C are built here with the Theos toolchain, and editing `Shaders.metal` fails the build, because the pinned metallib would no longer match. The Windows Metal compiler under wine is now installed, see section 13, so these should become buildable here), the `IOSCHost` and `default.metallib` payload of `xios-launcher-tools` (same reason, the rest of that package is built here) and `angle` (the OpenGL ES / Metal translation layer), which requires Apple's Metal shader compiler. That compiler is now available through wine (section 13), but no recipe uses it yet, so the pinned binaries stay until one does. The Swift toolchain's Apple runtime pieces are the last exception (owner, 2026-11-26): the `iphoneos` standard library, the `libswiftCompatibility*.a` libraries, `libclang_rt.ios.a` and the rest of `usr/lib/swift` and `usr/lib/clang/*/lib/darwin` from swift.org's macOS package, used by the host toolchain (`x11/tools/install-swift-toolchain.sh`) and shipped with the on-device one (`swift-toolchain` recipe), because they come from Apple and are not expected to need patches. The compiler itself is built here. All other packages with binaries must be built locally from source. In the case another package needs to be pulled from a remote repo, it should be unpacked and resigned with ldid as it happens with `angle` since remote repo has signing issues.
  - **Data-Only Exception**: A package with no Mach-O binaries (icon themes, typelibs) may be fetched prebuilt from the remote repo instead, using a recipe that pins its SHA-256. It needs no re-signing, and its contents must be checked for Mach-O files first.
- **Mach-O Inspection Tools (cctools)**:
  - When inspecting, disassembling, or checking load commands/headers of cross-compiled Mach-O binaries, always use the cctools cross-toolchain rather than host utilities (e.g. avoid host `llvm-objdump` or `objdump`).
  - Use `aarch64-apple-darwin-ObjectDump` (note uppercase `O` and `D`) or `aarch64-apple-darwin-otool`.
- **Target Package Probing (`cross-pkg-config`)**:
  - Never run host `pkg-config` to check target package versions, cflags, or dependencies. Host `pkg-config` probes host system directories (`/usr/lib/pkgconfig`) and returns erroneous host metadata.
  - Always use `$(BUILD_TOOLS)/cross-pkg-config` (or `/home/pi/repos/Procursus-roothide/build_tools/cross-pkg-config`) when inspecting target packages.
- **Clean Rebuilds**:
  - Never manually remove build work or stage directories (`rm -rf $(BUILD_WORK)/<pkg>`).
  - Always use `make rebuild-<pkg>-package` when re-running a package build.
- **Clean Global Environment**:
  - Never pollute the host global environment installing files to `~/.local` or similar, everything should be crated inside this repository and synced to the Procursus one with the `bin/sync-procursus.py -> ../x11/tools/sync-procursus.py` script (or by the `x11/linux-build/procursus-common-edits.py` script that the previous script automatically invokes).

- **Hand Iteration on a Very Large Package (not the clean workflow)**:
  - The clean workflow is the one above: edit the `.mk`, edit patches under `x11/ports/<pkg>/patches/`, and call `make [rebuild-]<pkg>-package`. That should stay the default, and whatever you find by hand must end up reproducible that way.
  - For a small change to a package that takes hours to rebuild (Mixxx compiles about 700 files), running its own build by hand is acceptable: `ninja -C $(BUILD_WORK)/<pkg>/build <target>`, then `DESTDIR=$(BUILD_STAGE)/<pkg> ninja -C $(BUILD_WORK)/<pkg>/build install`, then `make <pkg>-package`.
  - **The package comes from the stage.** `-package` repackages `$(BUILD_STAGE)/<pkg>` only, and the recipe's install step is skipped once `.build_complete` exists. Without the manual `install` step you ship the old binary under a new version (`mixxx` `+ios2` and `+ios3` did). Check the deb's binary size or a string you just added before installing it on the iPad.
  - **A CMake reconfigure outside `make` has no `make` environment.** Ninja re-runs CMake when a `CMakeLists.txt` changes, and anything that came from `LDFLAGS`/`CFLAGS` in `make`'s environment is lost (the `/var/jb/usr/lib` rpath was; the app then died with `dyld: Library not loaded: @rpath/libiosexec.1.dylib`). Put such settings in the recipe's cmake flags (`-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_INSTALL_RPATH=...`).
  - Edits in `build_work` are lost on `rebuild-`. Keep the source of truth somewhere that survives (Mixxx: its own branch in the owner's checkout, which the recipe clones; `x11/tools/mixxx-dev-loop.sh` is the loop).

---

## 2. Idempotence & Build Overhead Elimination

- **Parse-Time Wildcard Guards**:
  - Any host tool target, custom compiler check, or prerequisite rule must be guarded at Make parse time to avoid redundant re-execution:
    ```makefile
    ifneq ($(wildcard $(BUILD_TOOLS)/my-tool),)
    $(BUILD_TOOLS)/my-tool:
    else
    $(BUILD_TOOLS)/my-tool: package-setup
    	# build tool...
    endif
    ```
  - When the target exists on disk, Make evaluates the target in 0 seconds with zero subprocess overhead.
- **Probing Build Status**:
  - Never run wide filesystem scans (e.g. `find / -name ...` or `find build_work ...`).
  - Check a packge building/pacakgeing status calling `bin/agent-inspect package <pkg>`.

---

## 3. Makefile Recipe Command Style

- **Bash Over Inline Python**:
  - Make recipes should use standard bash commands (`mkdir`, `cp`, `sed`, `echo`, `rm`) rather than multiline inline Python snippets (`python3 -c "import ..."`), provided it does not overcomplicate the task.
  - Shell commands are easier to inspect, debug, and log during makefile execution.

---

## 4. Self-Contained Executables in `build_tools`

- **Single-File Standalone Tools**:
  - Any host executable placed in `build_tools/` must be completely self-contained.
  - **Python Tools**: Bundle multi-file Python modules into a single standalone executable using Python's built-in `python3 -m zipapp` (e.g., `build_tools/gdbus-codegen`). Do not leave loose module directories, dependency folders, or cloned source trees under `build_tools/`.
  - **Native/Shell Binaries**: Ensure scripts are standalone or statically linked to avoid broken runtime path dependencies.
- **Reuse Existing Setup**:
  - Do not re-download source tarballs to build host tools. Depend on the corresponding `-setup` target (e.g. `glib2.0-setup`) where the source tarball is already fetched and extracted into `$(BUILD_WORK)` (if the applied patches do not break host compilation).

---

## 5. Meson Cross-Compilation Nuances

- **Machine File Binary Overrides**:
  - Meson's `gnome` module (e.g. `gnome.gdbus_codegen()`, `gnome.genmarshal()`) queries the build machine's host `pkg-config` for tool paths.
  - If host `.pc` files specify an absolute path (e.g. `/usr/bin/gdbus-codegen`), Meson uses that absolute path directly and **completely bypasses `PATH`**, even if `build_tools` is prepended to `PATH`.
  - To ensure cross-compiles use our matched tools, explicitly declare tool overrides in `cross.txt` under the `[binaries]` section:
    ```ini
    [binaries]
    c = '$(CC)'
    cpp = '$(CXX)'
    pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'
    gdbus-codegen = '$(BUILD_TOOLS)/gdbus-codegen'
    ```

---

## 6. System Integrity & Synchronization

- **Sysroot Immutability**:
  - Never edit target sysroot files under `build_base/` directly by hand. Any changes made ad-hoc in `build_base` will be lost when packages are updated or re-extracted.
  - Fix build failures by patching the package recipe (`makefiles/<pkg>.mk`), port patch stack (`x11/ports/<pkg>/patches/`), or source code.
  - `build_base` should only ever receive files from `build_stage` through make. The one hand operation allowed is **removing stale files left by older runs**, and they should be removed: the goal is to keep `build_base` as clean as possible. The rule exists to stop agents hand-writing what make should produce.
- **The Sync Is Two-Way**:
  - `sync-procursus.py` pulls changes made in Procursus back into jailbreak, pushes changes made in jailbreak forward, and refuses when a file changed on both sides. Edit in jailbreak anyway.
  - Useful flags: `--only <pkg>`, `--status`, `--dry-run`, `--force-push`, `--force-pull`.
  - `x11/linux-build/tools/gen-kf6-recipes.py` overwrites recipes and controls whenever it runs, even with `--help`, and the recipes now hold hand fixes. Do not run it.
- **Common Edits Codification**:
  - Permanent toolchain adjustments, global header compatibility (e.g. ANGLE EGL headers, Darwin sysmacros), and toolchain fixes belong in `x11/linux-build/procursus-common-edits.py`.
  - Always run `python3 bin/sync-procursus.py /home/pi/repos/Procursus-roothide` to push recipe edits, common fixes, and patches to Procursus, ensuring the changes are version-controlled and reproducible.

---

## 7. Agent Tool & Interaction Discipline

- **Use Built-in File Tools**:
  - Use `read_file` instead of terminal commands (`cat`, `sed`, `head`) for reading files. This allows the AI agent to inspect files without requiring interactive user approval.
  - Use `edit_file` or `write_file` for targeted modifications.
- **Verification Responsibility**:
  - Never declare a build issue fixed without actively testing compilation.
  - When rebase or architectural changes touch multiple packages, verify that all affected packages build cleanly, not just the single package that triggered the error.
- **Host System Integrity & Missing Build Tools**:
  - The build host runs CachyOS (Arch-based rolling release).
  - Agents must **never** run `sudo` or attempt to invoke host package managers (such as `pacman`).
  - If a build tool is missing on the host:
    - We prefer installing the tool with the host package manager rather than building it from source if a specific matching version is not required (unlike tools like `gdbus-codegen` that must strictly match the target GLib version).
    - Working around missing host tools via recipe edits or patches must **not drop features** or functionality.
    - When a missing host tool is needed, subagents must notify the orchestrator agent, who will ask the user to install it on the host.

---

## 8. Consolidated Fix Strategies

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
- **Root Cause**: On Darwin/macOS/iOS, extended POSIX locale types and functions are declared in `<xlocale.h>` rather than `<locale.h>`.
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
- **Root Cause**: Upstream Xwayland glamor assumes Linux DRM/GBM. On iOS, Xwayland uses Apple ANGLE-Metal + IOSurface via `xwayland-glamor-iosurface.c`. If `gbm.pc` exists in `build_base` (from Mesa or other packages), Meson may detect GBM and mistakenly attempt to build `xwayland-glamor-gbm.c`.
- **Strategy**:
  In `meson.build`, ensure `gbm_dep` is not resolved on Darwin (`if host_machine.system() != 'darwin'`), and unconditionally set `build_iosurface = build_glamor`.

### 8.12 Darwin/Mach-O Binary Inspection Toolchain (`otool` vs `ObjectDump`)
- **Symptoms**: `ObjDump failed: unknown option` or `not a mach-o object file`.
- **Root Cause**: The LLVM/Apple cctools toolchain on the host provides specialized binaries:
  - `/home/pi/cctools/bin/aarch64-apple-darwin-ObjectDump` (capital O and D) inspects relocatable `.o` object files.
  - `/home/pi/cctools/bin/aarch64-apple-darwin-otool` (`-hv`, `-L`, `-l`) inspects dynamic libraries (`.dylib`) and executables.
- **Strategy**:
  Never use generic host `llvm-objdump` or `objdump`. Always use `aarch64-apple-darwin-otool` for `.dylib` and executables, and `aarch64-apple-darwin-ObjectDump` for relocatable object files.

### 8.13 Darwin ld64 Transitive ICU Linkage in CMake (`pkg_check_modules`)
- **Symptoms**: Undefined symbols like `ld: undefined symbol: "_u_strFromUTF8_78" in libcamel...` when linking Darwin dylibs or binaries with CMake.
- **Root Cause**: On Linux (GNU ld / lld), indirect shared library dependencies are transitively resolved if an intermediate shared library links against them. On Darwin, Apple's `ld64` is strict: every symbol referenced by an object must be resolved directly against a library passed on the link line. Upstream CMake recipes often call `pkg_check_modules(ICU icu-i18n)`, relying on `icu-i18n` to pull in `icu-uc`. When `pkg-config` outputs non-static dependencies, `libicuuc.dylib` is omitted from the link flags.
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
- **Root Cause**: iOS does not run `systemd-udevd`, Linux PAM/pwquality, or standard libcanberra audio backends.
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
- **Symptoms**: `error: use of undeclared identifier 'kIOMainPortDefault'; did you mean 'kIOMasterPortDefault'?`.
- **Root Cause**: Starting in macOS 12 / iOS 15, Apple introduced `kIOMainPortDefault` as the modern replacement name for `kIOMasterPortDefault`. Older SDK headers or cross-compilation toolchains only declare `kIOMasterPortDefault`.
- **Strategy**:
  Replace or define `kIOMainPortDefault` as `kIOMasterPortDefault`:
  ```c
  #ifndef kIOMainPortDefault
  #define kIOMainPortDefault kIOMasterPortDefault
  #endif
  ```
  Or replace occurrences in `.cpp` / `.mm` files during setup:
  ```makefile
  find $(BUILD_WORK)/<pkg>/src -name "*.cpp" -o -name "*.mm" | xargs sed -i 's|kIOMainPortDefault|kIOMasterPortDefault|g'
  ```

### 8.19 Stale Sysroot CMake Target Metadata Poisoning Across Major Upgrades
- **Symptoms**: `ld: can't link with bundle (MH_BUNDLE) only dylibs (MH_DYLIB) file '.../libqmlmetaplugin.dylib'`, or CMake errors like `set_property could not find TARGET ...` when configuring or linking downstream packages.
- **Root Cause**: When a major framework (such as Qt 6.6.3 -> 6.10.3) reorganizes plugins into shared libraries or renames/removes plugins, `$(call AFTER_BUILD,copy)` copies new staged files into `build_base` via `cp -af`. However, `cp` does not prune removed files. Stale CMake import files (e.g. `Qt6Qml/QmlPlugins/Qt6QmlMetaTargets.cmake` defining `Qt6::QmlMeta` as a bundle plugin instead of the new `Qt6QmlMeta/` package defining it as `libQt6QmlMeta.dylib`) persist in `$(BUILD_BASE)/.../lib/cmake/`. Downstream CMake configurations (`find_package(...)`) scan all `*Targets.cmake` files and load the stale target definitions, forcing the linker to link against obsolete bundles or deleted symbols.
- **Strategy**:
  When performing major version bumps across large modular frameworks (such as Qt, GNOME, or KDE), prune stale previous-version `.dylib` binaries, orphan `*Targets.cmake` / `*Config.cmake` files, and deprecated plugin bundles in `$(BUILD_BASE)` before building downstream modules. Ensure CMake target exports match the active version's stage directories.

### 8.20 Darwin Visibility Aliases (`__attribute__((alias(...)))`)
- **Symptoms**: `error: aliases are not supported on darwin` in C files generating symbol aliases (e.g. `libxfce4panel-aliasdef.c`).
- **Root Cause**: Upstream ELF-focused software uses GCC/Clang symbol aliases `__attribute__((alias("...")))` for internal symbol redirection and hidden visibility. Mach-O object format does not support symbol aliases in the same translation unit.
- **Strategy**:
  Pass `--disable-visibility` to `./configure` (or configure with `-Dvisibility=hidden` / patch the alias macro to expand to nothing or direct calls).

### 8.21 Darwin Missing `<byteswap.h>` and C11 `<threads.h>` / `<uchar.h>`
- **Symptoms**: `fatal error: 'byteswap.h' file not found`, `fatal error: 'threads.h' file not found`, or `fatal error: 'uchar.h' file not found`.
- **Root Cause**: Apple's Darwin C library / SDK does not provide glibc-specific `<byteswap.h>` or ISO C11 `<threads.h>` and `<uchar.h>`.
- **Strategy**:
  - For `<byteswap.h>`: Include `<libkern/OSByteOrder.h>` and map `bswap_16`, `bswap_32`, `bswap_64` to `OSSwapInt16`, `OSSwapInt32`, `OSSwapInt64`.
  - For `<threads.h>`: Provide a lightweight inline shim mapping `mtx_*` and `cnd_*` functions to POSIX `<pthread.h>` (`pthread_mutex_*` and `pthread_cond_*`).
  - For `<uchar.h>`: Define `typedef uint_least32_t char32_t; typedef uint_least16_t char16_t;` backed by `<stdint.h>`.

### 8.22 GNU ld `--version-script` Flags on Apple ld64
- **Symptoms**: Linker failure with `ld: unknown option: --version-script` or `ld: unknown option: -Wl,--version-script`.
- **Root Cause**: Build systems (e.g. Meson in `libwnck3`) generate ELF GNU ld linker scripts to restrict exported symbols, which Apple ld64 rejects.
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

### 8.26 Apple iOS 16 libc++ C++20 Header Gaps (`<format>`, `<ranges>`, `<memory_resource>`)
- **Symptoms**: Compilation failure in modern C++20 codebases (e.g., `kcodecs`, `kconfigwidgets`, `ktexteditor`):
  - `error: no member named 'format' in namespace 'std'`
  - `error: invalid operands to binary expression ('std::string_view' and 'std::string_view')` on `<=>`
  - `error: no member named 'keys' in namespace 'std::ranges::views'`
  - `fatal error: 'memory_resource' file not found`
- **Root Cause**: The Apple SDK libc++ targeting iOS 16 (`-miphoneos-version-min=16.0`) implements only a subset of C++20. Types such as `std::format`, `std::pmr`, `std::ranges::views::keys`, and string_view spaceship operators are either partially implemented or only available in newer runtime targets (iOS 17+ / macOS 14+).
- **Strategy**:
  - Replace `std::format(...)` with `std::snprintf()` into a local stack buffer.
  - Replace `string_view <=> string_view` with `string_view.compare(...) <=> 0`.
  - Replace `std::ranges::views::keys` with standard range/iterator loops over container keys.
  - Remove unused `#include <memory_resource>` or fallback to standard allocators (`std::allocator`).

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
- **Root Cause**: Apple's Darwin C library does not provide C11 `<uchar.h>` (`char16_t`, `char32_t`, `mbrtoc32`, `c32rtomb`) or C11 `<threads.h>` (`thrd_*`, `mtx_*`, `cnd_*`).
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
- **Root Cause**: `build_base` ships OSSP uuid (`uuid.pc`, `include/uuid.h`) under the same pkg-config name as util-linux libuuid. Code written against the util-linux API (`dependency('uuid')` + `<uuid/uuid.h>` semantics) resolves to the incompatible OSSP header and typedef.
- **Strategy**:
  Darwin's libSystem already provides the util-linux-compatible API in `<uuid/uuid.h>`. Via a port patch, on Darwin replace `dependency('uuid')` with `declare_dependency()` and include `<uuid/uuid.h>`; do not link OSSP uuid:
  ```meson
  if host_machine.system() == 'darwin'
    uuid_dep = declare_dependency()  # uuid_* live in libSystem
  else
    uuid_dep = dependency('uuid')
  endif
  ```

### 8.35 Apple iOS 16 libc++ C++23 Algorithm Gaps (`ranges::contains`, `ranges::fold_left`, `make_unique_for_overwrite`)
- **Symptoms**: `error: no member named 'contains' in namespace 'std::__1::ranges'`, `error: no member named 'fold_left' in namespace 'std::__1::ranges'`, `error: no template named 'make_unique_for_overwrite' in namespace 'std'` (e.g. `xdg-desktop-portal-kde`, Plasma 6.7).
- **Root Cause**: Plasma 6.7 compiles with `-std=gnu++23` and uses C++23 range algorithms. The iOS 16 SDK libc++ ships the `<ranges>` views (`views::zip`/`iota`/`transform` work) but not the C++23 algorithms `ranges::contains`/`ranges::fold_left`, nor `make_unique_for_overwrite`. Extends 8.26.
- **Strategy**:
  Patch via `x11/ports/<pkg>/patches/`, without dropping behaviour:
  - `std::ranges::contains(r, v[, proj])` → `std::find` / `std::any_of` over a **named local** copy of the range (never over a temporary).
  - `std::ranges::fold_left(views::transform(xs, f), init, op)` → a plain accumulate loop.
  - `std::make_unique_for_overwrite<T[]>(n)` → `std::unique_ptr<T[]>(new T[n])`.
  Grep the whole source tree for these symbols up front: ninja stops at the first failing files, so fixing them one at a time costs several rebuilds.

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
- **Root Cause**: Khronos/ANGLE `eglplatform.h` selects X11 native types only under `USE_X11` or `__unix__`. Darwin isn't `__unix__`, so it falls into the `__APPLE__` `void *` branch, and clang 15+ makes int-conversion an error.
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
- **Root Cause**: The iOS SDK defines `__APPLE__`/`__MACH__`, so the code's OS macros take the macOS branch, while the build system compiles only the Linux/Unix platform sources.
- **Strategy**:
  Compile the macOS platform sources, and exclude or guard only the AppKit, FSEvents and ApplicationServices pieces, which the iOS SDK lacks. Link `-framework Foundation -framework CoreFoundation` and `-liconv` explicitly, because iconv is a separate library in the iOS SDK.

### 8.42 Ruby 3.4 Split `erb` Out of Core Ruby (`webkitgtk-modern`)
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
- **Root Cause**: `libiosexec` is installed as `@rpath/...`. Out-of-recipe build scripts that add `-liosexec` often pass no `-rpath`.
- **Strategy**:
  Pass `-Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib` wherever `-liosexec` is linked, and check with `aarch64-apple-darwin-otool -l`.

### 8.45 GLES Links Resolve to Mesa Instead of ANGLE
- **Symptoms**: A compositor or EGL client links Mesa's `libGLESv2` from `build_base` instead of ANGLE, then fails or renders badly on the device.
- **Root Cause**: Both exist in the sysroot under the same names, and the Mesa directory comes first on the search path.
- **Strategy**:
  Put the ANGLE directory first (`-L$ANGLE_LIB` before `-L$PREFIX/lib`) or link by full path. Confirm with `otool -L`. The `iosc` and EGL shim builds do this.

### 8.46 apt Is Satisfied but dyld Is Not
- **Symptoms**: Everything installs, then a program fails with a missing library. Procursus `libtiff5` needs `libjpeg.62`, for example, and Procursus has only `libjpeg.8`.
- **Root Cause**: apt checks `Depends:` only, never what a binary links. `-undefined dynamic_lookup` hides missing symbols at link time as well. Package names also drift: `libtiff6` vs `libtiff5`, `libicu74` vs `libicu78`.
- **Strategy**:
  Scan with the tools in section 11 (`x11/tools/scan-deb-links.py`, `scan-device-links.py`). To fix: add the real dependency, rename a stale one, add `Provides:` where the library really is there (`libwebp7` provides `libwebpmux3`), or build a local recipe against the right soname (`libtiff.mk`, 4.2.0-1+ios1).

### 8.47 iOS's Default of 256 Open Files
- **Symptoms**: Unrelated errors appearing together: FreeType error 1 (cannot open resource), SQLite error 14 ("unable to open database file"), then a crash. Krita hit this at startup because it holds every font file open, and iOS exposes about 1,385 fonts to fontconfig.
- **Root Cause**: The soft `RLIMIT_NOFILE` is 256, while the hard limit is unlimited and `kern.maxfilesperproc` is 10240. Separately, VTE's `fdwalk` fails on Darwin when it derives its range from that limit (`x11/ports/vte/patches/0001-darwin-fdwalk-nofile-limit.patch`).
- **Strategy**:
  Test the theory first by running under `ulimit -n 10240`. To fix a program that really needs many descriptors, raise the limit in its launcher: `ulimit -n 10240 2>/dev/null || true`.

### 8.48 Moving a Binary Breaks Paths Relative to the Executable
- **Symptoms**: An app starts but reports missing plugins or resources that are in the package ("The Krita LittleCMS color management plugin is not installed").
- **Root Cause**: Krita looks in `applicationDirPath/../lib*/kritaplugins` and `../share/krita`. A wrapper recipe had moved the binary to `libexec/kde/`, so both lookups missed. `KRITA_PLUGIN_PATH` would only have fixed the plugins.
- **Strategy**:
  Keep the real binary next to its wrapper, e.g. `bin/krita.real` beside `bin/krita`. Before relocating any binary, grep its source for `applicationDirPath`.

### 8.49 Qt Picks Metal on a Wayland Window
- **Symptoms**: A crash in `objc_msgSend` under `QRhi::updateSwapChainProxyData`, called from `QBackingStoreRhiSupport::swapChainForWindow`, on the first flush of a window containing a `QQuickWidget`.
- **Root Cause**: Qt defaults to Metal on Apple platforms and treats the window id as a UIView. On Wayland it isn't one. Plasma avoids this because the session sets the backend, but anything started outside that environment does not.
- **Strategy**:
  Export `QSG_RHI_BACKEND=opengl` in the launcher (`krita.mk`). If this recurs for other apps, set it at a shared layer.

### 8.50 First-Run State From a Broken Run Outlives the Fix
- **Symptoms**: A fixed app still fails the same way on the same account ("You don't have any resource bundles enabled").
- **Root Cause**: A failed run wrote a bad database or config (Krita's `resourcecache.sqlite`), and the app trusts it from then on.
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
  The iOS 16.5 SDK ships libc++ 15, which has no `<expected>`, and WTF includes it unconditionally. `setup-webkit-libcxx.sh` installs libc++ 23 headers privately for WebKit only. It still links the system `libc++.1.dylib`, and availability annotations stay on, so anything needing a newer runtime fails at compile time, not on the device. CMake 4 also fixes a target's naming style when `add_library` runs, so port patch `0040` sets `APPLE` around `add_library` to get Mach-O dylib names. Details are in `x11/docs/webkitgtk-toolchain-plan.md`, section 15.

### 8.55 `std::pmr` in Code That's Actually Used (`kate`, `kwrite`)
- **Symptoms**: `fatal error: 'memory_resource' file not found` where the header can't simply be removed, because the code really uses `std::pmr` containers.
- **Root Cause**: The iOS 16 SDK's libc++ has no `<memory_resource>`. Extends 8.26, which covers the unused-include case.
- **Strategy**:
  Replace the `std::pmr` containers with ordinary ones in a port patch (`x11/ports/kate/patches/0001-ios16-replace-pmr-with-std-allocator.patch`). It's a performance detail, so behaviour doesn't change.

### 8.56 libffi Closures: Remap a Dylib's Whole `__TEXT`
- **Symptoms**: SIGBUS (`EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE`) with the PC in a `mapped file` region marked `r--`, one frame above GLib or libffi, whenever a closure runs. GJS callbacks and Python `ctypes` callbacks crash, as root too. Re-signing doesn't help.
- **Root Cause**: iOS won't make a single remapped code page executable: `vm_remap` reports `r-x`, but the page is mapped `r--`, and `vm_protect` is refused. `mmap` of the signed file gives `r--` and `MAP_JIT` is refused. Remapping a dylib's entire `__TEXT` does stay executable. See libffi PR #621.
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
- **Root Cause**: `/var/jb/tmp` is sticky: anyone can create files, but only the file's owner, the directory's owner or root can delete or rename them. So `mobile` can't replace what a root session left. dbus-daemon admits only its own uid, so a root bus can't serve `mobile`'s apps. iosc must hand its Wayland socket to `mobile`.
- **Strategy**:
  Drop privileges once, with `xios-user-shell <cmd>`, and never per app. While still root, the launcher removes leftovers `mobile` must recreate, or chowns files `mobile` must rewrite in place. Open logs in the root parent and let children inherit them, and don't reopen them by path as `mobile`. When a check on uid no longer identifies a trusted peer, identify it by its executable (`peer_is_input_proxy` in `xios_input_socket.c`) rather than removing the check.

### 8.60 Hang in `glClientWaitSync` on ANGLE/Metal
- **Symptoms**: An app freezes with no CPU use, the main thread in `glClientWaitSync` under `rx::mtl::CommandQueue::waitUntilSerialCompleted`. Console froze this way when its last tab closed, because libadwaita renders a thumbnail off screen.
- **Root Cause**: An infinite wait with flags `0` on a fence that was never flushed. A normal frame is flushed by its buffer swap, but an off-screen render has none.
- **Strategy**:
  Pass `GL_SYNC_FLUSH_COMMANDS_BIT` when waiting (`x11/ports/gtk4/patches/0003-gskglframe-flush-before-waiting-on-fence.patch`). To diagnose an app that looks hung, attach with `lldb` on the device and read `thread backtrace all`.

### 8.61 SVG Icons Blurry or Missing: `gdk-pixbuf` Loaders Not Registered
- **Symptoms**: GTK and GNOME Shell icons look low-res or fall back, with no error. `GdkPixbuf.Pixbuf.get_formats()` lists only built-in formats, with no `svg`. Qt apps look fine because Qt has its own SVG support.
- **Root Cause**: Optional loaders register through `lib/gdk-pixbuf-2.0/2.10.0/loaders.cache`, which `librsvg2-common`'s postinst writes with `gdk-pixbuf-query-loaders`. That tool shipped only in `-dev`, and the postinst skips quietly when it's missing.
- **Strategy**:
  Ship the tool in `libgdk-pixbuf-2.0-0` and make `librsvg2-common` depend on that version. Check with `loaders.cache` on the device and a load of an SVG at a large size. In general, read what a maintainer script's `command -v` guard skips: it can hide a package that never does its job.

### 8.62 Upstream Meson Skips Desktop Files on Darwin
- **Symptoms**: An app is installed and runs from a shell, but no launcher shows it. Its deb has no `.desktop` file, and neither does `build_stage`. `gnome-text-editor` did this.
- **Root Cause**: Upstream wraps its desktop data in `if host_machine.system() not in ['windows', 'darwin']`, because macOS doesn't use them. An iOS target counts as Darwin.
- **Strategy**:
  Patch that condition in the port so the block runs (`x11/ports/gnome-text-editor/patches/0002-ios-install-desktop-file.patch`). To find others, list GUI debs with no `.desktop` file. Don't hand-write the entry: the patch keeps upstream's translations.

### 8.63 GPU Buffers in KWin Without dmabuf
- **Symptoms**: A KWin feature takes focus or runs but draws nothing, with `QRhiGles2: Failed to create temporary context` or `Failed to create RHI`. Or a crash on a null `drmDevice()`, or a null `dmabufAttributes()`.
- **Root Cause**: Upstream assumes a DRM device and dmabufs. iOS has neither, so `drmDevice()` is null, and `RenderDevice` has none. The original port cut whatever hit this, which is how Qt Quick inside KWin lost its OpenGL context.
- **Strategy**:
  Use the IOSurface route the compositor's own output already uses, in `kwin-ios-gpu/iosc_gpu_support.h` and `kwin-ios-gpu-backend.sh` ("Qt Quick inside KWin"):
  - Allocate with `ioscGpuAllocator()` in format `DRM_FORMAT_ARGB8888`, modifier `DRM_FORMAT_MOD_LINEAR`. It accepts nothing else. Don't take formats from the EGL display: ANGLE has no dmabuf queries, so the list is empty.
  - Import with `importIoscBufferAsTexture()`.
  - **Turn off upstream's vertical flips.** IOSurface textures are GL origin, while dmabuf textures carry a FlipY content transform. Keep a flip and the content is upside down.
  - **Flush explicitly with `glFlush()`.** ANGLE has no native fences, so `EGLNativeFence` does nothing, including the flush upstream relies on it for.
  - Add `KWIN_EXPORT` to any helper used from outside libkwin, such as the QPA plugin.

### 8.64 KDE Settings Apply Only After a Restart: KConfig Built Without D-Bus
- **Symptoms**: A System Settings page saves its file, but running programs, KWin included, don't react until they restart. The keyboard page's Apply changed nothing live.
- **Root Cause**: KConfig tells other processes about a change over D-Bus, and only when built with `USE_DBUS=ON`. Upstream turns it off on Apple platforms, and an iOS target counts as Apple. Nothing fails: the notification code simply isn't compiled.
- **Strategy**:
  Pass `-DUSE_DBUS=ON` in `x11/linux-build/recipes/kconfig.mk`. Check other KDE frameworks for the same `if (APPLE)` default when a cross-process signal never arrives.

### 8.65 Slow Icon Lookups: No `icon-theme.cache`
- **Symptoms**: Anything that shows many icons stalls the first time, with high CPU and no error. KRunner and the launcher's search paused 1 to 2 s on the first key.
- **Root Cause**: Without `icon-theme.cache`, Qt finds each icon by checking files directory by directory, and Breeze has about 54,000 files. The tool that writes the cache, `gtk-update-icon-cache`, was never installed, and the scripts that call it check with `command -v` and skip quietly.
- **Strategy**:
  Ship the tool in its own `gtk-update-icon-cache` package, with a trigger on `share/icons` and a postinst that rebuilds the cache of every theme with an `index.theme` (`x11/linux-build/build_info/gtk-update-icon-cache.*`). The cache counts only if it's newer than the theme's directories, so rebuild it after any icon change. `KIconLoader` ignores this cache; `x11/ports/kiconthemes/patches/0001` gives it cached directory listings instead.

### 8.66 Qt Finds No Desktop Files: Empty `ApplicationsLocation` on iOS
- **Symptoms**: KWin shows the Wayland logo for GTK windows in the switcher and Overview, and anything else in Qt that looks up a `.desktop` file finds nothing, with no error. Qt apps look fine because they send their own window icon.
- **Root Cause**: Qt's UIKit build (`qstandardpaths_mac.mm`) returns an empty path for `QStandardPaths::ApplicationsLocation`, so `locate()` never searches `share/applications`. KWin reads a GTK window's icon from its desktop file this way, since GTK4 doesn't send one.
- **Strategy**:
  Port patch `x11/ports/qtbase/patches/0003-ios-applications-location.patch` maps it to `Application Support/applications` (the KDE session links it to `/var/jb/usr/share/applications`) and also searches `<Qt prefix>/share/applications`. When another Qt location acts empty on iOS, check that file's UIKit branch first.

### 8.67 D-Bus Services That Point at Missing Programs: ECM `.app` Bundles
- **Symptoms**: Something KDE starts over D-Bus never appears, with no error on screen. Log Out from the KDE menu did nothing because `org.kde.LogoutPrompt` couldn't start. The bus log says the service's program doesn't exist.
- **Root Cause**: ECM builds KDE executables as `.app` bundles on Apple platforms, an iOS target included, so `bin/<tool>` or `libexec/<tool>` becomes `Applications/KDE/<tool>.app/<tool>`. The D-Bus `.service` files (and desktop files) still name the Linux path in `Exec=`.
- **Strategy**:
  Link each bundled tool back to the path its service names, in the package rule (`plasma-workspace-ios-package-fixes.sh` links every bundled tool in `bin` and `libexec`; `knighttime.mk` links its daemon). To find others, read every `Exec=` in `share/dbus-1/services` and `share/applications` of a deb and check the path exists in it.

### 8.68 Apps Started by D-Bus Crash on Their First Frame: Missing Qt Render Settings
- **Symptoms**: A Qt Quick program started by D-Bus activation crashes on its first frame (`QRhi::updateSwapChainProxyData`), while the same program started from a shell works. The logout dialog did this.
- **Root Cause**: The session bus starts services with the bus's own environment, not the session's. Without `QSG_RHI_BACKEND=opengl` and the Wayland buffer settings, Qt Quick picks Metal on Apple platforms, and Metal can't draw into these Wayland windows.
- **Strategy**:
  Pass the Qt render variables to `dbus-update-activation-environment` together with `WAYLAND_DISPLAY`, before anything can be activated (`run-kde-plasma.sh`). When adding a variable a Qt app needs to run here, add it to that list too.

### 8.69 Reading the iOS Pasteboard: Not From the App, and Entitlements for Tools
- **Symptoms**: The Xios app shows "Allow Paste" for every copy made in another app, and nothing pastes even after Allow. A command-line tool (`pbpaste`) prints `(null)`, triggers a prompt naming pids, or `pbcopy` logs `pasteboard name com.apple.UIKit.pboard.general is not valid`.
- **Root Cause**: On iPadOS 16 UIKit stages another process's copy in the reader's container tmp, and the app's sandbox refuses that write (`Xios(<pid>) deny(1) file-write-create .../tmp/CoordinatedZipFile*` in `icli log syslog`). The read returns nil. No sandbox exception entitlement lifted it, including the exact path. Unsandboxed tools work, but need `com.apple.Pasteboard.background-access` to write and `com.apple.Pasteboard.paste-unchecked` to read without a prompt. A UIKit write is also asynchronous: a tool that exits right after it stores nothing.
- **Strategy**:
  The app only writes (`ClipboardLink`, `readsPasteboard = false`) and tags its items `com.max.xios.from-desktop`. Reads happen in `xios-clipboard-bridge --ios` (`wayland/xios-pasteboard.m`, `xios-clipboard-bridge-ent.xml`), which skips tagged items. A tool that writes reads `changeCount` before exiting (`ports/pasteboard-utils/patches/0001`). A long-running reader must spin its run loop (`CFRunLoopRunInMode(..., 0, true)`) or `changeCount` never changes.

### 8.70 Installing `iosc` Breaks Desktops Already Running
- **Symptoms**: After installing an `iosc` package, a desktop that was already running shows black. iosc's log repeats `xios: app client attached` and `client fd=N dropped` about twice a second, and its status says `no display clock from the app`. Older app builds behave the same, so it isn't the app.
- **Root Cause**: The package restarts the `xios-metal-event-broker` LaunchDaemon. A running compositor registered its GPU fence with the old broker, so the app's fence import fails and the app drops the connection (invariant 10).
- **Strategy**:
  After installing `iosc`, start a new desktop instead of reattaching the old one. Before installing, check whether the owner has a desktop open.

### 8.71 The Single-Quoted Block in `run-kde-plasma.sh`
- **Symptoms**: A KDE desktop starts KWin but no `plasmashell`, `kde-plasma-<slot>.log` doesn't exist, and helpers meant to run as `mobile` run as root. `bash -n` passes.
- **Root Cause**: About 330 lines of `run-kde-plasma.sh` are one `bash -lc '...'` string passed to the session as `mobile`. An apostrophe in a comment there ("KWin's") ends the string early; the rest still parses, so nothing reports an error. Variables reach that block only through the `env` list before it.
- **Strategy**:
  Never write an apostrophe between `bash -lc '` and the closing `' >"$KDE_LOG"`. Count the single quotes in that range after an edit: it should be exactly the opening and the closing one. Pass new variables through the `env` list, as `IOS_INPUTD_BIN` and `CLIPBOARD_BRIDGE_BIN` are.

### 8.72 A Qt OpenGL App Says "EGL not available" and Falls Back to No GL
- **Symptoms**: A Qt program that draws with OpenGL (`QOpenGLWidget`, Qt Quick) prints `qt.qpa.wayland: EGL not available`, then runs without GL. Mixxx logged `Initializing without OpenGL` and showed a "Direct rendering is not enabled" box. Plasma's own Qt programs on the same desktop are fine.
- **Root Cause**: Three things must hold for the process that creates the GL display, and a hand-started or newly packaged app misses some of them. (1) It is signed with the GPU client entitlements, not `general.xml`: without `iosc-gpu-client-ent.xml` ANGLE answers `EGL_NO_DISPLAY` (`docs/qtwayland-angle-iosurface.md`), and this was the step that fixed Mixxx. (2) ANGLE's `libEGL` (the iosc shim) is found before Mesa's, which cannot make a Wayland display (8.45). The session exports `DYLD_LIBRARY_PATH=/var/jb/usr/lib:/var/jb/lib/angle`; Mixxx had it set during the fix but was not tested without it. (3) Qt is told to use the Wayland EGL path and the OpenGL backend (8.49). ANGLE also allows only one Metal display per process.
- **Strategy**:
  Sign with `$(call SIGN,<pkg>,iosc-gpu-client-ent.xml,,,nogeneral)` and ship a wrapper that exports `QT_QPA_PLATFORM=wayland-egl`, `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION=wayland-egl`, `QSG_RHI_BACKEND=opengl`, `DYLD_LIBRARY_PATH` with `/var/jb/lib/angle`, and `ulimit -n 10240` (8.47). The real binary keeps its place next to `../share/<app>` as `<app>.real`: `krita.mk` and `mixxx.mk` are the pattern. To check a run, use `QT_LOGGING_RULES=qt.qpa.wayland=true`: a working start logs `iosc_egl: bound iosc_iosurface on wl_display=...` and `iosc_egl: window surface ... IOSurface buffers`.

### 8.73 A Desktop Qt App Takes the UIKit or macOS Paths: `Q_OS_IOS`, `__APPLE__` and `QStandardPaths`
- **Symptoms**: A Linux-style Qt application behaves like an iOS or macOS one: it references AVAudioSession or idle-timer functions at link time, uses the native menu bar and the macOS sandbox code, and its default user folders (Music, Documents) and file dialogs open in `/var/mobile/...`, outside the `/var/jb` prefix the session lives in. A Qt file dialog whose start directory does not exist falls back to `/var/mobile/Documents`, which looks like the app ignoring its own default.
- **Root Cause**: The toolchain is a Darwin triple. The compiler always defines `__APPLE__`, Qt defines `Q_OS_IOS` for any iOS target whatever the platform plugin is, and CMake sets `APPLE`. So every platform check in an app takes its iOS or macOS branch even though the session is Wayland on PulseAudio. Separately, Qt's UIKit `QStandardPaths` (`qstandardpaths_mac.mm`, the file 8.66 patches) takes the user directories from the OS, not from `$HOME` (seen for Documents; the other locations were not each checked).
- **Strategy**:
  Per application (what Mixxx's `ios-desktop` branch does; its own standard-paths helper is gone now that the Qt fix below is in): a build option that hides `APPLE` and `IOS` from the app's CMake so its Linux branches apply, plus app-level macros that replace `Q_OS_IOS` and `__APPLE__` for behaviour (menu bar, sandbox, vsync, key handling, default API). Keep the real `__APPLE__` where it describes the platform (`.dylib` library names, the Darwin hidapi API). Map the standard locations to `$HOME` with one helper, and create the default folders (`~/Music`) before showing a chooser. The Qt-wide fix is in: `x11/ports/qtbase/patches/0004-ios-user-folders-under-home.patch` (`qt6-base 6.10.3-2+ios5`) puts Documents, Music, Movies, Pictures, Downloads, Desktop, Public and Templates under `$HOME` for every Qt app. Config, data and cache locations still come from the OS paths (the KDE session depends on them). Only `qtbase` had to be rebuilt: the change is inside `libQt6Core` and the ABI is the same.

### 8.74 A Stock Launcher Wraps the App in `pasuspender`
- **Symptoms**: Expected, not observed: audio from other programs, or from the app itself, stops while the app runs, because the `xios` sink is suspended. The app's upstream `.desktop` file (Mixxx) has `Exec=sh -c "pasuspender -- mixxx || mixxx"`.
- **Root Cause**: `pasuspender` suspends every PulseAudio sink and source for as long as the command runs, so that a program can use ALSA directly. Here PulseAudio is the only route to the iPad's speakers and microphone.
- **Strategy**:
  Replace the line in the package step: `sed -i 's|^Exec=.*|Exec=<app> %F|' $(BUILD_DIST)/<pkg>/.../share/applications/<id>.desktop`. Check the `Exec` lines of any audio application's desktop file before packaging it.

### 8.75 `build_base` Headers Break a Build Against a Newer SDK (`swift-toolchain`)
- **Symptoms**: A recipe that compiles against another SDK than `~/cctools/SDK/iPhoneOS.sdk` (the iPhoneOS27.2 SDK of `swift-toolchain`) fails in system headers, e.g. `build_base/.../usr/include/time.h:198: error: a type specifier is required for all declarations` (`__API_AVAILABLE(macosx(...))` not understood), `sys/_types/_fd_def.h: expected function body` after `zlib.h`, or CMake reports `Host compiler appears to require libatomic` because its test program failed the same way.
- **Root Cause**: Procursus's `setup` copies macOS libc headers (`time.h`, `unistd.h`, `spawn.h`, `sys/*`, `mach/*`, ...) into `build_base/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include` to fill gaps in the 16.4 SDK, and the default `CFLAGS` put that directory before the SDK. Against a newer SDK they shadow its own headers and the two sets disagree. CMake finds dependencies there too: `zlib`'s `find_package` returned `build_base`'s include dir and so brought the whole directory back.
- **Strategy**:
  For a recipe on another SDK, keep `build_base/.../include` off the include path: empty `CMAKE_C_FLAGS`/`CMAKE_CXX_FLAGS` instead of `$(CFLAGS)`, `CMAKE_FIND_ROOT_PATH` set to that SDK alone (zlib then comes from the SDK), and only the headers of the dependencies it really uses, copied into a private directory under its work tree (`deps-include` for zstd) and passed explicitly (`-Dzstd_INCLUDE_DIR=...`, `-Dzstd_LIBRARY=...`). Libraries can still come from `build_base/.../lib` (`-L`), which shadows nothing. Headers the SDK lacks altogether may be added as a private system include directory, as `swift-toolchain` patch 0002 does for lldb.

### 8.76 A Program Cannot Start a Shell Script (`#!`) on the iPad
- **Symptoms**: A program that starts a script fails although the script runs fine from a shell: the child exits 127, or the caller reports `posix_spawn failed: No such file or directory` (`ENOENT`) or `Operation not permitted` (`EPERM`). Seen with `ioscd` launching `.desktop` targets that are scripts (crispy-doom, openttd, imv, systemsettings) and with clang running a linker wrapper script (`swift-toolchain`, `clang: error: unable to execute command: posix_spawn failed`).
- **Root Cause**: The kernel resolves a script's interpreter literally. Rootless has no `/bin/sh`, only `/var/jb/bin/sh`, so `#!/bin/sh` gives `ENOENT`; and even `#!/var/jb/bin/sh` gives `EPERM` when the caller spawns the script directly. Procursus's shells and tools never see this because they link `libiosexec`, which reads the shebang itself and runs the interpreter from the prefix (`SHEBANG_REDIRECT_PATH=/var/jb`). Programs built with the stock SDK, or with their own toolchain (clang, swiftc, anything not linked with `-liosexec`), call the kernel directly.
- **Strategy**:
  If the caller is ours, start children through libiosexec's exec entry points (`x11/apps/iosc-desktop/src/xios-iosexec.h`, used by `ioscd` and `xios-launcher-sync`; link `-liosexec` with the rpath of 8.44). If the caller is someone else's, as when clang runs `ld`, make the helper a compiled program instead of a script (`swift-toolchain` patch 0001: `xios/ld-wrapper.c` and `xios/tool-wrapper.c`, built in the stage with `ios-clang`). Don't test this from an interactive shell: the shell's own libiosexec hides the failure; start the helper from the real caller, or from a small program that calls `posix_spawn`.

---

## 9. The Device and How to Test on It

### Device
- iPad13,16 (iPad Air 5, M1), iOS 16.6, Dopamine rootless, display 2360x1640 at 60 Hz (logical 1180x820).
- SSH by key, no password: `root@<ip>` and `mobile@<ip>`. Use `-o BatchMode=yes -o ConnectTimeout=8`.
- **The IP changes with the network.** At home it's 192.168.1.8. If you get `No route to host`, ask the owner for the current address, and update `THEOS_DEVICE_IP` in the gitignored `device.env`, which `x11/bin/xios-device` reads.
- `/var/jb/tmp` is a symlink to `/private/var/tmp` (`xios-tmp-link`, from `xios-session`), which iOS empties at every boot: logs and test files there don't survive a reboot. A program signed with the GPU entitlements (`iosc-gpu-client-ent.xml`) is killed when run from it, so test binaries go in `/var/jb/var/mobile/tmp` (owner, 2026-11-29). Nothing cleans that directory: delete each binary as soon as it is no longer needed.
- The device has no `pkill`, `pgrep`, `ping` or `gapplication`. Use `ps ax | grep` and `kill`. It does have `grim`, `otool`, `ldid`, `dpkg` and `apt`.
- **Restarting things on the iPad is always safe while working on this repo** (owner, 2026-11-14): stopping or restarting sessions, the Xios app, `iosc`, Krita and other apps, and installing packages that restart daemons need no permission. Still look at `ps` first so you know what you are ending, and say what you restarted. Several desktops can run side by side as slots, which affects both behaviour and performance results.

### Tools
- `x11/bin/xios-device`: `doctor`, `status`, `session`, `app`, `input`, `shot`, `collect`, `foreground`. See `x11/docs/device-testing.md`.
- `x11/bin/xios-kde-smoke` and `x11/bin/xios-profile-session <preset>` (CPU, logs and a screenshot as an evidence bundle).
- On the device: `xios-session kde|stop|stop all|app <name>`.

### Screenshot of the running desktop
```bash
ssh root@<ip> 'XDG_RUNTIME_DIR=/var/jb/tmp/xios-kde-runtime WAYLAND_DISPLAY=wayland-0 grim -t png /var/jb/tmp/x.png'
scp root@<ip>:/var/jb/tmp/x.png <scratch>/x.png
```
Look at the image. A live process doesn't prove a window drew, and a window doesn't prove it's the one you meant.

### Running something inside the KDE session
```bash
R=/var/jb/tmp/xios-kde-runtime
export XDG_RUNTIME_DIR=$R WAYLAND_DISPLAY=kwin-ios-test QT_QPA_PLATFORM=wayland DBUS_SESSION_BUS_ADDRESS=unix:path=$R/kde-session-bus
```
`wayland-0` is iosc and `kwin-ios-test` is KWin nested in it. Screenshots go through the first, KDE apps connect to the second. Prefix commands with `export PATH=/var/jb/usr/local/bin:/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin:$PATH`.

### Injected input
`xios-device input` and `iosc-input-test` use **physical framebuffer pixels**, not logical points (the screen is 2360x1640, so take coordinates from a screenshot). A press grabs whatever is under it, so start a drag on the control you're testing.

### Testing audio without listening (owner's method, 2026-11-15)
Play on the `xios` sink and record it back, then analyse the recording on the host. The owner can hear the iPad, but an autonomous, quantitative test beats asking them to listen. Tools are in `x11/tools/audio-probe/`: `build.sh` (cross-builds and signs `audio-probe` against the staged `portaudio`), `audio-probe.c` (commands in its header comment) and `analyze-tone.py`.
```bash
x11/tools/audio-probe/build.sh <scratch>; scp <scratch>/audio-probe root@<ip>:/var/jb/tmp/
# on the iPad, as mobile (what a desktop app is), with PULSE_SERVER=unix:/var/jb/tmp/pulse/native
./audio-probe play xios 10 256 10          # tone: seconds, frames/buffer, suggested latency ms
parec -d xios.monitor --format=s16le --rate=48000 --channels=2 --raw > mon.raw   # then: analyze-tone.py mon.raw 2
./audio-probe rt xios_mic 20 256 10 1.0    # click round trip, over the air; rt xios.monitor for the digital path
```
- **Two taps.** `xios.monitor` records the sink digitally, so it proves the app, PortAudio and PulseAudio path (a clean tone has 84 dB tone-to-other and no phase jumps) but not `xios-audiod`, RemoteIO or the hardware. `xios_mic` records over the air through the speaker and covers the whole chain, with about 35 dB tone-to-other.
- **The mic needs about 2.2 s to deliver its first sample** after the first reader opens it. Keep `parec -d xios_mic ... > /dev/null` running and wait 4 s before measuring, or the start of a recording is silent and looks like dropouts.
- **`rt` uses two streams on purpose.** One PortAudio duplex stream across two PulseAudio devices (a sink and a source) makes the host call back at twice real time (96,000 frames/s), which silently distorts any timing taken from frame counters. Check `frames/s` against 48000 in any new probe.
- **Ring depth decides the latency, and it changes on every start.** `xios-audiod` stops its RemoteIO unit 5 s after the last audio and, on the next audio, keeps up to 250 ms of start-up backlog that never drains. Read it with `kill -USR1 <xios-audiod pid>` then `tail /var/jb/tmp/xios-audiod.log` (`client 0 ring depth ...`), and quote it with any latency figure. After installing `xios-audio-server`, kill the old `xios-audiod` and run `. /var/jb/etc/profile.d/xios-audio.sh; xios_audio_start`.
- **The iOS RemoteIO host in PortAudio opens, runs callbacks and is silent** in a plain process (the mic heard nothing); `portaudio` builds without it.
- **Count frames per render call, not `IOBufferDuration`.** `kill -USR1` the daemon twice and divide the `render_frames` delta by the `render_calls` delta (256 = 5.3 ms, 1024 = 21 ms). While the mic is active the hardware buffer is shared with `xios-mediad` and goes back to 1024. The same dump prints `underruns` (also counted for 100 ms after a stream ends, so diff two dumps taken inside one stream). `rt` pairs each detection with the latest click sent and reports clicks it never heard; the first click after a cold start is normally lost.
- `rio` (same folder) plays clicks straight through RemoteIO from a plain process, and `audio-probe detect xios_mic` prints when it hears them (same monotonic clock): use the pair to price a route that bypasses PulseAudio.
- Reference numbers after the 2026-11-15 latency work, 128-frame buffers, 5 ms suggested: sink to `xios.monitor` 6-10 ms; over the air 76 ms median (256/10: 88 ms); 0 underruns in 60 s steady, idle or under 8 CPU burners; direct RemoteIO to mic 40 ms.

### Logs and crash reports (`/var/jb/tmp/` unless noted)
- `kde-plasma.log`, `iosc.log`, `iosc-<slot>.log`, `ioscd.log`, `ioscd-client.log`, `xios-session.log`, `xios-session-client.log`.
- `xios-status.d/iosc.status` reports pacing, e.g. `vblank fps=60 range=30-60`. `event-loop (no display clock from the app)` means that compositor isn't on screen.
- `xios-geom.txt` has the screen geometry. `xios-session-status.json` has the session state.
- Crashes: `/var/mobile/Library/Logs/CrashReporter/<proc>-<date>.ips`. The first line is a JSON header and the rest is one JSON document. For the stack, parse it: `threads[faultingThread].frames`, with each frame's `imageIndex` pointing into `usedImages`.
- Noise to ignore:
  - `kwin_wayland` aborting in `QMessageLogger::fatal` from the event loop usually means iosc went away, typically during a stop.
  - An app aborting in `createPlatformIntegration` was started with no reachable display.
  - `timeout-*.ips` come from the `timeout` command killing something.
  - `--version` runs of KDE apps crash without a display.

### Host shell notes
- The agent shell is zsh: an unmatched glob is an error, and `===` needs quoting. Write longer scripts to a file and run them with `bash file`. Pipe device scripts in with `ssh ... sh < file`.
- `pkill -f <string>` can kill the shell running it, because its own command line matches.
- A wait loop such as `until ! pgrep -f "make foo"; do sleep 10; done` never ends, because the loop's own shell command line contains the pattern. Wait on something else: a marker the job writes (`until grep -q '^DONE' job.log`), or `ps ax | grep "[m]ake foo"` run from a different command line than the one you are matching.
- The harness's safety check refuses `rm` commands it can't resolve (a shell variable in the path) and heredocs containing make's `$(...)`. Use literal paths and edit recipes with the file edit tool. If a removal is refused, don't work around it: tell the owner what you wanted to delete.

---

## 10. Serving Packages to the iPad

- `python3 bin/serve-lan-repo.py` from the jailbreak root indexes the newest debs in `build_dist` and serves them on port 8080. It rebuilds the index when debs change (0.24s warm, 39s cold, cached in `.index-cache.json`), so wait about 15 seconds after a build before `apt-get update`. To keep it running: `setsid nohup python3 -u bin/serve-lan-repo.py > <scratch>/server.log 2>&1 &`.
- `--device <ip>` writes the apt source and pin on the iPad over SSH (default 192.168.1.8), and `--remove-device` removes them. The pin is `/var/jb/etc/apt/preferences.d/lan-repo` at priority 1005. **The source contains the host's IP, so rerun `--device` after a network change.** The host's Wi-Fi is `wlan0`, usually 1-3 MB/s.
- Install non-interactively on the iPad:
  ```bash
  export PATH=/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:$PATH DEBIAN_FRONTEND=noninteractive
  apt-get update && apt-get install -y <pkg>
  ```
- **Packages are installed on the iPad, so bump on every rebuild with changed bytes or control data**, otherwise apt ignores it: `+iosN` for upstream packages, `-N` for the repo's own (`xios-*`, `iosc`). `DEB_<PKG>_V` in the recipe holds it. If a dependent pins a version, bump that too (`kate` needs `kwrite (>= ...)`).
- **Every bump gets a changelog entry, in the same change.** The entry goes at the top of `build_info/<deb>.changelog` (the main deb of the recipe: `libsdl3-0`, not `libsdl3-dev`; create the file if it is missing). `PACK` ships it as `/var/jb/usr/share/doc/<deb>/changelog.Debian.gz`, where `apt changelog` looks. Hand-written Debian format, newest first:
  ```
  <deb> (<deb version>) iphoneos-arm64-rootless; urgency=medium

    * What changed and why, one bullet per change; what was tested.

   -- Xios <root@localhost>  Mon, 23 Nov 2026 22:00:00 +0100
  ```
  Write only what you did or tested, or what a commit or the roadmap records, not a history from memory. If earlier versions have no entry, say so instead of guessing them. **`PACK` fails** when the file's first version is not the deb's (`ERROR: <deb>.changelog starts at X but the deb is Y`), and prints `WARNING: no build_info/<deb>.changelog` when there is none (not for `-dev`, `-dbg`, `-doc`). The hook is in `procursus-common-edits.py`, inside `PACK` after its wipe of `share/doc`, so a recipe can't copy the file there itself. The roadmap keeps the investigation notes, the changelog the per-version list. **Sileo does not read this file.** Its Changelog tab comes from the package's `SileoDepiction` JSON (Owngoal's iGhostVT is the reference: a `DepictionTabView` with a "Changelog" tab, one `DepictionLayerView` plus markdown per version). `bin/serve-lan-repo.py` therefore reads `changelog.Debian.gz` out of each indexed deb, writes `depictions/<pkg>.json` in the repo directory and adds a `SileoDepiction:` line to the package's index entry, so the file above is what Sileo shows from the LAN repo (checked on the iPad 2026-11-23 with `btop`). A server started before that change keeps writing the old index until it is restarted.
- Old debs stay beside new ones in `build_dist/<pkg>/`. They do no harm because apt takes the newest, but delete them when convenient to keep the index small.

---

## 11. Packaging Rules Learned the Hard Way

- **Targets**: `.xios_targets.txt` in the Procursus root lists what the full build covers, and `bin/agent-inspect summary` reads it. It isn't tracked in jailbreak. When a new recipe produces a package, add `<pkg>-package` to the targets, and add the non-package rule to the prerequisites of the rules that depend on it.
- **Prerequisites**: a recipe must list every real prerequisite so that it builds in a one-shot run on a clean tree. A package that only works because something else happened to build first has a bug.
- **One recipe per deb**: two recipes producing the same deb is a bug. `libgtkintl` comes from `libgtkintl.mk`, not `gtk+3.0.mk`. `recipes/` and `recipes-ladybird/` can define the same package: `harfbuzz` was resolved by deleting the `recipes/` copy so that the Ladybird one (14.5.1) applies. The same goes for `build_info/` and `build_info-ladybird/`.
- **Controls**: `build_info/<pkg>.control` and its maintainer scripts use `@DEB_X_V@`, `@MEMO_PREFIX@` and `@DEB_ARCH@`. `PACK` writes to `$(BUILD_DIST)/../<recipe>/`. `XIOS_X11_DIR` gives a recipe the jailbreak `x11/` path. Older control sources also exist under `x11/packages/*/DEBIAN` and in `package-*.sh`, and those can drift; `build_info/` is the one that's used.
- **Native over scripts**: package everything as a native recipe. Older build scripts can be called from a recipe if they take paths from the environment (see `x11/wayland/build-iosc.sh`, which uses `IOSC_X11`, `WORK`, `OUT`, `SYSROOT`). Use `xcrun` only on Darwin.
- **Meta packages** have no files and a recipe of a few lines (`xios-kde.mk`). Their dependency lists live in `build_info/`.
- **Finding real dependency gaps**: two read-only scanners in `x11/tools/`. Run them after changing dependencies or building a batch.
  ```bash
  x11/tools/scan-deb-links.py --out <scratch>/scan      # about a minute; --only kwin,krita limits the report
  x11/tools/scan-device-links.py --links <scratch>/scan/links.json [--host <ip>]
  ```
  - `scan-deb-links.py` takes the newest deb of each package in `build_dist`, reads what its Mach-O files link, and reports libraries its `Depends:` closure can't provide, naming the package that ships each one. It needs no device. `NO KNOWN PROVIDER` means neither a local deb nor Procursus ships that library.
  - `scan-device-links.py` compares what installed packages link against the library files on the iPad, which catches what the debs can't (a stock Procursus package wanting a missing soname). The host defaults to `device.env`. Procursus packages are downloaded to inspect them, so it can take well over 10 minutes on Wi-Fi: run it in the background. Only the first step needs the iPad, so `--state <file> --snapshot-only` saves a snapshot that a later `--state <file> --links ...` run can use from a faster network. It lists any package it couldn't scan, so read that list before calling a run clean. Installed packages whose exact version is in neither source can't be checked.
  - Neither tool checks that a package's dependencies can all be installed. For that, simulate on the device: `apt-get install -s <pkg>`.
  - Procursus's index and Contents are at `https://apt.procurs.us/dists/1900/main/`, published as `.xz`. Fetch with `curl` (urllib gets a 403).
- **Signing**: plain `ldid -S<ent>` gives DER entitlements on the Linux ldid and matches published debs (`SIGN` in recipes does this). Rebuilt binaries must be signed or they die at exec. Data packages aren't re-signed.
- **Common edits**: `x11/linux-build/procursus-common-edits.py` holds toolchain-wide changes, including a guard so `setup` runs only once (`guard_setup_once`).
- **Feature cuts**: a port patch that drops a feature to get a build through is a debt. The original port did this a lot (`# xios-ios-skip`, `# ios-firstlight-skip`, `# ios-real-desktop-skip` in `recipes/*-ios-fixes.sh`), and it's the first place to look when something is "not installed".

---

## 12. How Sessions Run

- **Layers**: the Xios app (prebuilt, presents IOSurfaces with Metal and forwards input) talks to `iosc` (the compositor, root). KDE nests `kwin_wayland` inside iosc, and apps connect to KWin. GNOME uses Mutter's iOS backend. The iosc desktop uses `iosc-shell` (`ioscdock`, `ioscbar`).
- **`ioscd`** is a root LaunchDaemon. `SESSION` runs `xios-session` as root. `LAUNCH` (Home Screen icons and the dock) starts the app as `mobile` through `drop_to_mobile()`, using a shared bus and its own environment.
- **Users and homes**:
  - Only `iosc` stays root. Launchers start everything else through `xios-user-shell <cmd>`, so anything a session spawns is `mobile`.
  - `mobile`'s only home is `/var/jb/var/mobile`. `/var/mobile` is iOS's own and is not ours: **nothing is written outside `/var/jb`.** `xios-user-shell`, `ioscd` and the shell's launcher set `CFFIXED_USER_HOME`, which also moves NSHomeDirectory-based code (Qt's config, Krita's data) there. The one known exception is the prebuilt Xios app, which writes its wallpaper choice to `/var/mobile/Library/Preferences/com.max.iosc-wallpaper`.
  - tmp is sticky, so `mobile` can't replace files root left there (8.59).
  - `libiosexec`'s `getpwnam` reads `/var/jb/etc/passwd` (`mobile`: home `/var/jb/var/mobile`, shell zsh), while `/etc/passwd` says `/var/mobile` and `/bin/sh`. Programs can see either.
- **Size**: `iosc -logical` sets the desktop's size in points. If nothing is requested, `xs_apply_screen_logical` uses the screen from `xios-geom.txt`. The app's New Desktop sheet sends a preset (Landscape is 1440x1080) unless Custom is chosen.
- **Input**: the app reads raw HID through GameController (`apps/shared/XiosHardwareKeyboard.swift`), maps it to X keysyms for a US layout, and sends keysym plus modifier bits. `iosc.c` `handle_key` looks up the evdev code in its keymap.
- **Single-instance apps**: GApplication apps (`kgx`) and Krita hand a new launch to a running instance, which may be on another compositor. A bare `kgx` becomes the primary and returns without a window in a bus-only environment, so launchers give it a command that stays alive.
- **The Xios app builds on Linux** with `make rebuild-com.max.xios-package`, using `~/theos`'s Swift 5.8 and the iOS 16.5 SDK. A rebuild is needed for any change in `x11/apps/Xios` or `x11/apps/shared`. Changing the Metal shader should now be possible with the wine Metal compiler (section 13, not yet wired into the recipe); the asset catalog (`Assets.car`) still needs `actool` from a Mac.

---

## 13. The Metal Shader Compiler (wine)

- The Windows build of Apple's Metal Developer Tools is installed in a wine prefix at `~/.wine-metal` (`WINEPREFIX=~/.wine-metal`). The tools are in `~/.wine-metal/drive_c/Program Files/Metal Developer Tools/ios/bin/`: `metal.exe`, `metallib.exe`, `metal-ar.exe`, `air-*.exe` and friends, targeting iOS.
- So `default.metallib` (Xios app, `xios-launcher-tools`) and `angle` should be buildable on this machine, which the old rules said needed a Mac. **Not verified yet:** no recipe calls these tools, and nobody has compiled `Shaders.metal` here and compared the result with the pinned metallib. Do that on a small shader first, and check the result on the iPad before replacing any pinned binary.
- Use a dedicated prefix as it is: never run `wine` against `~/.wine` or install other Windows software into `~/.wine-metal`. Paths given to the tools are Windows paths (`Z:\home\pi\...`).
- `actool` (for `Assets.car`) is not part of this package.


---

## 14. SpringBoard Tweaks (Theos) on This Host

- Build with `bin/build.sh tweaks/<Name>` (Theos, `THEOS=~/theos`, rootless scheme). `$THEOS/bin/nic.pl` scaffolds a project.
- **No new arm64e ABI on Linux.** The binary comes out with `caps 0x00` (old ABI) while Dopamine's tweaks have `caps USR00`; the linker warns "incompatible arm64e ABI compiler". ElleKit's `OldABI.dylib` (`/var/jb/usr/lib/ellekit/`) must be present. Even then, **anything that touches signed ObjC metadata crashes the target** (`@"..."` literals, `NSLog`, Logos `%hook`, `%ctor`): pointer authentication failure, SpringBoard goes to safe mode. **Write the tweak in plain C**: `objc_getClass`, `sel_registerName`, `MSHookMessageEx` (from `<substrate.h>`, `CydiaSubstrate.framework`), `objc_msgSend` cast to the right function type, CF string calls, `os_log` with `%{public}s`. See `tweaks/XiosCmdQ/Tweak.c`.
- An old-ABI arm64e executable does not run on the device (`bad CPU type`), so a test harness can only check logic in an arm64 process (`tweaks/XiosCmdQ/test/harness.c`); the arm64e slice is only exercised inside the real target.
- **Never call SpringBoardServices client functions (`SBS*`) from SpringBoard's main thread.** They are XPC calls into SpringBoard itself and deadlock; the watchdog kills it after 60 s (`SpringBoard-*.ips`, `WATCHDOG`, bug_type 409; the stackshot's main thread names your dylib, match the image's UUID against `otool -l`). Use SpringBoard's own objects: `[[UIApplication sharedApplication] _accessibilityFrontMostApplication]`.
- **lldb attached to SpringBoard stops it**; a `timeout`-killed lldb leaves it stopped and the same watchdog fires. Expression evaluation doesn't work there (PAC). Prefer logging from the tweak.
- **Safe mode** (ElleKit `MobileSafety.dylib`): triggered by a SpringBoard crash (also holding volume up while it starts). Tweaks stay disabled until you exit it from the alert (tap the status bar on the home screen). Get out first by `dpkg -r <tweak>` over SSH.
- Logging: `os_log` lines show in `icli log syslog --message-contains <text> --human`, which only captures the *next* N seconds (max 60), so start it in the background before the action (a loop of 30 s windows redirected to a file). `/var/mobile/.ekenablelogging` makes ElleKit write `/var/jb/var/mobile/log.txt` (remove it afterwards).
- Install: `dpkg -i` on the iPad does not respring; run `sbreload` (the owner accepts resprings as safe). To check what backboardd does with a chord, capture `--process backboardd` and look for `KCMD:`.
- **Packaging (Procursus):** `com.max.xioscmdq` has a native recipe (`recipes/com.max.xioscmdq.mk`, control in `build_info/`), built from `tweaks/XiosCmdQ/Tweak.c` with the Theos toolchain at `$THEOS` (assumed installed there; the recipes stop with an error if it is unset). It makes a fat arm64 + arm64e dylib. `com.max.xios-package` depends on the tweak's plain build rule `com.max.xioscmdq` (never on its `-package` rule, so a repack of one does not force a repack of the other; the tweak's `.deb` comes from its own `-package` target, listed in `.xios_targets.txt`) and the app package `Depends:` on `com.max.xioscmdq (>= its version)`. On a non-macOS host the tweak's control also gets `Depends: oldabi` (ElleKit's old-ABI support); `oldabi` comes from the ElleKit/Dopamine repo, not from the LAN repo, so a device needs it installed from there. Keep the version in the recipe and in `tweaks/XiosCmdQ/control` (the Theos project, for `bin/build.sh`) the same.

---

## 15. Writing a Patch (lessons of the 2026-11-25 audit)

The per-port findings are in `PATCH_AUDIT.md`. The examples are patches in `x11/ports/`.

### Before writing one
- **Find out why, and check it.** A patch built on a wrong belief survives for years. `epiphany` 0001 says iOS has no `newlocale`; it is in `<xlocale.h>`, and one include was enough. Grep the SDK (`~/cctools/SDK/iPhoneOS.sdk/usr/include`), and read the macro or probe you are about to delete (`curl` 0001 removed a check that already skips itself when cross-compiling).
- **Patch the layer that is wrong.** If a client works around iosc, a package works around the toolchain, or two ports need the same shim, the fix belongs in iosc, the toolchain or a shared package. `pipe2` was written six times.
- **Use what is already in the sysroot.** epoll-shim has `timerfd` and `eventfd`: `swayimg` 0001 replaced them with detached threads and got a use-after-free.
- **Look for a switch first:** a configure option, a cache variable, `@MEMO_PREFIX@`, a pkg-config variable.

### What a good one looks like
- **The header says symptom, cause and why this fix**, in a few lines: `gtk4` 0003 (a fence never flushed), `vte` 0001, `tofi` 0003, `mozjs` 0004 (stack size not a multiple of the page), `kiconthemes` 0001 (measured).
- **It would be right upstream too**, or it is guarded. Port options (`SDL_XIOS_WAYLAND`, `OPENTTD_XIOS`, `PHYSFS_XIOS`) are clearer than scattered `__APPLE__` edits.
- **A shim is inert when the real thing appears:** KWin's `<expected>` uses `#include_next` and feature-test macros.
- **A backport names the upstream commit** and the version that has it (`libxslt` 0002, `libsndfile` 0002).
- **It says what is lost** (`wesnoth` 0003: no notifications, no battery).

### What to avoid
- Never-true conditions as an off switch (`'iosdisabled'`, `if false`, `x = x`, `(x ? 0 : 0)`). Delete the code and say why, or add an option.
- Deleting a check, or loosening a limit, without the reason (`gnome-session`'s crash limit went from 60 s to 3 s).
- A null check for something that "can transiently" be null. Find out when.
- Disabling threads, the portal or a module where the missing piece is small.
- Code with effects inside `assert()`.
- Casting a pointer through `intptr_t` only to quiet the compiler.
- Debug logging, renames, window sizes and other changes that aren't the point.
- Patches that correct earlier patches of the same series. Squash them.
- A literal `/var/jb` where `@MEMO_PREFIX@` works.

### iOS traps
- `TARGET_OS_OSX` is *defined as 0* on iOS: `#ifdef TARGET_OS_OSX` is true. Use `#if`.
- `Q_OS_MAC`, `Q_OS_APPLE`, `__APPLE__` and CMake's `APPLE` include iOS. Code for the Mac wants `Q_OS_MACOS` or `TARGET_OS_OSX`.
- Unnamed semaphores (`sem_init`) return ENOSYS. The hard `RLIMIT_NOFILE` is infinite. Thread stack sizes must be multiples of 16 KiB. A pty master rejects `TIOCSWINSZ` until its slave has been opened.
- Tests of `__MAC_OS_X_VERSION_MIN_REQUIRED` are false on iOS, because it is undefined there.
- A process gets under 8 GiB of address space (measured on the owner's iPad), 32 GiB with `com.apple.developer.kernel.extended-virtual-addressing`. `MAP_JIT` fails with EINVAL; `mmap` read/execute, `mprotect` read/write, write, `mprotect` read/execute works with the entitlements Ladybird uses.

### Keeping them alive
- **`DO_PATCH` stops at the first patch that fails** (our change to Procursus's macro, in `procursus-common-edits.py`; before 2026-11-25 it went on silently). It still applies every file in `build_patch/<pkg>` by name and ignores `series`. A failed patch leaves the tree half patched: fix it, then `rebuild-<pkg>`.
- **An edit that matches nothing must fail the build.** Regex scripts that don't check rot silently: on Plasma 6.7.5, 33 edits did nothing. Prefer a port patch; if it has to be a script, use KWin's `pperl`, raise on a missing anchor, or use `xios_fixlib` (the plasma-workspace, plasma-desktop and plasma-mobile scripts): it fails on any edit that matches nothing.
- **Put an expiry in the patch:** which version, compiler or missing dependency makes it necessary. At each version bump, try dropping those first. Nineteen of OpenTTD's patches were only for an old clang; the reason Plasma's `kioworkers` are off had ended when kio gained D-Bus.
