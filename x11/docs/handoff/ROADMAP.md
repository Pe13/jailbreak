# Xios Roadmap

Open work only. Trimmed 2026-12-23: finished work was removed and lives in the git history. The full text before this trim, with every investigation note, is in commit `95e03ba8` (`git show 95e03ba8:x11/docs/handoff/ROADMAP.md`); earlier ones are `901b749` and `6cc6594`. Read `AGENT_GUIDE.md` first; it has the workflow, device access and rules, and this file assumes them.

**Evidence labels:** *Confirmed* means seen on the device or in the code. *Likely* means the evidence fits but the cause hasn't been proven: test it before building on it. *Unknown* means it still needs diagnosing.

---

## State of Things

- The work is on branch `xios-work`.
- **`/var/jb/tmp` is a symlink to `/private/var/tmp`, which iOS empties at boot.** Programs signed with the GPU entitlements are killed when run from there: test binaries go in `/var/jb/var/mobile/tmp` (guide section 9). Not known: whether iOS also cleans `/tmp` while running.
- **`xios-cache-cleaner`:** a real low-space run hasn't happened (tested on a fake tree and as a dry run).
- Installed, not verified: `libportmidi2 +ios2` (needs a MIDI program), KWin's rotation in a nested session.
- Before installing anything: confirm the iPad's and host's addresses, start the LAN server, and rerun `--device` if the host's IP changed (guide, section 10). A KDE or iosc session may be running: check before stopping anything, the owner may be using it.

## Decisions

- **Decided:** D1 build the Xios app on Linux; D2 Cmd stays Super and Ctrl stays Ctrl (Linux-style); D3 Italian as the default layout; KDE scale is a setting with Auto; commit in topic groups.
- **D6. The apt pin on the iPad** (R15): deferred by the owner.
- **Decided 2026-11-14 (owner's review):** L1 Gwenview video skipped for now; Discover stays unpackaged; L2 performance deferred (it looks good); L3 waits until there is new MSL code to build; R12 is not a priority (the owner mostly uses KDE); R15/D6 stays deferred. Do R17 cleanups and the R1 gaps so debt doesn't accumulate.
- **D7 (2026-11-15):** Mixxx source patches live on a branch (`ios-desktop`, from `ios`) in the owner's checkout `~/repos/mixxx`, which the recipe clones, not in `x11/ports`; the owner pushes (R20).
- **D8 (2026-11-26): Swift 6.x on the iPad** (R24). Replaces the 2026-11-25 choice of 5.10.1.

---

## Owner questions outside a track file

Questions that don't belong to a track with its own handoff file go here (owner, 2026-12-10). The
numbers continue the shared counter used in `niri-noctalia.md`: the next free number is 85.
Answered and finished ones are removed.

50. **The packaged `g-ir-scanner` does not run on the iPad** (gobject-introspection 1.78.0): its C
   extension is built for the build host's Python 3.14, and g-i 1.78 needs `distutils`, which Python
   3.12+ removed. `gir-data/regen.sh` works around it with a scratch Python 3.9 extension. Options:
   (a) leave it (recommended for now: it only matters when someone scans a library); (b) cross-build
   the extension for Python 3.9; (c) move to a version that runs on 3.14 (1.80+ needs GLib 2.80). Which?
51. **GNOME's Wi-Fi password prompts** need gnome-shell's network agent, which needs a Shell-14
   typelib that includes `NetworkAgent`. Regenerating it on the iPad needs the GIR XML of everything
   it includes, about twenty scans like regen.sh's, and would replace the prebuilt pinned
   `xios-gnome-typelibs`. Until then, connecting to a secured network that is not saved yet cannot
   ask for a password in GNOME. Recommended: yes, as its own task.
52. **libnma (NMA4) is not ported** (gnome-shell patch 0002 makes it optional). It only gives GNOME
   mobile broadband operator names; the bridge exposes no modems. Recommended: leave it out.
54. **Guide section 9, screenshots of GNOME:** grim does not work on a GNOME slot;
   `x11/tools/xios-gnome-shot.js` does. Add a line about it to section 9? Recommended: yes.

Agreed, still to do:

66. **sshd pre-login sandbox** (owner, 2026-12-15: yes, low priority). openssh is built with
   `--with-sandbox=no`; use `rlimit`. Check on the iPad that `select()`/`poll()` work with
   `RLIMIT_NOFILE` 0, override configure (it refuses `rlimit` when cross-compiling), and test logins
   on a second port before replacing the running sshd.
67. **Post-quantum ssh host key:** not yet (owner, 2026-12-15).
84. **neovim** (owner, 2026-12-17): on hold in the nightly updater until its move from 0.9.0 to a
   current release, with tree-sitter 0.25+ and parsers, is done as its own task; then remove the hold.

Left from the Procursus takeovers (December 2026):

- gnupg's move off the end-of-life 2.4 series (the rest of 2.4.9 is built, not installed).
- Python 3.9's removal (`gir-data/regen.sh` still calls `python3.9`); meson 1.12.1 on the iPad.
- Sileo's use of apt 3.0 was not tried. None of these packages is in `repo/`.
- Procursus's liblocale-gettext-perl, libterm-readkey-perl and libxml-parser-perl are built for perl
  5.32 and `perl` now `Breaks` them; rebuild one if it is wanted.
- The host's meson fork (`~/repos/meson`, branch `xios-1.12.1`) is not pushed.

## Programs that run `/bin/sh`: what's left

The takeovers are done (FIX_STRATEGIES 8.80; `x11/tools/nightly-updates/shell-smoke.sh`). Left:
- 196 packages still link a library that only comes through another dependency (`=>` in
  `scan-deb-links.py`'s report). Fix each when it is next touched (owner, 2026-12-18), not as a batch.
- Procursus's groff scripts name programs in `/opt/procursus` (no failure seen).
- `popen()` callers not tested: lua5.4 and luajit (`io.popen`), troff, whereis, xterm. They get a
  working `popen()` at their next rebuild (8.80 step 4).

## P1: Open after the owner's tests

- **R2:** neofetch's `Terminal Font` line is missing because `qdbus` and `qtpaths` aren't on the device.
- **R7:** the hardware keyboard is owner-confirmed; the real on-screen keyboard was not tested. A layout/scale page for non-KDE desktops (step 4) is not written; it would go in `com.max.xiosprefs`.
- **R9 / Krita:** the autosave recovery dialog is window-modal without a parent, so clicking the main window hides it and Krita looks frozen. A recovered document closed with No leaves its autosave file behind. Other `Q_OS_MAC` guards in Qt's widgets (17 in `dialogs`, 13 in `kernel`, 29 in `widgets`) were not reviewed.
- **R3 / Krita:** why the native host (`iosc -native`) never presented and held Krita's lock for 4 days, and native apps outliving their host.
- **iOS Passwords** (`com.max.xios 0.2.2+ios24`): the owner never got the username typed (the password works, alone or after the username); not looked at. Not tested: picking a real login (Face ID), the Cmd+Option+P chord, the switcher row.

## P1: Known gaps

### R1. Everything as `mobile`: what's left
- Still root: `iosc`, Xwayland (spawned by `iosc`), PulseAudio, `xios-audiod`, `xios-mediad`.
- Known: a desktop started over SSH shows black in the app (KDE, then attach), although `grim` sees it; one started from the New Desktop sheet works. Start desktops from the app. `setsid` does not exist on the iPad; use `(nohup cmd &)`.
- Not retested: the Krita Home Screen icon tap, a real keyboard on the on-screen keyboard, R10 (Krita file dialog under iosc: `/var/jb` is a symlink into a long preboot path, which can confuse file dialogs).
- Console on iosc opens partly off screen because of the saved `last-window-size` (see R12). A dialog larger than the work area is still its own size under iosc. Micro has a letter tile in the dock: no `micro` icon exists on the device.

### R30. Kinetic scrolling in KDE (fixed by kwin 6.7.5+ios20)
Not tested: a real trackpad or touch scroll by hand (owner), GTK3 apps, horizontal flings, Plasma panels and QML views, GNOME. Qt Widgets apps don't fling (their own smooth-scroll animation only). Tool: `x11/tools/xios-inject-axis.py`.

### R3. Not tested
`ioscd`'s raise logic across sessions; `ioscd-bus` (still one shared bus); KDE and GNOME per-session buses were not rechecked.

### R11. Other cut or failing pieces
- Meson-built packages (xwayland, foot, waybar, swayimg; not kwin) carry an `LC_RPATH` to the host's `build_base/.../var/jb/usr/lib`. Harmless (dyld skips the missing path) but it leaks a host path and adds lookups; not looked into.
- `kwin_wayland_wrapper --version` aborts. The session doesn't use it. Low priority.
- Discover isn't packaged, so its panel launcher is pruned. Leave it unless asked.
- Other KDE effects and KWin dialogs weren't tried individually after the Qt Quick OpenGL change; frame rate wasn't measured.
- A held key is released when the input connection closes: use `sleep:<s>` in `xios-inject-keys.py`, or a switcher test closes itself.

### R12. Krita's window is larger than the desktop
Not a priority (owner, 2026-11-14: mostly uses KDE). Under KDE it fits. Under iosc the window is now kept inside the work area, but the New Image dialog was not retested and the dock covers the lower canvas. *Unknown* origin: probably Krita's saved geometry or the dockers' minimum size.

---

## P2: Packaging and tooling

### R14 leftovers (packaging the metas and `com.max.xiosprefs`)
- Not tested: toggling an app in the Settings pane, its Dry Run/Apply buttons, the live KDE menu after a toggle, and `xios-x11` with a live X11 session.
- Apps whose `.desktop` file was uninstalled keep a stale Home Screen bundle; not handled.
- A second tap on a Home Screen icon starts another instance (no raise); the owner is fine with that for now.
- Native-window app id matching falls back to the last dot-separated component; apps whose Wayland id differs from their desktop id in another way are untested.

### R15. `preferenceloader` and the apt pin
Deferred. `apt upgrade` would downgrade `preferenceloader` because the LAN repo pins everything at 1005 (`device_pin_content` in `bin/serve-lan-repo.py`). Matters once `com.max.xiosprefs` needs it.

### R20. Mixxx as a desktop app (works; `mixxx 2.6.0~alpha+ios14` installed 2026-11-24)
The owner's iOS Mixxx 2.6 port runs as a desktop window in the Xios session (Wayland, ANGLE, PulseAudio). Full history: `git show 6ef1569:x11/docs/handoff/ROADMAP.md`.

**Source and build**
- **Source (D7):** the owner's checkout `~/repos/mixxx`, branch `ios-desktop` (from `ios`, local; the owner pushes). `recipes/mixxx.mk` clones it from `MIXXX_REPO`; commit there, not in `build_work` (`rebuild-` wipes it) and not as port patches. Dependencies use port patches as usual. The iOS app tree `~/repos/Procursus-mixxx` must not be modified.
- **Loop:** `x11/tools/mixxx-dev-loop.sh` (fetch, ninja, install into the stage, package). `make mixxx-package` alone repackages the old stage (guide, section 1).
- **What the branch does:** `IOS_DESKTOP` hides `APPLE`/`IOS` from CMake so the Linux branches apply; `MIXXX_APP_IOS` (UIKit app only) replaces `Q_OS_IOS`, `MIXXX_APPLE` replaces `__APPLE__` for behaviour, `Q_OS_LINUX` sites also accept `MIXXX_IOS_DESKTOP`; GLES through ANGLE; `~/Music` is created before the first-run chooser; `PulseAudio` is the default sound API. iTunes import is expendable and the first milestone has no MIDI (owner, 2026-11-15).
- **Traps:** install rpath must be in the recipe's cmake flags (a reconfigure outside `make` loses it); the binary needs the GPU entitlements plus the HID set (`build_info/mixxx-ent.xml`); GL needs the wrapper `bin/mixxx` around `mixxx.real` (guide 8.72); the stock `.desktop` used `pasuspender` (8.74). Mixxx reloads a controller script when its file changes, so editing or restoring an installed script re-runs its startup. Closing the window through KWin saves settings; don't kill it.
- **Dependencies:** native recipes, shared and static (owner's rule: a library recipe ships `.dylib` and `.a` where the build allows; `abseil` static-only on purpose). `libprotobuf 3.31.1`, `rubberband`, `mpg123`, `lame` and `fftw` still lack Mixxx-grade packages (some came from the stock repo). `portaudio`'s RemoteIO host is patched in but off by default because it is silent in a plain process.
- If a batch `make` loop is killed mid-setup, work dirs stay half-extracted: use `make rebuild-<pkg>`.

**Open**
- Owner to confirm the S3's physical FX buttons (`+ios11` to `+ios13` fixed three script bugs, tested by a script self-test only), including hold FX plus FX Enable for one deck; Filter loads Echoverb HP until a filter preset is moved to the top of the quick effect list.
- Mixxx: no fonts directory shipped (cramped in plain Qt); the first-run "press Alt" dialog keeps asking; a track given on the command line once failed with a duplicate `track_locations` insert; small initial window; direct RemoteIO audio is now the "iOS Audio" API (2026-12-05, R26 entry; S3 four-channel use untested); `Depends` never checked on a clean iPad. On FFmpeg 7 (`+ios14`) only start and AAC decoding were retested.
- Not tested in Mixxx: MIDI, two decks playing, effects by ear, recording, preferences dialogs (Library 'Add' start folder), Browse view, two sound devices' extra latency, low-latency input. One of three 2026-11-24 recordings of `xios.monitor` was silent, unexplained.
- Audio: main sink on S3 outputs 1-2, plugging the S3 in or out while playing (channel count applies after 5 s idle), `suggestedLatency` below 10 ms. While the mic is active the hardware buffer goes back to 1024 frames (`xios-mediad`). With the S3 attached `xios_mic` records the S3's line input: whether to keep the iPad mic is undecided.
- PulseAudio: `module-stream-restore`, `module-device-restore`, `module-default-device-restore` and `module-suspend-on-idle` `.so` files are missing, so volume/default memory and idle suspend don't work. `xios-session` doesn't restart PulseAudio: kill it by hand after upgrading.
- Mute key: iOS offers no query, so the app assumes unmuted at launch and misses presses while suspended.
- Qt: nothing creates the default folders (Pictures, Movies, Downloads, ...) at session start, as `xdg-user-dirs` does. Not tested: the volume applet's slider, mute and default-device switch by click on `pulseaudio-qt +ios3`, GNOME, frame rate with the GLib loop.
- Sync conflict: `build_info/libprotoc-dev.control` and `protobuf-compiler.control` changed on both sides (ours are for 3.31.1). Force-push those two and write real controls before packaging `libprotobuf`.
- Test leftovers on the iPad, safe to delete: `~/.mixxx.fresh-firstrun-test`, `~/.mixxx.fresh-ios10-test`, helper binaries and logs in `/var/jb/tmp/`, the track `Test Beat 120bpm.wav` in `~/Music`.

### R22. Ladybird (`0.1.0~git20261125.492ad9f1+ios6`, installed and working)
The Qt desktop browser as a Wayland window (owner's choice; the UIKit app was not touched). Upstream branch `release/2026.48`, commit `492ad9f1`. The previous port (`b9c913c0`, `+ios7`) is in commit `1aebff1` and `~/.cache/xios-ladybird/patches-ios7`.

**Source and build**
- `recipes/ladybird.mk`, `recipes/skia.mk` (static m148, Metal on, system FreeType, no deb; needs host `gn`), `recipes/dav1d.mk`, `zmij` and `llvm-libc` (no debs). Port series `x11/ports/ladybird/patches`, 9 patches by topic, each with its reason. The JS engine is Rust with an optimizing JIT (`ENABLE_JS_JIT`, on; build with `-DENABLE_JS_JIT=OFF` if it misbehaves). M1/ThinLTO build (needs A14+, `LADYBIRD_CPU`).
- `llvm-ar` because cctools `ar` cannot read response files. HSTS data is downloaded from Chromium's main branch at configure time (not pinned). pdf.js comes from upstream's pinned release.
- The main stack is 1 MiB on iOS: WebContent asks for 8 MiB at link time (`-stack_size`, patch 0010, from `+ios7`), now that ladybird links with ld64 (host `ld64.lld` 23.1.4 still warns "Option `-stack_size' is not yet implemented" and writes 0, which is why `+ios6` and earlier edited LC_MAIN with `tools/macho-stack-size.py`, now unused). iOS forbids `sendfile`. Zones reserve 512 MiB of address space each (upstream 16 GiB). `extended-virtual-addressing` and the VP9 decoder entitlement are in `build_info/ladybird-ent.xml`, which `mpv` shares. `MAP_JIT` fails, `mprotect` JIT works.
- One iteration without `rebuild-`: edit the build tree, delete `.build_complete`, `make ladybird`. Source of truth is the port series; a new patch already present in the tree needs its `.done` file touched. Never delete the CMake cache of a large tree: it changed every compile command (cause not found).
- Shared packages moved for it (owner: one version for everything): `ffmpeg 7.1.5+ios2` with dav1d, `curl 8.22.0+ios1`. The 5.1 FFmpeg libraries are still installed on the iPad and can be removed; the stock Procursus `dav1d 1.0.0` deb in `build_dist` should be deleted. Other users of libcurl were not retested.

**Open**
- YouTube in a window picks AV1 (dav1d, 56-72% of a core) although we report it as not smooth. One `Unsupported protocol` message on claude.ai (not traced; HTTP/3 suspected).
- Not tested on this version: Google and claude.ai sign-in (Google worked on the old one), PDF zoom, long sessions, audible audio, a real keyboard, trackpad or touch, the on-screen keyboard, downloads, file dialogs, printing, clipboard, the GNOME and iosc desktops, launching from the KDE menu or a Home Screen icon (all runs were from SSH).
- Cosmetic: a JavaScript `alert` shows the page black behind it instead of dimmed (its native overlay window has no alpha).
- Performance leftovers (tools: `x11/tools/ios-profile`; compare Minstr/s): Xios's display link (~1.4%, 80 wakes/s) runs with nothing open; pausing it needs an event-driven `PresentView.tick`. In KWin: panel blur, ANGLE. In Ladybird: the compositor's full flush plus damage computation, and the UI process copy (a wl_subsurface with the page's IOSurface would remove it).
- Cut: WebRTC (its `nix` crate has wrong iOS gates), WebAssembly JIT (gates list macOS and Linux only), AVIF, gamepads (SDL has no joystick backend), notifications (the Freedesktop backend should work here), fontconfig, opening external URL schemes, helper sandboxes. Rust 1.97 instead of the pinned 1.98; FFmpeg 7.1.5 where upstream pins 9.0.2; curl 8.22 where upstream uses 8.23 with patches. Rust LTO can't be linked (std duplicated in every staticlib). JS heap and typed arrays are limited to 1 GiB each.
- The KDE taskbar showed no window in an SSH-started session (`PlasmaWindowManagement protocol hasn't activated in time`); other apps were not checked.
- `bin/serve-lan-repo.py` once rebuilt its index without a deb written in the same second and never looked again: `touch` the deb. Not fixed.

### R23. Patch audit (2026-11-25, in progress)
`PATCH_AUDIT.md` has the findings and, in section 7, what is fixed; the lessons are guide section 15.
- **Not verified:** portmidi `+ios2` needs a MIDI program. openttd `+ios3` opens its window, but no game was played (graphics not downloaded).
- **On the iPad, still:** fuzzel's focus (iosc), gtk4 0002, mpv 0001, Plasma's `kioworkers` (`desktop:/`).
- **At the desk:** the other unneeded patches (section 2), the shared compat package (section 3), Klipper's barcode page (prison is built now).
- **Later (owner): audit the rest of `linux-build/patches`.** Only parts of mutter, gnome-settings-daemon and bun were read. `qt610-cve` was not read either.
- epiphany: not tested: sign-ins, video (off in this build), downloads, long sessions, geary (same WebKit). `webkitgtk-modern +ios6` was built incrementally, not from a clean tree. The recipe was renamed `webkitgtk` on 2026-12-08 (the 2.44 one was deleted); its build tree was moved, not rebuilt, so the debs are still 2.54.0+ios6 (`port-review/WEBKIT-RENAME.md`).

### R24. Compilers on the iPad: what's left
Goal: build ordinary projects on the iPad with their own build systems. Swift 6.4.3 with swift-driver and SwiftPM, clang 21, Rust 1.100, Go 1.27, Python 3.14, ninja, CMake and GNU make are packaged and in use there; open toolchain issues are in `ipad-toolchain-issues.md`.
- **Decided:** languages are C, C++, Rust, Go and Swift, Zig later; Go stays at the newest version; Rust keeps its own LLVM; the Theos SDK on the iPad is the patched 27.2, not packaged; binaries are signed at link time with `general.xml`'s set, plus `get-task-allow` with `XIOS_SIGN_DEBUG=1`.
- **To do:** our own debugserver for lldb (needs `mig`); the SDK hand-copied to the iPad lacks the header availability fixes of `x11/ports/ios-sdk/patches`; there is no `cc` on the iPad unless an alternatives link provides it.
- **Not tested:** clangd, clang-format, clang-tidy, the clang tools, lld, the -dev packages, Embedded Swift, a real Theos `make` on the iPad; `cargo install`, wasm targets, the rust-analyzer LSP inside an editor.
- **Proposal, not tried:** pair clang with libc++ headers newer than the SDK's, linked to the device's libc++ with Apple's availability annotations. The same headers could retire the shims in btop and others (`PATCH_AUDIT.md`, section 3).
- **swift-build** (the engine behind Xcode, wanted by the owner): SwiftPM uses its build server (T11 in `ipad-toolchain-issues.md`); check whether that covers the owner's projects before packaging the whole engine. SwiftUI macros other than `@State` need a plugin that ships only inside Xcode.
- **Host linker:** ld64's ThinLTO keeps more code than lld's, because it uses the legacy libLTO C API; moving it to `lto::LTO` is not done. An LLVM upgrade on the host needs `x11/tools/install-cctools-lto.sh` run again.

### R25. X11 OpenGL programs and Xwayland: what's left
SFML, gl4es and the `XIOS-IOSURFACE` path work under iosc, GNOME and KDE. Which GL library to use, with measurements: `gpu-backends.md`.
- Not tested: several GL windows in one program, a client that exits while its flip is on screen, KWin's `kwin_killer_helper` and dialog helper, Mutter's non-fatal import failure (`+ios22`).
- Two X clients started together while KWin starts Xwayland on demand: the second once got "Can't open display"; not investigated.
- Mutter's auth files and X sockets stay behind when gnome-shell crashes.
- Nested KWin aborts (qFatal in `WaylandEventThread::dispatch`) when iosc goes away under it at `xios-session stop all`.
- After an iPad reboot `/tmp/.X11-unix` is missing and KDE starts without X11 (seen 2026-12-22).
- *Switching back to the Xios app in KDE, the panel sometimes doesn't respond and a colourless launcher stays on screen* (owner, 2026-11-30): not reproduced in five tries on 2026-12-01. Capture KWin and plasmashell logs right after it happens, and note how the switch was made.
- YouTube in Epiphany can't play: WebKitGTK is built without video. It needs GStreamer and its codecs on iOS, a project of its own.
- **SFML on Wayland:** upstream has no backend. Ours would be a big job (an X11 backend is about 3k lines); X11 through Xwayland works, so only on request.

### btop leftovers (`btop 1.4.8+ios5`)
Not done: GPU (`-DBTOP_GPU=OFF`; needs IOReport), killing a process or changing priority from inside btop, the mouse, other themes, a run inside Konsole (tested over SSH with `ssh -tt` only). Patches 0002 (lost keys) and 0003 (kill prompt escape codes) fix upstream bugs and could go upstream.

### R26. Firefox for the Wayland desktops: what's left
State, decisions, patches and plan: **`firefox.md`**.
- Owner to confirm by ear: YouTube, and Mixxx while browsing.
- **KDE desktop froze** (2026-12-04, during the injected Meta/Cmd+Tab test, and once on 2026-12-05 under memory pressure with real-time PulseAudio threads): KWin and plasmashell idle, iosc showing the last frame. Needs a repro with `IOSC_PRESENT_TRACE=1`.
- **The app showed no desktop** (owner, 2026-12-05) while the KDE session was fine: the app reconnected to iosc in a loop (68,526 attaches in 2 h 40 min), with `direct present unavailable: multiple-mapped-surfaces` near the start. Next time, find which side drops the connection before restarting.
- One `pointeruid` crash on Cmd+Space (setting off, stock Spotlight path): not ours as far as checked, not proven.
- **Mixxx through "iOS Audio"** (`libportaudio2 +ios3`, no gaps where PulseAudio had 16 to 21 a minute). Owner to test with the S3: Master on channels 1-2, Headphones on 3-4, whether the device offers 4 outputs (plug it in before opening the preferences), cue, sound while Firefox plays YouTube. Not tested: input through the host, latency over the air, switching back and forth in the preferences.
- `pulseaudio 17.0-9+ios6`'s changelog overstates its fix (the client gaps remained): correct it in the next build.
- Trap for audio tests: Firefox tabs opened by tests pile up and memory pressure ruins the measurement; close Firefox between runs and check `vm_stat`.
- Test leftovers: `tone300` and `tone30m` in Mixxx's library.
- **Queued (owner, 2026-12-10):** video calls (Google Meet does not join) with the iPad's camera and microphone, and screen sharing in every desktop, niri first. Plan in `firefox.md`; postponed to the port-review task.
- **Later option for video:** decoder frames as their own Wayland buffers on a subsurface. `iosc_iosurface` takes only BGRA, so NV12 would need a format, and KWin and iosc would have to draw it. Only if video cost is still worth removing.

### R27. KDE recipes and the X11 requirement of KF6WindowSystem (owner, 2026-12-02; right after R26's frame-copy fix)
Since `kf6-windowsystem +ios2` (Xwayland) every consumer needs `-DAPPLE_FORCE_X11=ON` at configure (FIX_STRATEGIES 8.77); `xdg-desktop-portal-kde` broke on it. Go through every KDE recipe that finds KF6WindowSystem *before* each next rebuilds: add the flags, and check what X11 code they switch on in that package.

### R28. CERN ROOT built on the iPad (works, OpenGL viewer on the GPU, 2026-12-22)
Lives in `~/root` on the iPad (`env.sh`, `build.sh`, `patches/`); the viewer uses the GPU through gl4es, the default.
- Not checked: picking (`GL_SELECT`, emulated in gl4es), gl2ps export, EVE's GL viewer, frame rate.
- Toolchain issues met on the way, with the ones still open, are in `ipad-toolchain-issues.md`; the owner decides which get a package fix.
- `exe-path-not-image-0.diff` could go upstream (macOS hits it with `DYLD_INSERT_LIBRARIES`).
- Old builds to delete once the new one is trusted: `~/root/old-*`.

### R29. niri with Noctalia shell (owner, 2026-12-03; in construction since 2026-12-08, see `niri-noctalia.md`)
A third desktop next to KDE and GNOME: the niri compositor with Noctalia v5. State, plan and questions: `niri-noctalia.md`.

### R31. libxcb and xcb-proto to 1.17 together (owner, 2026-12-17; not started)
Both are at 1.14 (2020); upstream is at 1.17.0 for both. They have to move in one job: libxcb 1.14's `c_client.py` fails on xcb-proto 1.17 (`KeyError: 'xcb_report_level_t'`; tried 2026-12-17, so `xcb-proto` stayed at 1.14.1).
- **Recipes:** `recipes/xcb-proto.mk` is ours. `libxcb.mk` is still Procursus's own (`makefiles/libxcb.mk`): take it over into `recipes/`, with changelogs. It makes 24 library packages and their `-dev` ones. Check its configure flags and file lists against 1.17 (new extension libraries such as `dbe`, dropped ones), and keep every library name the installed packages link.
- **xcb-proto 1.17** installs its `.pc` file in `share/pkgconfig` instead of `lib/pkgconfig`: remove the old one from `build_base`, or the old version is found first.
- **Who uses it:** libX11, cairo, Qt 6, KWin, mutter, libxkbcommon, ffmpeg, the `xcb-util` libraries and others. Compare the exported symbols of every library old against new before installing; with none gone, the dependents need no rebuild.
- **Test on the iPad:** KDE and GNOME sessions start, an X11 program through Xwayland, clipboard between X11 and Wayland, and keyboard layouts. Keep the 1.14 debs at hand to go back.

### R32. Procursus static libraries without Apple-clang bitcode (owner, 2026-12-22; not started)
29 installed `.a` files from stock Procursus `-dev` packages hold LLVM bitcode made by Apple clang 14 (Procursus builds with `-flto=thin` on macOS); no upstream LLVM can compile it, so any static link against them on the iPad fails (`ipad-toolchain-issues.md` P4, question 11). Rebuild those packages here, where the Makefile adds LTO only with `MEMO_FORCE_LTO=1` and no archive in `build_stage` is bitcode, and bump each so the `.a` holds machine code.
- **The 29, by package:** libxxhash-dev, liblz4-dev, libiosexec-dev, libncurses-dev (formw, menuw, ncurses++w, ncursesw, panelw), libintl-dev, libgif-dev, libfftw3-dev (9), libxau-dev, libxdmcp-dev, libxext-dev, libxft-dev, libxpm-dev, libxrender-dev, libxxf86vm-dev, libxcb1-dev, libxcb-glx0-dev, libxcb-shm0-dev. Re-scan with the bitcode check (first archive member starts `dec0170b` or `4243c0de`) over `/var/jb/usr/lib/*.a` on the iPad.
- **Order:** xxhash, lz4, libiosexec, ncurses first (the ones on-device builds link most), then the X11 set as R31 touches libxcb anyway. Each rebuild changes only the `-dev` package's archive; the shared libraries and their users need nothing. No libiosexec source change (owner, 2026-12-13): only the build.
- **Done when:** the re-scan finds no bitcode, and ROOT links with `xxHash_LIBRARY` back to its default (drop the option from `~/root/build.sh`).

### R17. Small cleanups
- The iosc EGL shim's process-wide display cache (4ef068ab) may be unnecessary: its reason (ANGLE refusing a second Metal display) didn't reproduce in probes (`x11/docs/ios-wiki/gpu-and-egl.md`). If it still looks useless, remove it the next time the shim is rebuilt, and check a KDE launch.
- Duplicate control sources (`packages/*/DEBIAN`, `package-*.sh`) can drift from `build_info/`.
- `wesnoth`'s control lists `libiosexec1` twice (Procursus adds it too): harmless. The 2026-11-14 dependency repacks (`libstartup-notification0`, `wesnoth`, `tigervnc`) were not run on the device.
- `dash` crashed once with a bad free in `popstackmark` (`dash-2026-11-05-092303.ips`); stock Procursus. Look only if it recurs.
- Sileo was SIGKILLed once; Krita's "request timed out" while installing was never reproduced. Sileo has never been tested against the LAN server.

### R18. Don't hardcode `/var/jb` in iOS-specific sources
Done for `x11/wayland`, `apps/iosc-desktop/src` and `apps/iosc-shell` with the build-time `ROOT_PATH()` from `apps/shared/root-path/xios-root-path.h` (not `rootless.h`: libroot's preboot paths are about 150 characters and break Unix sockets, which are limited to 104 bytes; roothide would need its own answer). Still literal: the Xios app and `iosc-host` Swift (`Paths.swift`, `CameraBroker.swift`, `HostA11y.swift`, ...), `XSurface.c`, `HostLaunch.c`, `apps/shared` (`XiosProtocol.h`, `iosc_status.c`; Swift can't import a `ROOT_PATH` macro), `packages/xios-fhs`, `linux-build/audio`, `linux-build/media`, `pwquality-stub`, `powerdevil-xiosbacklight`, `ladybird-app` and 20 port patches. `build-panel.sh`, `build-stub.sh` and `build-atspi-dump.sh` don't pass `$XIOS_ROOT_CFLAGS` and stop at the header's `#error`.

---

## P3: Low priority

- **L1. Gwenview video.** Owner confirmed skip, 2026-11-14: `x11/ports/gwenview/patches/0001` cuts video because Qt Multimedia isn't built (`ffmpeg` and `phonon` are). It would need a Qt Multimedia recipe. `dolphin` also lists an unused `phonon4qt6`; decide that together.
- **L2. Performance check.** Deferred by the owner 2026-11-14 (performance looks good). The earlier lag was never measured and its cause is unknown, so there is no before and after. Do it when there's time: one session only, device awake with the app attached; `bin/xios-profile-session kde` and `KWIN_LOG_PERFORMANCE_DATA=1` (it did not reach `kwin_wayland` when exported before `xios-session kde`; the launcher must pass it through); split frame time across plasmashell/QML, KWin, iosc and the app's present; check GPU sync (`xios_metal_sync`) and per-process CPU during a window move, Kickoff and an overview. Hypotheses on record, none proven: CPU-bound QML (old A10 numbers, `docs/handoff/kde-kf6.md:608`), blur and translucency, ANGLE costs, a second desktop running, and the cursor plane (off by default in `iosc`, `IOSC_CURSOR_PLANE=1` enables it). `FrameClock.holding` runs at 10-20 fps (`apps/Xios/Sources/Present/FrameClock.swift:12`), so check whether a transition starts in that range. Resolution and the display clock are ruled out (`fb=2360x1640`, vblank 60 fps).
- **L3. Build the Metal pieces locally.** Owner: do this when there is new MSL code to build, not before. Try the wine Metal compiler (guide, section 13) on `Shaders.metal`, then `default.metallib` for `com.max.xios` and `xios-launcher-tools`. (`angle` no longer needs it: it is built from source with its shaders as text.) Compare against the pinned binaries and test on the iPad before replacing anything. `Assets.car` still needs a Mac's `actool`.
- **L4. Screen recording in GNOME.** Owner: not a priority. Needs GStreamer (core, base, and typelibs taken from a device or a pinned deb, guide 8.58), PipeWire, and mutter rebuilt with PipeWire support. None of the three exists in the build tree. When it is done, delete the override `share/xios/dbus-1/services/org.gnome.Shell.Screencast.service` from `packages/xios-session-stubs`.
- **L5. Package the AT-SPI to VoiceOver daemon.** Owner: low priority. `x11/wayland/xios-a11yd.c`, `wayland/build-atspi-dump.sh` and `wayland/package-a11y-tools.sh` are tracked. Missing: a native Procursus recipe and `build_info/` control for `xios-a11y-tools` (it builds `atspi-dump` and `xios-a11yd`, and needs `libatspi`), so VoiceOver as `mobile` can't be tested. `xios-session` still has `Breaks: xios-a11y-tools (<< 0.2.17)`. Real VoiceOver gestures were never validated (`polish.md`).

## Testing traps worth keeping

- `iosc-input-test` coordinates are physical pixels, not points; `icli screen tap` uses points. `-T` types text (`iosc-input-test "text"` sends physical keys, so Italian gives the wrong characters), `-k` sets only a flag and sends no modifier; use `x11/tools/xios-inject-keys.py` for real modifier presses.
- Click the dock icon (`iosc-input-test -c`) to test a dock launch; `xios-session app` and hand launches bypass D-Bus activation and use `GSETTINGS_BACKEND=memory`. Hand launches must use `HOME=/var/jb/var/mobile`.
- A slot started from an SSH shell shares its process group; a logout's stop can end that SSH command.
- `run-kde-plasma.sh` lines ~950-1278 are one single-quoted `bash -c` script: an apostrophe in a comment there broke a session (guide 8.71).
- A probe built without `-Wl,-rpath,/var/jb/usr/lib` can't load libroot and gets the fallback `/var/jb`, which looks fine.
- Check the clock in screenshots: a frozen one means the image proves nothing. `icli screen shot` shows the real screen; `icli log syslog` shows sandbox denials.
- Krita: `xios-session app krita <file>` drops the file argument. Injected input doesn't move with the dock (open windows add icons), so take positions from a screenshot.
- Don't use `IOSC_DEBUG=1` for performance tests (per-frame readbacks).
- Stale native `iosc` processes: `xios-session stop all` and an `iosc` upgrade stop them now; if one survives, kill it by hand.

## Not Now

- `tigervnc-xorg-extension`: uninstallable because `xserver-xorg-core` is missing. Not a priority.
