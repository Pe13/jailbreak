# Xios Roadmap

Trimmed 2026-11-26: finished work and superseded notes were removed and live in the git history. The full earlier text, with every investigation note, is in commit `901b749` (`git show 901b749:x11/docs/handoff/ROADMAP.md`); the one before the 2026-11-13 trim is `6cc6594`. Read `AGENT_GUIDE.md` first; it has the workflow, device access and rules, and this file assumes them.

**Evidence labels:** *Confirmed* means seen on the device or in the code. *Likely* means the evidence fits but the cause hasn't been proven: test it before building on it. *Unknown* means it still needs diagnosing.

---

## State of Things

- The work is committed on branch `xios-work`. No upstream is configured: nothing is pushed as far as the local refs show (2026-11-24).
- **Installed and verified on the iPad (2026-11-25/26):** `btop +ios5`, `gnome-session +ios2`, `swayimg +ios2`, `waybar +ios2`, `imv +ios14`, `foot +ios4`, `fuzzel +ios2`, `xios-sdl2 +ios4`, `sdl3 +ios3`, `ladybird 0.1.0~git20261125.492ad9f1+ios6`, `webkitgtk-modern +ios6` (epiphany), `kwin +ios13` (nested output reports the host's physical size; the owner ran a KDE session on it; rotation not tested). Installed, not verified: `libportmidi2 +ios2` (needs a MIDI program; the portmidi change in the worktree is uncommitted).
- **cctools with LTO works, not adopted (proposal).** Full and thin LTO programs run on the iPad and `-stack_size` is written, but Ladybird's WebContent took 951 s of CPU on one core against lld's 641 s on 8 threads. Next, if wanted: use it for small packages, or turn on parallel ThinLTO in ld64 (not looked into).
- **Addresses (change with the network):** iPad 192.168.1.8, host 192.168.1.238. Probe pages are in `~/.cache/xios-ladybird` (`mouse.html`, `probe.html`); serve them with `python3 -m http.server 8099` there.
- Before installing anything: confirm the iPad's and host's addresses, start the LAN server, and rerun `--device` if the host's IP changed (guide, section 10). A KDE or iosc session may be running: check `ps` before stopping anything, the owner may be using it.
- The Metal shader compiler runs under wine (guide, section 13), so `default.metallib` and `angle` are candidates for local builds (see L3).

## Decisions

- **Decided:** D1 build the Xios app on Linux; D2 Cmd stays Super and Ctrl stays Ctrl (Linux-style); D3 Italian as the default layout; KDE scale is a setting with Auto; commit in topic groups.
- **D6. The apt pin on the iPad** (R15): deferred by the owner.
- **Decided 2026-11-14 (owner's review):** L1 Gwenview video skipped for now; Discover stays unpackaged; L2 performance deferred (it looks good); L3 waits until there is new MSL code to build; R12 is not a priority (the owner mostly uses KDE); R15/D6 stays deferred. Do R17 cleanups and the R1 gaps so debt doesn't accumulate.
- **D7 (2026-11-15):** Mixxx source patches live on a branch (`ios-desktop`, from `ios`) in the owner's checkout `~/repos/mixxx`, which the recipe clones, not in `x11/ports`; the owner pushes (R20).
- **D8 (2026-11-26): Swift 6.x on the iPad** (R24). Replaces the 2026-11-25 choice of 5.10.1.

---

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

### R3. Not tested
`ioscd`'s raise logic across sessions; `ioscd-bus` (still one shared bus); KDE and GNOME per-session buses were not rechecked.

### R4. Injected pencil in iosc
An injected pencil stroke (`iosc-input-test -p`) leaves one dab under iosc although Krita receives correct tablet-v2 events (`WAYLAND_DEBUG`): the loss is in Qt or Krita. The next step is a real Pencil under iosc, then Krita's `KisTabletDebugger`. Also *Unknown*: an unexplained freeze seen once (grim returning one frame, clock stuck) around a `kill -9` of Krita.
- Not tested for the KWin Pencil path: tilt, hover, the barrel button, and whether the app's own pointer press for the Pencil (`TouchRouter.swift`) doubles up with the tablet events.
- Krita logs `Cannot get the size of your RAM` (7.5 GB device) and can't write `/var/jb/tmp/krita-opengl.txt`.

### R11. Other cut or failing pieces
- `xwayland` links Mesa GLES (unverified whether it matters; guide 8.45). Check before relying on `xios-x11`.
- `kwin_wayland_wrapper --version` aborts. The session doesn't use it. Low priority.
- Discover isn't packaged, so its panel launcher is pruned. Leave it unless asked.
- Other KDE effects and KWin dialogs weren't tried individually after the Qt Quick OpenGL change; frame rate wasn't measured.
- A held key is released when the input connection closes: use `sleep:<s>` in `xios-inject-keys.py`, or a switcher test closes itself.
- Kickoff's Leave buttons were not clicked, and Log Out from the menu is untested (the dialog was opened over D-Bus).

### R12. Krita's window is larger than the desktop
Not a priority (owner, 2026-11-14: mostly uses KDE). Under KDE it fits. Under iosc the window is now kept inside the work area, but the New Image dialog was not retested and the dock covers the lower canvas. *Unknown* origin: probably Krita's saved geometry or the dockers' minimum size.

### Deploy hazard and black screen (*Confirmed*, not fixed)
- Installing `iosc` restarts `xios-metal-event-broker`; a desktop started before that can't be shown again (the app attaches and drops about twice a second, black screen; guide 8.70). Start a new desktop after an `iosc` upgrade.
- The broker was also SIGKILLed once (2026-11-24 21:07, launchd status -9, no jetsam report, cause unknown) with the same result after the app restarted. Worth making a desktop re-register its fence so it survives a broker restart.
- After the app restarts, a running desktop shows black until it next repaints.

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

**Works on the device:** LateNight skin, GL waveforms, beat grid, BPM and key analysis, library, mouse input, clean audio through `xios` (latency numbers in the guide, section 9), the KDE volume applet and iPad volume sync, the Traktor Kontrol S3 with headphone cue on `xios.cue`.

**Open**
- Owner to confirm the S3's physical FX buttons (`+ios11` to `+ios13` fixed three script bugs, tested by a script self-test only), including hold FX plus FX Enable for one deck; Filter loads Echoverb HP until a filter preset is moved to the top of the quick effect list.
- Mixxx: no fonts directory shipped (cramped in plain Qt); the first-run "press Alt" dialog keeps asking; a track given on the command line once failed with a duplicate `track_locations` insert; small initial window; direct-RemoteIO audio as an option (owner wants a choice) not written; `Depends` never checked on a clean iPad. On FFmpeg 7 (`+ios14`) only start and AAC decoding were retested.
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
- The main stack is 1 MiB on iOS: `tools/macho-stack-size.py` sets 8 MiB in LC_MAIN, because `ld64.lld` accepts `-stack_size` and writes 0. iOS forbids `sendfile`. Zones reserve 512 MiB of address space each (upstream 16 GiB). `extended-virtual-addressing` and the VP9 decoder entitlement are in `build_info/ladybird-ent.xml`, which `mpv` shares. `MAP_JIT` fails, `mprotect` JIT works.
- One iteration without `rebuild-`: edit the build tree, delete `.build_complete`, `make ladybird`. Source of truth is the port series; a new patch already present in the tree needs its `.done` file touched. Never delete the CMake cache of a large tree: it changed every compile command (cause not found).
- Shared packages moved for it (owner: one version for everything): `ffmpeg 7.1.5+ios2` with dav1d, `curl 8.22.0+ios1`. The 5.1 FFmpeg libraries are still installed on the iPad and can be removed; the stock Procursus `dav1d 1.0.0` deb in `build_dist` should be deleted. Other users of libcurl were not retested.

**Verified on the iPad (KDE, injected input):** JIT and recursion, HTTPS sites, WebGL 1 and 2, local 4K VP9 on the hardware decoder, audio through AudioServer, key presses and input-method text (also in fields the page focuses), a PDF opens, claude.ai's login page, YouTube also fullscreen, Speedometer 3.1 at 12.7, clicks under the pointer at `dpr 1.5`.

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
- epiphany: not tested: sign-ins, video (off in this build), downloads, long sessions, geary (same WebKit). `webkitgtk-modern +ios6` was built incrementally, not from a clean tree.

### R24. Compilers on the iPad (owner, 2026-11-25; not started)
Goal: build ordinary projects on the iPad with their own build systems (not Procursus packages). **Languages (decided): C, C++, Rust, Go, Swift**; Zig later. Binaries must come out signed with `ldid` and with the needed rpath, without the user doing anything. Deployment target: iOS 16.0.

| | Upstream on 2026-11-25 | Procursus recipe (not built here) |
|---|---|---|
| clang, lld | LLVM 23.1.6 | Apple LLVM 16, with Swift |
| Rust | 1.100.0 | 1.56.1, marked WIP |
| Go | 1.27.4 | 1.22.4 |
| Swift | 6.4.3 | 5.9.2 |

Also there and to be checked for age: `cctools` 1010.6, `ldid`, `cmake` 3.30.2, `meson` 0.64, `ninja` 1.11.1, `make`, `pkg-config`, `tapi`.

- **Decided:** Go stays at the newest version. **Rust 1.100 with its own LLVM.** SwiftPM is ported; swift-build is left out for now. The C and C++ compiler is the clang of the Swift toolchain (D8 makes that LLVM 17-21 instead of 16).
- **Open decision, now that Swift is 6.x:** Swift 6.4.3's LLVM is 21.1.6, the same major as Rust 1.100 needs. Rust stays on its own LLVM unless the owner wants to try sharing it (Apple's fork would need patches like Torrekie's `02-apple-llvm`).
- **C++ library (proposal, not tried):** pair clang with libc++ headers newer than the SDK's, linked to the device's libc++ with Apple's availability annotations. Header-only features then need no shim, and what needs a newer dylib fails at compile time. Shipping our own libc++ dylib instead would mix two C++ libraries in one process with Qt and the rest. The same headers could retire the shims in KWin, btop and the others (`PATCH_AUDIT.md`, section 3). With a newer SDK (below) part of this comes for free.

**Swift 6.x (D8)**
- **Versions and their LLVM** (read from the release tags): 5.10.1 = 16.0.0, 6.0.3 = 17.0.6, 6.1.2 = 19.1.4, 6.2.4 = 19.1.5, 6.4.3 = 21.1.6. 6.4.3's default deployment target is iOS 16.0. Procursus's recipe cross-compiles 5.9.2 (six small LLVM patches, one Swift); start from it. Its native stage asks `xcrun --find swiftc`; here use the Linux toolchain of the same version.
- **SDK: build with a newer one, target 16.0 (2026-11-26).** The SDK only provides headers, `.tbd` stubs and Swift interfaces; the deployment target (`-target arm64-apple-ios16.0`) decides what the binary may use. APIs newer than 16.0 are availability-marked: a compile error, or a weak link under `if #available`, never a silent crash. Procursus builds this way too. Rules:
  - **The SDK's `.swiftinterface` files must not be newer than the compiler reading them.** The Swift parts of the toolchain (swift-driver, SwiftPM, the swift-syntax pieces of the compiler) import the SDK's Foundation and other interfaces, and a compiler older than the Xcode that made the SDK often can't parse them. The SwiftUI failures below are the reverse mismatch: 6.x rejecting 5.8 interfaces. So: **pick the SDK from the Xcode that shipped the chosen Swift version** (5.10 = Xcode 15.3/15.4 = iOS 17.4/17.5 SDK; 6.0 = Xcode 16.0 = iOS 18.0; 6.1 = Xcode 16.3 = iOS 18.4; 6.2 = Xcode 26; check 6.3 and 6.4 against Apple's release notes).
  - The same rule applies to the SDK on the iPad that the device's `swiftc` compiles users' programs against: it must match the device compiler, so the Theos `iPhoneOS16.5.sdk` (Swift 5.8 interfaces) is not enough for 6.x. **Decided (owner, 2026-11-26): not packaged; the patched 27.2 is in Theos's directory on the iPad, `/var/jb/var/mobile/theos/sdks/iPhoneOS27.2.sdk`** (copied by hand from `make-swift-sdk.sh`'s output), which the toolchain's commands use by default.
  - libc++: the C++ parts are C++17, so newer headers are fine; with a 16.0 target, anything whose runtime needs iOS 17+ is still refused at compile time (as in guide section 8 for WebKit).
  - Swift runtime: with a 16.0 target, programs link against the iPad's own `/usr/lib/swift`. Features whose runtime is newer than 16 are rejected at compile time when the SDK's standard library interface carries the availability markings, which a matching SDK does.
- **The SDK for 6.4.3 (done 2026-11-26): `iPhoneOS27.2.sdk`, made by `x11/tools/make-swift-sdk.sh`** (into `~/.cache/xios-sdks`). theos/sdks stops at 16.5; [xybp888/iOS-SDKs](https://github.com/xybp888/iOS-SDKs) has every SDK to 27.2, with private framework symbols like the Theos ones. Read from each SDK's interfaces: 26.5 = Apple Swift 6.3.2, 27.0 and 27.1 = 6.4.0, **27.2 = 6.4.2**. `.tbd` files are still version 4 and list `arm64-ios` (27.0's list only arm64e: don't use it); deployment targets 15.0 and up. Two patches, both in the script:
  - The zip has only arm64e Swift interfaces; arm64 copies are made with the target fixed and `-target-arch-variant arm64e.x1` dropped (301 modules).
  - From 27.0 on, `@State` is a macro whose plugin (`SwiftUIMacros`) ships only inside Xcode. Its three declarations are removed, so `@State` is the property wrapper again. Other SwiftUI macros (`@Entry`, `@Animatable`, `#Preview`, `@Previewable`) still need that plugin and fail if used: write our own plugin if a project needs them.
  - Resource dir: leave `shims` **out**. Clang turns module map subdirectory search off for this SDK, so `<resource>/shims` is never found ("no such module 'SwiftShims'"); without it swiftc adds `-isystem <SDK>/usr/lib/swift/shims` itself (`ClangImporter.cpp`, "If there are no shims in the resource dir"). Still needed: `Dispatch.apinotes` and `os.apinotes` from Swift's source, and not the Linux `dispatch`, `os`, `CoreFoundation` and `Block` directories.
- **Probe of 6.4.3 against 27.2 (2026-11-26, Linux toolchain, `~/.cache/xios-swiftprobe/probe27.sh`, `-target arm64-apple-ios16.0`, Swift 5 mode):**
  - Compiles: plain Swift, Foundation, Codable/JSON, Dispatch, URLSession, async/await, actors, task groups, regex literals and RegexBuilder, parameter packs, `if` expressions, noncopyable types, **typed throws**, UIKit, **SwiftUI**, and **both Theos templates** (`application_swift_modern`, `application_swiftui`). `InlineArray` and `@Observable` are refused with "only available in iOS 26/17", as they should be.
  - **Ran on the iPad (iOS 16.6)**, linked with our cctools ld64 and `ldid -S`: Foundation and JSON, actors, Dispatch, typed throws, a task group. The templates were compiled only, not linked into apps.
  - Linking needs what Xcode's toolchain ships and the Linux one lacks: `___isPlatformVersionAtLeast` (compiler-rt; Procursus's and Theos's `libclang_rt.ios.a` are too old) and the back-deployment libraries (`libswiftCompatibility*.a`, `stdlib/toolchain/`).
- **Host cross toolchain (2026-11-26, the [kabiroberai/swift-toolchain-linux](https://github.com/kabiroberai/swift-toolchain-linux) method; that repo is where Theos's Linux Swift 5.8 comes from):** the Linux 6.4.3 toolchain plus pieces of swift.org's **macOS** package `swift-6.4.3-RELEASE-osx.pkg` (1.6 GB, unpacked with `bsdtar` into `~/.cache/xios-swiftmac/x/tc`; no Mac needed). That package has everything missing above: `usr/lib/swift/iphoneos` (the 6.4.3 standard library for iOS, binary and interface, all `libswiftCompatibility*.a`, `libswiftCompatibilitySpan.dylib`), `usr/lib/clang/21/lib/darwin/libclang_rt.ios.a`, `apinotes` with `Dispatch` and `os`, and a top-level `module.modulemap` (`extern module SwiftShims "shims/module.modulemap"`: that is how Apple's toolchain finds the shims with subdirectory search off).
  - **Installed by `x11/tools/install-swift-toolchain.sh`** into `~/xios-toolchains/swift-6.4.3` (5.3 GB; downloads pinned by sha256, cached in `~/.cache/xios-swift-dl`; about 45 s from the cache). Procursus reads `XIOS_SWIFT_TOOLCHAIN`, `XIOS_SWIFTC`, `XIOS_SWIFT_SDK`, `XIOS_SWIFT_HOST_BIN` (added to the Linux block of its Makefile by `procursus-common-edits.py`); recipes use `$(XIOS_SWIFTC)` where Procursus had `xcrun --find swiftc`. Layout: `usr/` is the Linux toolchain with the macOS `lib/clang/21/lib/darwin` added (so links find compiler-rt); `usr/lib/swift-ios/` is the iOS resource dir (macOS `iphoneos apinotes embedded swiftToCxx FrameworkABIBaseline migrator`, Linux `host` and `_InternalSwiftScan`, `clang` -> the Linux clang resource dir); `sdk/` the patched 27.2 SDK; `bin/ios-swiftc`, `ios-swift`, `ios-clang`, `ios-clang++` add `-resource-dir`, `-sdk`/`-isysroot`, `-target arm64-apple-ios16.0`, cctools ld64 and `-tools-directory darwin-tools/` (forwarders to cctools `libtool`, `lipo`, ...: the Swift driver runs `libtool` for static libraries, and PATH has GNU's).
  - **No `shims/` and no `module.modulemap` in the resource dir**: SwiftShims then come from the SDK, as with Xcode. With both, a build that also puts `<SDK>/usr/lib` on the include path (SwiftCompilerSources does) gets "redefinition of module 'SwiftShims'".
  - Result: the whole probe and both templates compile against the patched 27.2 SDK, and all five programs link with no extra flags or hand-built objects and run on the iPad (iOS 16.6).
  - Source-only rule (guide): these are prebuilt swift.org binaries. Using them on this host is a build tool; anything that ends up in programs on the iPad (the compat libraries and compiler-rt are static, linked into every user binary) needs the owner's OK, or comes from our own iOS toolchain build. `libswiftCompatibilitySpan.dylib` would have to ship on the iPad for programs that use `Span` on iOS < 26.
  - darwin-tools-linux (the other half of Theos's toolchain) was compared and not adopted: it is the same cctools-port, ld64 and ldid, older than ours (ld64 951.9 vs 955.13). LTO in ld64 isn't needed (lld is used for LTO). **dsymutil**: the host has LLVM 23's in `/usr/bin`; for the iPad, keep `dsymutil` in the package when building the toolchain's LLVM (a debug build could run it in the linker wrapper).
- **The compiler for iOS builds (2026-11-26, recipe `swift-toolchain`; packaged and installed on the iPad, see below).** `make swift-toolchain` (about 1 h 40 min the first time on this host) gives `swift-frontend` (Swift 6.4.3, `minos 16.0`, `sdk 27.2`) and `clang` 21.1.6, linked to the iPad's `/usr/lib/swift`, `libc++` and our `libLLVM.dylib`, `libclang-cpp.dylib` and `lib/swift/host/compiler/lib_Compiler*.dylib` (swift-syntax), all expected in `/var/jb/usr/lib/swift-6.4.3/lib`.
  - How: a native stage (host clang) builds the five tools that run during the build; the iOS stage uses `BOOTSTRAPPING_MODE=HOSTTOOLS` with `$(XIOS_SWIFTC)` for the Swift parts, the toolchain's `ios-clang` for C/C++, the 27.2 SDK, and no iOS standard library (Apple's ships instead). Swift parser, regex parser and macros are on.
  - Traps fixed on the way: `stdlib/public/Cxx` is configured even with the stdlib off (`SWIFT_BUILD_STDLIB_CXX_MODULE=OFF`); `build_base/var/jb/usr/include` holds macOS libc headers copied for the 16.4 SDK, which break against 27.2 (only zstd's headers are given, from a private dir; zlib from the SDK; `CMAKE_FIND_ROOT_PATH` is the SDK alone); the driver's `libtool` and the SwiftShims redefinition (host toolchain, above). Off for now: LibEdit, libffi, libxml2.
  - **On the iPad (hand-copied, not a package):** `swift-frontend --version` and `clang --version` run. With the patched SDK in `/var/jb/tmp/swift-sdk27` and a resource dir in `/var/jb/usr/lib/swift-6.4.3/lib/swift` (Apple's `iphoneos` etc., our clang 21 headers, compiler-rt), `swiftc` **compiles, links (the iPad's ld64 951.9) and runs** a typed-throws plus task-group program (1.5 s) and a Foundation/JSON one (7 s), and compiles **both Theos templates** to objects (UIKit 14 s, SwiftUI 7 s). It warns `using (deprecated) legacy driver`: swift-driver isn't built.
  - The iPad's ld64 951.9 rejected the 27.2 `.tbd` files (`unknown architecture` for `arm64e.x1-ios`, so libSystem was ignored): `make-swift-sdk.sh` now removes that architecture from the target lists (patch 3).
- **Packaged and on the iPad (2026-11-26, `swift-6.4.3 6.4.3+ios4`, LLVM packages `21.1.6+ios2`), tested as `mobile`:** Swift (typed throws, a task group) and C/C++20 (`std::format`) build and run with no `ldid` step, signed with `general.xml`'s 193 entitlements (`XIOS_SIGN_DEBUG=1` adds `get-task-allow`), `/var/jb/usr/lib` rpath added; `lldb` runs a Swift and a C program through Procursus's `debugserver-16`; the `@Observable` macro plugin and both Theos templates compile. Not tested: clangd, clang-format, clang-tidy, the clang tools, lld, the -dev packages, Embedded Swift, a Theos `make` on the iPad.
  - **Packages** (split by `recipes/swift-toolchain/packages.txt`; the split fails on any staged file the manifest does not assign; owner's design): `libllvm21`, `libclang-cpp21`, `libclang1-21`, `libclang-common-21-dev` (built-in headers, Apple's compiler-rt, the signing `ld`), `clang-21`, `clangd-21`, `clang-format-21`, `clang-tidy-21`, `clang-tools-21`, `lld-21`, `llvm-21`, `liblldb-21`, `lldb-21`, `llvm-21-dev`, `libclang-21-dev`, `liblld-21-dev`, `liblldb-21-dev`, `swift-6.4.3` (122 MB), `swift-6.4.3-embedded` (211 MB, optional). `apt install swift clang` pulls only swift-6.4.3, clang-21, libllvm21, libclang-cpp21, libclang-common-21-dev. Commands are versioned in `/var/jb/usr/bin` (`clang-21`, `swiftc-6.4.3`, ...).
  - **Unversioned commands are `update-alternatives`** (owner: highest version by default): the empty packages `clang` (with clang++, clang-cpp), `clangd`, `clang-format`, `clang-tidy`, `lldb`, `swift` (with swiftc) register LLVM 21 / Swift 6.4.3 and Procursus's 16 / 5.9.2 when installed; `update-alternatives --config clang`. `clang`, `lldb` (21.1.6+ios1 and up) replace Procursus's link-only packages of those names; their `build_info` controls and `clangd`/`clang-format`/`clang-tidy`/`swift` replaced the stock ones (`--force-push`).
  - **Wrappers** (patch 0001, compiled in the stage): `bin/xios-tool-wrapper` behind every `/usr/bin` command defaults `SDKROOT` to `$THEOS`, `~/theos` or `/var/jb/var/mobile/theos` `/sdks/iPhoneOS27.2.sdk`; `bin/ld` (clang's linker, found next to it) runs ld64 with `-rpath /var/jb/usr/lib` and signs with `ldid`. They are C programs: iOS refuses to `posix_spawn` a `#!` script (`EPERM`; `ENOENT` with `#!/bin/sh`, which rootless lacks) for callers without libiosexec, clang among them.
  - **Traps fixed on the way:** `lib/swift/clang` must link to `lib/clang/21` (the install leaves headers only; without compiler-rt Swift links fail on `___isPlatformVersionAtLeast`); swift-syntax's dylibs install in `lib/swift/host(/compiler)` but their install names say `lib/` (linked there at stage time); swift-syntax's host libraries are built by the `swift-syntax-lib` target (excluded from all); lldb with Swift support must link clang statically or it aborts (`Option ... registered more than once`; patch 0005), the other tools share libclang-cpp; lldb needs macOS headers the SDK lacks (patch 0002, private `-isystem`), no code-signing check (0003), no `darwin-debug` or shared-cache SPI on iOS (0004, `APPLE_EMBEDDED=ON`); `CLANGD_BUILD_XPC=OFF`; `-dylib_file` for build_base's `@rpath/libzstd`; `SWIFT_LIPO`; test and GPU tools are not built (`<PROJECT>_TOOL_<NAME>_BUILD=OFF`, from the next build on).
  - lldb has no debugserver of its own (building it needs Apple's `mig`): `bin/debugserver` links to `debugserver-16`, which `lldb-21` depends on.
- **Next:** (1) swift-driver (`swiftc` warns `using (deprecated) legacy driver`), then SwiftPM (Swift packages; llbuild, swift-tools-support-core, swift-argument-parser, swift-system, ...); (2) a real Theos `make` on the iPad (SwiftPM or the two `swift-support` tools); (3) our own debugserver (needs `mig`) and libedit for lldb; (4) test clangd, clang-format, clang-tidy, lld and the -dev packages on the iPad; (5) libc++ headers newer than the SDK's (proposal above).
- **Owner's goal: at least build Theos's default Swift iOS app templates on the iPad.** From this machine both compile now (above).
  - Theos calls `swiftc` itself, but first runs **SwiftPM** (`swift build`) to build `vendor/swift-support` (two small tools, 416 lines, no dependencies). So the iPad needs `swiftc` plus either SwiftPM, or those two tools built here and installed where Theos looks (`TARGET_SWIFT_SUPPORT_BIN`, with its marker file). The swift-build engine isn't needed.
  - A real Theos build on this machine fails today: its Swift 5.8 `swift-build` needs `libxml2.so.2`, which the host lacks.
- **SwiftPM:** watch for `sandbox-exec` and for how it compiles and runs manifests on an iOS host.
- **swift-build** (`swiftlang/swift-build`, the engine behind Xcode, wanted by the owner; not SwiftPM's `swift build` command). Its first release tag is 6.2 (tools version 6.0; floor iOS 17), and main wants 6.2 and iOS 18. 25 files of 6.2 and 63 of main import `Synchronization`, whose runtime is iOS 18, so iOS 16 needs a replacement for `Mutex` and atomics at least. 7 files of 6.2 use typed throws. Now reachable with 6.x; check whether SwiftPM's native build system covers the owner's projects before taking it on.

**Rust, Go, signing**
- **Rust starting point:** [Torrekie's patches](https://github.com/Torrekie/apt.torrekie.com-patches/tree/main/r/rust/rustc) (the owner's pointer; 1.76.0 and 1.79.0, last changed 2024-06-27). They make `aarch64-apple-ios` a host that builds itself on the device. Good as a map, not as a base:
  - Skip `01-debian` (2,439 lines), `02-apple-llvm` and `06-fake-llvm-config` (they exist to use Apple's LLVM 16), the jemalloc override (marked as working only with Torrekie's builds), and the config (`optimize = false`, nightly channel). It builds for `/usr`, ours is `/var/jb`.
  - Worth reading: `03-rust-tools-darwin19` (554 lines; std `posix_spawn`, bootstrap, cargo, tests of `macos` that should include iOS) and `04-vendor` (3,621 lines: the crates cargo and the tools use that gate on `macos`). Crates that gate on `macos` won't build on an iOS host for users either. Check each against 1.100 first; upstream may have taken some.
  - Plan: cross-build from this machine (bootstrap takes `host = aarch64-apple-ios`) with Rust's own LLVM, and write only the patches it asks for. Proc macros need dylibs loaded by rustc, so they must be signed as they are linked.
- **Go:** check whether the toolchain itself runs on `GOOS=ios` (it spawns processes and needs `/tmp`), and read the Procursus patches.
- **Where to sign:** at link time, so every build system gets it: one linker wrapper that runs the real linker, adds `-rpath /var/jb/usr/lib` unless given, and signs the output with a default entitlement set. `rustc` takes it through `-C linker`, Go through `-linkmode=external -extld`; Go's internal linker would bypass it. Anything that edits a binary after linking (`strip`, `install_name_tool`, CMake's install step rewriting rpaths) breaks the signature and needs the same.
- **Entitlements (decided):** Procursus's `general.xml`, the same our packages get; debug builds add `get-task-allow`. Debug is chosen only by an environment variable (owner; name to be picked, e.g. `XIOS_SIGN_DEBUG=1`), not guessed from the binary.

### R25. SFML for the Wayland desktops (owner, 2026-11-25; not started)
No recipe exists. SFML 3's Unix backend is X11 (plus DRM); whether there is a Wayland backend upstream has to be checked first. If not: a Wayland backend of ours (window, input, EGL through the iosc shim), or XWayland as a stopgap. SFML's own iOS backend is UIKit and is not what we want, so its `APPLE`/`IOS` detection has to be steered away, as for Mixxx (guide, "Per application"). Dependencies in the tree: `freetype`, `flac`, `libvorbis`, `openal-soft` (only for SFML 2).

### btop leftovers (`btop 1.4.8+ios5`)
Not done: GPU (`-DBTOP_GPU=OFF`; needs IOReport), killing a process or changing priority from inside btop, the mouse, other themes, a run inside Konsole (tested over SSH with `ssh -tt` only). Patches 0002 (lost keys) and 0003 (kill prompt escape codes) fix upstream bugs and could go upstream.

### R17. Small cleanups
- `libtiff` stays at 4.2.0 to match `libtiff5`; revisit only if something needs newer.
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
- **L3. Build the Metal pieces locally.** Owner: do this when there is new MSL code to build, not before. Try the wine Metal compiler (guide, section 13) on `Shaders.metal`, then `default.metallib` for `com.max.xios` and `xios-launcher-tools`, and `angle`. Compare against the pinned binaries and test on the iPad before replacing anything. `Assets.car` still needs a Mac's `actool`.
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
