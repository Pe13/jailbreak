# AI Agent Guidelines & Repository Best Practices

This guide establishes the architecture, workflow invariants, and operational practices for AI agents working in this repository (specifically on the `x11/` Xios desktop and Procursus build tracks). Every agent must read and follow these rules.

---

## 1. Native Procursus Architecture & Packaging Style

- **Standard Makefile Recipes**: Prefer integrating packages into native Procursus makefiles (`makefiles/<pkg>.mk` synced from `x11/linux-build/recipes/`) rather than creating or relying on monolithic out-of-tree shell build scripts (e.g. earlier `build-qt.sh` was completely replaced by native Procursus `qt*.mk` recipes).
- **Procursus Conventions**:
  - `<pkg>-setup`: Downloads source tarball to `$(BUILD_SOURCE)` and extracts to `$(BUILD_WORK)/<pkg>`, then applies patches via `$(call DO_PATCH,...)`.
  - `<pkg>`: Builds and installs into `$(BUILD_STAGE)/<pkg>`, writing `$(BUILD_WORK)/<pkg>/.build_complete` upon success.
  - `<pkg>-package`: Stages files into `$(BUILD_DIST)` and generates `.deb` packages using `dpkg-deb`.
- **Target Invocations**:
  - Always invoke `make` from within the Procursus directory (`cd /home/pi/repos/Procursus-roothide`).
  - Do **not** pass `MEMO_TARGET=iphoneos-arm64-rootless` or `MEMO_CFVER=1900` on the CLI. The common edits script already configures the default target and CoreFoundation version in `Makefile`. Use bare `make <pkg>` or `make rebuild-<pkg>-package`.
- **Clean Rebuilds**:
  - Never manually remove build work or stage directories (`rm -rf $(BUILD_WORK)/<pkg>`).
  - Always use `make rebuild-<pkg>-package` when re-running a package build.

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
  - Check whether a package is built by testing `[ -f build_work/$(MEMO_TARGET)/$(MEMO_CFVER)/<pkg>/.build_complete ]`.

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
  - Do not re-download source tarballs to build host tools. Depend on the corresponding `-setup` target (e.g. `glib2.0-setup`) where the source tarball is already fetched and extracted into `$(BUILD_WORK)`.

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
