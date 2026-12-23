# AI Agent Guidelines & Repository Best Practices

This guide establishes the architecture, workflow invariants, and operational practices for AI agents working in this repository (specifically on the `x11/` Xios desktop and Procursus build tracks). Every agent must read and follow these rules.

Current work is tracked in `x11/docs/handoff/ROADMAP.md`. This guide holds what stays true; the roadmap holds what to do next.

---

## 0. Start Here

### Authority
- **This guide is the owner's and it wins.** The `AGENTS.md` files and most other docs under `x11/docs/` were written by the repo's original creator, who used a Docker and Mac workflow. Read them for facts about the code. Ignore their workflow instructions when they disagree with this guide: no Docker, no `x11/linux-build/run.sh`, no `build-*.sh` entry points, no `repo/debs` staging for local work.
- `x11/docs/handoff/INDEX.md` describes the creator's device (iPad7,12, `MaxsiPad.local`). The real device is in section 9.
- Add a fix strategy to `FIX_STRATEGIES.md` (formerly section 8) only after the owner has approved it.

### Reference
- **iOS reference wiki, `x11/docs/ios-wiki/`:** facts about iOS as a porting target, measured on the device with probes kept in the repo (`x11/linux-build/probes-ios-platform/`). When a build or run fails in a way Linux wouldn't, search it for the exact error text: each fact lists what you see, the fact, its source and what to do in code, and the README has a symptom index. Read a subsystem's page (JIT, IPC, GPU, media, Qt/CMake/Meson on an Apple target, libc/libc++, linking) before porting it. Every works/doesn't-work statement there links a probe; speculation is marked **Unverified:**. New or changed facts go in only after the owner approves them, with a link to the probe (its README has the format and the evidence rules).
- **Fix strategies, `x11/docs/handoff/FIX_STRATEGIES.md`** (formerly section 8, same numbers): accepted fixes for recurring build and runtime problems.

### The two trees
- `/home/pi/repos/jailbreak`: the source of truth, on branch `xios-work`. Recipes, controls, patches and app sources are edited here.
- `/home/pi/repos/Procursus-roothide`: the build tree, on ProcursusTeam's `main` (`b6185221`). Files here are synced copies. Container-less: every tool is on the host (CachyOS).
- **The build tree can be elsewhere.** `$XIOS_PROCURSUS` names it (`bin/setup-linux-host.sh` writes it to `~/xios-toolchains/env.sh` and `env.fish` once a tree is synced), and the helper tools follow it. On the owner's WSL machine it is `/home/pi/repos/Procursus`, branch `xios`; `Procursus-roothide` there is unrelated work (the `Mixxx` branch), so don't sync into it. Wherever this guide writes `/home/pi/repos/Procursus-roothide`, use that path.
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
- **Host tools:** `bin/setup-linux-host.sh --check` says what is missing or no longer works; the script also sets up a new Linux machine, all of it or only what some recipes need (`--for <recipe>`). When a recipe needs a new host tool, add it there: a distro package in `x11/tools/linux-host/packages.txt`, anything else as a pinned tool in the script.
- **Don't let the toolchain get old** (owner, 2026-12-17). When a package needs a newer tool, upgrade the tool; if another package breaks with it, update or patch that package. Don't keep an old version of a tool around for one package.
- **What a package was built with** is recorded by the build itself (since 2026-12-17): `AFTER_BUILD` writes the host tool versions into `build_work/<pkg>/.build_complete`, and `PACK` copies them into the deb as `Xios-Toolchain`. After a tool upgrade, `bin/agent-inspect toolchain [<tool> [<version>]]` lists the packages last built with an older one. Rebuild a few of those as a test, not all of them; the rest follow with their next update. The record means it compiled, not that it works on the iPad. A recipe that doesn't use `AFTER_BUILD` ends its build with `$(call BUILD_DONE,<work dir>)` instead of `touch .build_complete`, and one that doesn't use `PACK` calls `$(call TOOLCHAIN_FIELD,<work dir>,<control file>)` before `dpkg-deb`.
- Never commit, push or publish unless asked. The worktree holds a large amount of uncommitted real work, so never reset, clean or revert anything you did not create. The publishing procedure in the root `AGENTS.md` does not apply to day-to-day work: packages reach the iPad through the LAN repo.
- **Never add or rely on `repo.maxleiter.com` as an apt source.** Its binaries have broken signatures and already damaged the owner's system once. Fetching a pinned deb from it at build time is allowed only under the exceptions in section 1.
- A package is not done until it works on the iPad. apt accepting it proves little (section 11).
- Prefer one fix at the right layer over a per-app workaround. When a problem would recur for future programs, fix the shared seam.

### Working with the owner
- The owner answers numbered questions by number, so number them and restate the item being answered. Check which item a short reply refers to before acting on it: "yes to all except 3" once removed the wrong package. Put each question in the handoff file of the track it belongs to. Questions with no such file go in `ROADMAP.md`, "Owner questions outside a track file" (owner, 2026-12-10).
- Explain jargon plainly and say what a choice means in practice, including whether it fetches a prebuilt or builds from source. Lead with a recommendation.
- Ask only about decisions that are really the owner's. Test on the device yourself: you have root SSH.
- The owner often leaves long jobs running overnight. Keep going without them and report in the morning.
- Report honestly: what you tested, what you only inferred, what you could not test. Say so when a claim you made turns out to be wrong.
- Requests about dependencies are usually bounded: "fix the deps, skipping the noise, no need to check it's all correct" means exactly that.

### Subagents
- At most 4 parallel build workers, with a fresh agent per package to keep context small. Never build two recipes in parallel when one depends on the other or both stage into the same dependency: they share `build_base`, and a parallel kguiaddons and kactivitymanagerd build corrupted kguiaddons' CMake tree (2026-12-06). Subagents report missing host tools to the orchestrator, which asks the owner.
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
  - **Binary Exception**: The only binaries that may come from elsewhere are `default.metallib` and `Assets.car` in `com.max.xios` (they need Apple's shader and asset compilers; the app's Swift and C are built here with the host Swift toolchain, `x11/tools/install-swift-toolchain.sh`, and editing `Shaders.metal` fails the build, because the pinned metallib would no longer match. The Windows Metal compiler under wine is now installed, see section 13, so these should become buildable here), the `IOSCHost` and `default.metallib` payload of `xios-launcher-tools` (same reason, the rest of that package is built here). A Metal shader compiler is available through wine (section 13), but no recipe uses it, so the pinned binaries stay until one does. `angle` is no longer an exception: it is built from source (`recipes/angle.mk`), with its shaders as Metal source that the iPad compiles. The Swift toolchain's Apple runtime pieces are the last exception (owner, 2026-11-26): the `iphoneos` standard library, the `libswiftCompatibility*.a` libraries, `libclang_rt.ios.a` and the rest of `usr/lib/swift` and `usr/lib/clang/*/lib/darwin` from swift.org's macOS package, used by the host toolchain (`x11/tools/install-swift-toolchain.sh`) and shipped with the on-device one (`swift-toolchain` recipe), because they come from Apple and are not expected to need patches. The compiler itself is built here. All other packages with binaries must be built locally from source. If another package has to be pulled from a remote repo, unpack it and re-sign it with ldid, because the remote repo has signing issues.
  - **Data-Only Exception**: A package with no Mach-O binaries (icon themes, typelibs) may be fetched prebuilt from the remote repo instead, using a recipe that pins its SHA-256. It needs no re-signing, and its contents must be checked for Mach-O files first.
- **Mach-O Inspection Tools (cctools)**:
  - When inspecting, disassembling, or checking load commands/headers of cross-compiled Mach-O binaries, always use the cctools cross-toolchain rather than host utilities (e.g. avoid host `llvm-objdump` or `objdump`).
  - Use `aarch64-apple-darwin-ObjectDump` (note uppercase `O` and `D`) or `aarch64-apple-darwin-otool`.
- **Target Package Probing (`cross-pkg-config`)**:
  - Never run host `pkg-config` to check target package versions, cflags, or dependencies. Host `pkg-config` probes host system directories (`/usr/lib/pkgconfig`) and returns erroneous host metadata.
  - Always use `$(BUILD_TOOLS)/cross-pkg-config` (or `/home/pi/repos/Procursus-roothide/build_tools/cross-pkg-config`) when inspecting target packages.
- **Clean Rebuilds**:
  - Never manually remove build work or stage directories (`rm -rf $(BUILD_WORK)/<pkg>`).
  - Always use `make rebuild-<pkg>-package` when re-running a package build, and always after changing a version: a plain `make <pkg>` reuses whatever tree is in `build_work`, which shipped older upstream versions under new version numbers (FIX_STRATEGIES 8.78; `EXTRACT_TAR` now records its tarball and re-extracts on a mismatch, but only for trees extracted since 2026-12-06).
- **Clean Global Environment**:
  - Never pollute the host global environment installing files to `~/.local` or similar, everything should be crated inside this repository and synced to the Procursus one with the `bin/sync-procursus.py -> ../x11/tools/sync-procursus.py` script (or by the `x11/linux-build/procursus-common-edits.py` script that the previous script automatically invokes). A file deleted from the jailbreak repo is deleted from Procursus at the next sync, provided the script pushed it there and it hasn't been changed in Procursus since; a changed copy is kept, with a warning (2026-12-06). Before that, a patch whose `x11/ports/<pkg>/patches` folder had become empty stayed in `build_patch/<pkg>`, and DO_PATCH kept applying it.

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

## 8. Fix Strategies

The accepted fix strategies (symptom, root cause, strategy) are in
**`x11/docs/handoff/FIX_STRATEGIES.md`**, with their numbers unchanged: "guide 8.45" in a
recipe or patch means entry 8.45 there. Look there before working around a build or runtime
problem, and add a new entry there once the owner has approved it. Facts about iOS that a fix
relies on go in the iOS reference wiki (`x11/docs/ios-wiki/`, section 0).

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

### iOS-level control with `icli` (on the iPad)
`icli` (package `com.icli.icli`, `/var/jb/usr/bin/icli`, run as root over SSH with `/var/jb/usr/bin` in `PATH`) drives iOS itself, outside any desktop. Use it to test the Xios app's own UI without the owner:
- `icli screen shot --output /var/jb/var/mobile/tmp/s.jpg`: the real screen (1180x820 **points**), iOS UI, the app's launcher and notifications included. Copy it to the host, look at it, then **delete it on both sides**: it can show the owner's private messages.
- `icli screen tap <x> <y>` (points, not framebuffer pixels): e.g. attach a desktop by tapping its card on the Desktops launcher.
- `icli app launch|kill com.max.xios`, `icli clipboard get|set "<text>"`.
- `icli input hid 7 <usage>` types plain keys into the app. Modifier chords (`icli input key cmd+e`) do not reach the app's GameController path, so Cmd shortcuts still need the owner's keyboard.
- `icli log syslog --human --seconds N [--process X] [--message-contains T]`: the unified log (see section 14 for the capture-window gotcha). Also shows sandbox denials.

Before asking the owner to look at the screen, take an `icli` screenshot yourself.

### Screenshot of the running desktop
```bash
ssh root@<ip> 'XDG_RUNTIME_DIR=/var/jb/tmp/xios-kde-runtime WAYLAND_DISPLAY=wayland-0 grim -t png /var/jb/tmp/x.png'
scp root@<ip>:/var/jb/tmp/x.png <scratch>/x.png
```
Look at the image. A live process doesn't prove a window drew, and a window doesn't prove it's the one you meant.
- `grim` asks the session's iosc for its frame, so it works with no desktop attached in the app and with the desktop in the background (owner, 2026-12-09; confirm on first use for a preset other than KDE). For other presets and slots, point `XDG_RUNTIME_DIR` at that session's runtime dir and `WAYLAND_DISPLAY` at its iosc socket (see `xios-session-lib.sh`). It shows the desktop only; use `icli screen shot` for the iOS side (the app's launcher, iOS dialogs).

### Running something inside the KDE session
```bash
R=/var/jb/tmp/xios-kde-runtime
export XDG_RUNTIME_DIR=$R WAYLAND_DISPLAY=kwin-ios-test QT_QPA_PLATFORM=wayland DBUS_SESSION_BUS_ADDRESS=$(cat $R/kde-session-bus)
```
`kde-session-bus` is a file holding the bus address, not the socket.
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
- **PortAudio's "iOS Audio" host** (RemoteIO, `portaudio +ios3`, patch 0003) plays from a plain process because it activates a mixable `AVAudioSession` per stream; without a session it ran its callbacks and was silent. `xios-audiod` (0.1.10) is mixable too, so both play at once. `audio-probe ios [seconds]` plays a 440 Hz tone through it; `PA_IOS_DEBUG=1` prints the session it got.
- **While the mic is recording** (`xios_mic`), audio through `xios-audiod` is faint until some process activates a Playback session (seen with 0.1.9 and 0.1.10, 2026-12-05; probably the earpiece route of `xios-mediad`'s PlayAndRecord session). Allow for it in over-the-air tests.
- **Count frames per render call, not `IOBufferDuration`.** `kill -USR1` the daemon twice and divide the `render_frames` delta by the `render_calls` delta (256 = 5.3 ms, 1024 = 21 ms). While the mic is active the hardware buffer is shared with `xios-mediad` and goes back to 1024. The same dump prints `underruns` (also counted for 100 ms after a stream ends, so diff two dumps taken inside one stream). `rt` pairs each detection with the latest click sent and reports clicks it never heard; the first click after a cold start is normally lost.
- `rio` (same folder) plays clicks straight through RemoteIO from a plain process, and `audio-probe detect xios_mic` prints when it hears them (same monotonic clock): use the pair to price a route that bypasses PulseAudio.
- Reference numbers after the 2026-11-15 latency work, 128-frame buffers, 5 ms suggested: sink to `xios.monitor` 6-10 ms; over the air 76 ms median (256/10: 88 ms); 0 underruns in 60 s steady, idle or under 8 CPU burners; direct RemoteIO to mic 40 ms.

### Logs and crash reports (`/var/jb/tmp/` unless noted)
- `kde-plasma.log`, `iosc.log`, `iosc-<slot>.log`, `ioscd.log`, `ioscd-client.log`, `xios-session.log`, `xios-session-client.log`.
- `xios-status.d/iosc.status` reports pacing, e.g. `vblank fps=60 range=30-60`. `background fps=2 (no app attached)` means that compositor isn't on screen: after 5 s without the app, iosc limits its frame rate. **For a performance test in a slot without the app attached, lift the limit first** (`iosc -background-fps 0`, or `xios-background-fps off` and `default` afterwards). `event-loop (no display clock from the app)` is the unlimited state: the first 5 s, the limit turned off, or an app that sends no clock.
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

- **Targets**: `.xios_targets.txt` in the Procursus root lists what the full build covers, and `bin/agent-inspect summary` reads it. It is a link to `x11/linux-build/targets/procursus-targets.txt` in jailbreak, which is tracked (since 2026-12-17). When a new recipe produces a package, add `<pkg>-package` to the targets, and add the non-package rule to the prerequisites of the rules that depend on it.
- **Prerequisites**: a recipe must list every real prerequisite so that it builds in a one-shot run on a clean tree. A package that only works because something else happened to build first has a bug.
- **One recipe per deb**: two recipes producing the same deb is a bug. `libgtkintl` comes from `libgtkintl.mk`, not `gtk+3.0.mk`. `recipes-ladybird/` and `build_info-ladybird/` were merged into `recipes/` and `build_info/` (2026-12-13), keeping the copy the sync was already using for the six packages defined twice.
- **Controls**: `build_info/<pkg>.control` and its maintainer scripts use `@DEB_X_V@`, `@MEMO_PREFIX@` and `@DEB_ARCH@`. `PACK` writes to `$(BUILD_DIST)/../<recipe>/`. `XIOS_X11_DIR` gives a recipe the jailbreak `x11/` path. Older control sources also exist under `x11/packages/*/DEBIAN` and in `package-*.sh`, and those can drift; `build_info/` is the one that's used.
- **Native over scripts**: package everything as a native recipe. Older build scripts can be called from a recipe if they take paths from the environment (see `x11/wayland/build-iosc.sh`, which uses `IOSC_X11`, `WORK`, `OUT`, `SYSROOT`). Use `xcrun` only on Darwin.
- **Meta packages** have no files and a recipe of a few lines (`xios-kde.mk`). Their dependency lists live in `build_info/`.
- **Declare every direct dependency** (owner, 2026-12-18): a package's `Depends:` names the package of every library its own files link, and of every program it runs, even when another dependency already brings it in. That dependency can drop it later, and with everything declared the scanners below report only real gaps. If a package links something it doesn't use (plain tools picking up `libgtkintl`), fix the link instead (`XIOS_INTL_*`, `xios-compat.mk`).
- **Finding real dependency gaps**: two read-only scanners in `x11/tools/`. Run them after changing dependencies or building a batch.
  ```bash
  x11/tools/scan-deb-links.py --out <scratch>/scan      # about a minute; --only kwin,krita limits the report
  x11/tools/scan-device-links.py --links <scratch>/scan/links.json [--host <ip>]
  ```
  - `scan-deb-links.py` takes the newest deb of each package in `build_dist`, reads what its Mach-O files link, and names the package that ships each undeclared library: `->` for one that nothing brings in (the program can fail to start), `=>` for one that only comes through another dependency. Fix both when you touch a package. It needs no device. `NO KNOWN PROVIDER` means neither a local deb nor Procursus ships that library.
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
- **The Xios app builds on Linux** with `make rebuild-com.max.xios-package`, using the host Swift toolchain (`XIOS_SWIFTC` and `ios-clang` from `~/xios-toolchains/swift-<version>`: Swift 6.4.3 and the patched iOS 27.2 SDK, since `+ios43`; up to `+ios42` Theos's Swift 5.8 and the 16.5 SDK). A rebuild is needed for any change in `x11/apps/Xios` or `x11/apps/shared`. Changing the Metal shader should now be possible with the wine Metal compiler (section 13, not yet wired into the recipe); the asset catalog (`Assets.car`) still needs `actool` from a Mac.

---

## 13. The Metal Shader Compiler (wine)

- The Windows build of Apple's Metal Developer Tools is installed in a wine prefix at `~/.wine-metal` (`WINEPREFIX=~/.wine-metal`). The tools are in `~/.wine-metal/drive_c/Program Files/Metal Developer Tools/ios/bin/`: `metal.exe`, `metallib.exe`, `metal-ar.exe`, `air-*.exe` and friends, targeting iOS.
- So `default.metallib` (Xios app, `xios-launcher-tools`) should be buildable on this machine, which the old rules said needed a Mac. ANGLE's shaders compile here (tried 2026-12-23), but ANGLE doesn't need it: a precompiled metallib only saves start-up time (owner, 2026-12-23: not used). **Not verified yet:** no recipe calls these tools, and nobody has compiled `Shaders.metal` here and compared the result with the pinned metallib. Do that on a small shader first, and check the result on the iPad before replacing any pinned binary.
- Use a dedicated prefix as it is: never run `wine` against `~/.wine` or install other Windows software into `~/.wine-metal`. Paths given to the tools are Windows paths (`Z:\home\pi\...`).
- `actool` (for `Assets.car`) is not part of this package.


---

## 14. SpringBoard Tweaks (Theos) on This Host

- **Theos uses our Swift toolchain** (owner, 2026-12-22). `bin/setup-linux-host.sh theos` recreates the layout Theos expects in `$THEOS/toolchain/linux` with links and small wrappers to `~/xios-toolchains/swift-<version>` (clang 21, cctools ld64), and links the 27.2 SDK into `$THEOS/sdks`. A toolchain that Theos already has is never touched: if it is older than ours the script says so, and you move it away and run it again.
- **Recipes whose source is a Theos project** (`com.max.xioscmdq`, `com.max.xiosprefs`, `com.pe13.keyremap`) call `$(call XIOS_THEOS_STAGE,<project dir>,<work dir>)` from `recipes/xios-theos.mk`. It checks that Theos's Swift is at least the version pinned in `x11/tools/install-swift-toolchain.sh` (`SWIFT_V`), stops the build and says how to install it if not, then runs the project's own `make stage` in a clean environment. The check belongs there, not in the project's `Makefile`. Use it for a new Theos package. `$THEOS/bin/nic.pl` scaffolds a project.
- `bin/build.sh tweaks/<Name>` is the original creator's shortcut for Theos's own `make package`. No recipe uses it, and it doesn't check the toolchain.
- **The arm64e ABI depends on the compiler.** Our toolchain in Theos and the cross clang (`aarch64-apple-darwin-clang -arch arm64e`) both give the current one (`caps USR00`, like Dopamine's tweaks). Theos's old Swift 5.8 toolchain (clang 13) gives the old one (`caps 0x00`), which needs ElleKit's `OldABI.dylib`, and even then **anything that touches signed ObjC metadata crashes the target** (`@"..."` literals, `NSLog`, Logos `%hook`, `%ctor`): SpringBoard goes to safe mode. With the current ABI all of that works (probed 2026-12-21 with the cross clang; [linking-and-dyld.md](../ios-wiki/linking-and-dyld.md#current-abi-arm64e-builds-on-linux)). With the cross clang use `-arch`, not `-target arm64e-...`, which its wrapper overrides back to the old ABI. The iPad has had no `oldabi` since 2026-12-21, so an old-ABI build does not load there. Check a new build with `aarch64-apple-darwin-otool -hv`.
- An old-ABI arm64e executable does not run on the device (`bad CPU type`); a current-ABI one does, so a test harness built with either can exercise the arm64e slice too.
- **Never call SpringBoardServices client functions (`SBS*`) from SpringBoard's main thread.** They are XPC calls into SpringBoard itself and deadlock; the watchdog kills it after 60 s (`SpringBoard-*.ips`, `WATCHDOG`, bug_type 409; the stackshot's main thread names your dylib, match the image's UUID against `otool -l`). Use SpringBoard's own objects: `[[UIApplication sharedApplication] _accessibilityFrontMostApplication]`.
- **lldb attached to SpringBoard stops it**; a `timeout`-killed lldb leaves it stopped and the same watchdog fires. Expression evaluation doesn't work there (PAC). Prefer logging from the tweak.
- **Safe mode** (ElleKit `MobileSafety.dylib`): triggered by a SpringBoard crash (also holding volume up while it starts). Tweaks stay disabled until you exit it from the alert (tap the status bar on the home screen). Get out first by `dpkg -r <tweak>` over SSH.
- Logging: `os_log` lines show in `icli log syslog --message-contains <text> --human`, which only captures the *next* N seconds (max 60), so start it in the background before the action (a loop of 30 s windows redirected to a file). `/var/mobile/.ekenablelogging` makes ElleKit write `/var/jb/var/mobile/log.txt` (remove it afterwards).
- Install: `dpkg -i` on the iPad does not respring; run `sbreload` (the owner accepts resprings as safe). To check what backboardd does with a chord, capture `--process backboardd` and look for `KCMD:`.
- **Packaging (Procursus):** Theos lays the stage out without `/var/jb`, so a recipe copies it under `MEMO_PREFIX`. The tweak makes a fat arm64 + arm64e dylib. `com.max.xios-package` depends on the tweak's plain build rule `com.max.xioscmdq` (never on its `-package` rule, so a repack of one does not force a repack of the other; the tweak's `.deb` comes from its own `-package` target, listed in `.xios_targets.txt`) and the app package `Depends:` on `com.max.xioscmdq (>= its version)`. Keep the version in the recipe and in the project's `control` file the same.

---

## 15. Writing a Patch (lessons of the 2026-11-25 audit)

The per-port findings are in `PATCH_AUDIT.md`. The examples are patches in `x11/ports/`.

### Before writing one
- **Find out why, and check it.** A patch built on a wrong belief survives for years. `epiphany` 0001 says iOS has no `newlocale`; it is in `<xlocale.h>`, and one include was enough. Grep the SDK (`~/cctools/SDK/iPhoneOS.sdk/usr/include`), and read the macro or probe you are about to delete (`curl` 0001 removed a check that already skips itself when cross-compiling).
- **An SDK availability annotation is not proof of absence.** `API_AVAILABLE(ios(17.0))` says when Apple made a symbol public, not when it appeared, and `API_UNAVAILABLE(ios)` doesn't mean iOS lacks it. Before writing a fallback for a "missing" API, `dlsym` it on the device and *use* it in a small probe (a symbol can also exist and do nothing). When the annotation is wrong, patch the SDK (`x11/ports/ios-sdk/patches`), not each port. Cases and the procedure: `x11/docs/ios-wiki/sdk-availability.md`.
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
Facts about iOS that break ports (Apple target macros, libc/libc++ gaps, linking, `/bin/sh`, open-file limits, GPU, `MAP_JIT`, signals, SDK annotations) are in the iOS reference wiki, `x11/docs/ios-wiki/`.

### Keeping them alive
- **`DO_PATCH` stops at the first patch that fails** (our change to Procursus's macro, in `procursus-common-edits.py`; before 2026-11-25 it went on silently). It still applies every file in `build_patch/<pkg>` by name and ignores `series`. A failed patch leaves the tree half patched: fix it, then `rebuild-<pkg>`.
- **An edit that matches nothing must fail the build.** Regex scripts that don't check rot silently: on Plasma 6.7.5, 33 edits did nothing. Prefer a port patch; if it has to be a script, use KWin's `pperl`, raise on a missing anchor, or use `xios_fixlib` (the plasma-workspace, plasma-desktop and plasma-mobile scripts): it fails on any edit that matches nothing.
- **Put an expiry in the patch:** which version, compiler or missing dependency makes it necessary. At each version bump, try dropping those first. Nineteen of OpenTTD's patches were only for an old clang; the reason Plasma's `kioworkers` are off had ended when kio gained D-Bus.
