# Xios Roadmap

Trimmed 2026-11-13: finished work was removed and lives in the git history. The full earlier text, with every investigation note, is in commit `6cc6594` (`git show 6cc6594:x11/docs/handoff/ROADMAP.md`). Read `AGENT_GUIDE.md` first; it has the workflow, device access and rules, and this file assumes them.

**Evidence labels:** *Confirmed* means seen on the device or in the code. *Likely* means the evidence fits but the cause hasn't been proven: test it before building on it. *Unknown* means it still needs diagnosing.

---

## State of Things

- The work is committed on branch `xios-work` (the first 10 topic commits are `a6fcfff` to `5b28ba9`; `git log` has the rest). No upstream is configured: nothing is pushed as far as the local refs show (2026-11-24).
- **The iPad is back (2026-11-25 afternoon).** Installed and verified there: `btop +ios5`, `gnome-session +ios2`, `swayimg +ios2`, `waybar +ios2`, `imv +ios14`, `foot +ios4`, `fuzzel +ios2` (R23, R26). Installed, not verified: `epiphany +ios6`, `openttd +ios3`, `libportmidi2 +ios2`. `ladybird 0.1.0~git20261125…+ios4` is installed and renders pages; its test list (R22) is mostly open, and the upgrade is not committed.
- Before installing anything: confirm the iPad's and host's addresses (they change with the network), start the LAN server, and rerun `--device` if the host's IP changed (guide, section 10). A KDE or iosc session may be running: check `ps` before stopping anything, the owner may be using it.
- The Metal shader compiler now runs under wine (guide, section 13), so `default.metallib` and `angle` are candidates for local builds (see L3).

## Decisions

- **Decided:** D1 build the Xios app on Linux; D2 Cmd stays Super and Ctrl stays Ctrl (Linux-style); D3 Italian as the default layout; KDE scale is a setting with Auto; commit in topic groups (done).
- **D6. The apt pin on the iPad** (R15): deferred by the owner.
- **R14 (decided 2026-11-14):** build all three: the metas `xios-x11` and `xios-native`, and `com.max.xiosprefs` (the Settings page, which also hosts the layout/scale page for non-KDE desktops).
- **Decided 2026-11-14 (owner's review):** L1 Gwenview video skipped for now; Discover stays unpackaged; L2 performance deferred (it looks good); L3 waits until there is new MSL code to build; R12 is not a priority (the owner mostly uses KDE); R15/D6 stays deferred. Do R17 cleanups and the R1 gaps so debt doesn't accumulate.

- **D7 (2026-11-15):** Mixxx source patches live on a branch (`ios-desktop`, from `ios`) in the owner's checkout `~/repos/mixxx`, which the recipe clones, not in `x11/ports`; the owner pushes (R20).

---

## P0: Owner's test of 2026-11-13 (all confirmed 2026-11-14)

### R19. Meta+Q, and paste in micro
- **Meta+Q: fixed 2026-11-13, owner-confirmed (`com.max.xioscmdq` tweak + `com.max.xios` app; Cmd+H was added in tweak `0.2.0` and app `0.2.2+ios14`, owner-confirmed 2026-11-14; now a Procursus package built with the app and a dependency of it, see guide section 14).** SpringBoard owns Cmd+Q (`-[SpringBoard _handleCommandQ:]`, registered with backboardd as a system key command), so apps never got the Q. `tweaks/XiosCmdQ` hooks that method (and `_handleGotoHomeScreenShortcut:` for Cmd+H) in SpringBoard: while `com.max.xios` is the displayed app it posts the Darwin notification `com.max.xios.cmd-q` (or `com.max.xios.cmd-h`) and skips the system action; other apps keep the stock behaviour. The app (`XiosHardwareKeyboard.forwardCommandQ`) sends Q (or H) to the desktop while Cmd is held.
  - **Rules for SpringBoard tweaks on this host (see guide section 14):** the build host makes old-ABI arm64e, so write them in plain C (no Logos, `@""`, NSLog), and never call `SBS*` client APIs from SpringBoard's main thread (deadlock until the 60 s watchdog; the first working-looking build did exactly that). The `OldABI.dylib` support in ElleKit is installed and must stay: the tweak is an old-ABI binary.
  - SpringBoard's key commands, for reference: Cmd+H, screenshot, Cmd+Ctrl+Q (lock), Cmd+Q, Cmd+Option+D (floating dock). Cmd+Tab is not one of them.
- **Paste in micro adds a newline: fixed in `pasteboard-utils 1.0.0+ios3`, installed.** Upstream `pbpaste` printed `\n` after the text. Now `hello` pastes as 5 bytes. Owner-confirmed inside micro 2026-11-14.

## P1: Awaiting the owner's confirmation or a real-hardware test

- **R2:** neofetch no longer hangs on Konsole (`neofetch 7.3.11+ios2`); Home Screen launches give a zsh login shell and `/var/jb/var/mobile`. The `Terminal Font` line is missing in neofetch because `qdbus` and `qtpaths` aren't on the device.
- **R6:** Cmd alone and Cmd+E work. Konsole prints `s` before Cmd+letter (upstream behaviour, left as is).
- **R7, hardware keyboard:** owner-confirmed working 2026-11-14 (Italian `<` and `\` keys, AltGr; `iso_keys=apple|standard` in `.config/xios/keyboard`). The real on-screen keyboard was not tested. Settings page for other desktops (step 4) is open, see R14.
- **R9:** Krita quits with the X button (Qt dialog fix); owner says it looks good 2026-11-14 (earlier tested by injection only). The autosave recovery dialog is window-modal without a parent, so clicking the main window hides it and Krita looks frozen. A recovered document closed with No leaves its autosave file behind. Other `Q_OS_MAC` guards in Qt's widgets (17 in `dialogs`, 13 in `kernel`, 29 in `widgets`) were not reviewed.
- **R3 / Krita:** one instance per desktop now works by handoff (`krita +ios6`). Open: why the native host (`iosc -native`) never presented and held Krita's lock for 4 days, and native apps outliving their host.
- **GNOME clock:** `xios-session-stubs 0.2.14+ios3` fixes `TZDIR`; retested in a new GNOME session 2026-11-14: the top bar clock matched the device time (22:26).

## P1: Known gaps

### R1. Everything as `mobile`: what's left
- **Checked 2026-11-14 (all on the device, by `icli` taps and screenshots):**
  - *Passed:* tapping the Konsole Home Screen icon opens a native Konsole window as `mobile` (zsh login shell); `systemsettings` from the KDE panel pin opens as `mobile`; the Krita file dialog under iosc opens and lists `/var/jb/var/mobile/Documents` (R10, but see F4); Nautilus and the GNOME clock (below).
  - *Failures, to fix (F1-F7):*
    - **F1. Screencast service failing at every start: silenced 2026-11-14 (`xios-session-stubs 0.2.14+ios6`); recording itself moved to L4.** The owner said screen recording is not a priority. `share/xios/dbus-1/services/org.gnome.Shell.Screencast.service` now overrides the real service (`$PREFIX/share/xios` is first in the GNOME session's `XDG_DATA_DIRS`) with `Exec=/var/jb/usr/bin/false`. Device-tested: a GNOME start no longer logs the Gst error; the shell logs one line, `Error connecting to the screencast service`, and starts normally. Screenshots are unaffected.
    - **F2. The `mutter` preset: removed 2026-11-14.** It was a bring-up harness (bare mutter, flat stage) that no package could run. Removed from `xios-session`, its library, the preset lists in the Xios app, `xios-device`, `xios-profile-session`, the installed file list and recipe, the preflight test, and `run-mutter.sh` itself. GNOME's own mutter, its `XS_MUTTER_*` sockets and `mutter.log` are untouched. Historical notes (`docs/mutter-on-iosc.md`, `docs/handoff/mutter.md`) are kept as they were.
    - **F3. The AT-SPI to VoiceOver daemon is not packaged: moved to L5.**
    - **F4. Windows past the right and bottom edge under iosc: fixed 2026-11-14 (`iosc 0.9.54-22`).** The cascade added 40 + 70 px per window with no check that the window still fit, and placed by buffer origin, not window geometry. `surface_map` now places by geometry, keeps the window inside the work area and wraps the cascade when there is no room. Device-tested: Console, Gwenview, Krita and Krita's Open dialog fit (windows now stack at the same corner, since the default 1100x740 leaves little room). A dialog larger than the work area is still its own size. This also covers R12 under iosc (not retested with the New Image dialog).
    - **F5. Letter placeholder icons: fixed 2026-11-14 (`iosc-shell 0.9.14-9`).** The icon lookup never searched Breeze (`icons/breeze/apps/<size>/`), where `utilities-terminal`, `accessories-calculator` and `preferences-system` live, and the dock and overview used the window's app id (`org.kde.krita`) as an icon name. `panel-icons.h` now searches Breeze and `pi_load_app_id_surface` reads the desktop file's `Icon=`, then the last part of the id. Device-tested in the dock and grid. Micro still has a letter tile: no `micro` icon exists on the device.
    - **F6. A dialog got its own dock entry: fixed 2026-11-14 (`iosc 0.9.54-22`).** `iosc_foreign_toplevel.c` no longer lists toplevels that have a parent, and a focused dialog or popup now marks its parent window as active, so the top bar still shows the right title. Device-tested with Krita's Open dialog.
    - **F7. `xios-session app <name>` failed for an app-started desktop: fixed 2026-11-14 (`xios-session 1.0.86-30`).** With no `--slot`, no live default desktop and exactly one live slot desktop, it now uses that slot. A socket counts as live only if it accepts a connection (a stopped GNOME left `xios-run/wayland-0` behind, which first fooled the check). Device-tested.
  - *Known, seen again:* a desktop started over SSH shows black in the app (KDE, then attach); one started from the New Desktop sheet works. Not retested: Krita icon tap, a real keyboard on the on-screen keyboard.
- Still root: `iosc`, Xwayland (spawned by `iosc`), PulseAudio, `xios-audiod`, `xios-mediad`.
- `kwinrc [Wayland] InputMethod`: fixed 2026-11-14 (`iosc 0.9.54-20`, `xios-session 1.0.86-28`). The entry used to hold a per-slot path and socket; it is now one fixed file (`~/.local/share/xios/ios-inputd.desktop`, command `ios-inputd --proxy`) and `ios-inputd` reads `IOSC_INPUT_SOCK` from KWin's environment. Device-tested with two KDE slots started over SSH: each bridge registered once on its own socket and the first survived the second's start. The keyboard itself was not typed into.
- `org.gnome.Nautilus` activation: confirmed fine 2026-11-14. Activated over the GNOME session bus (as `mobile`), its window opened inside GNOME under the shell's top bar. GNOME has no nested compositor, so the bus already has the right `WAYLAND_DISPLAY`.
- Console on iosc opens partly off screen because of the saved `last-window-size` (see R12).
- GNOME's screencast service logs a missing `Gst` typelib; GStreamer isn't packaged.
- R10 (Krita file dialog under iosc) was not rechecked after R1: `/var/jb` is a symlink into a long preboot path, which can confuse file dialogs.

### R3. Not tested
`ioscd`'s raise logic across sessions; `ioscd-bus` (still one shared bus); KDE and GNOME per-session buses were not rechecked.

### R4. Injected pencil in iosc
An injected pencil stroke (`iosc-input-test -p`) leaves one dab under iosc although Krita receives correct tablet-v2 events (`WAYLAND_DEBUG`): the loss is in Qt or Krita. The next step is a real Pencil under iosc, then Krita's `KisTabletDebugger`. Also *Unknown*: an unexplained freeze seen once (grim returning one frame, clock stuck) around a `kill -9` of Krita.
- Not tested for the KWin Pencil path: tilt, hover, the barrel button, and whether the app's own pointer press for the Pencil (`TouchRouter.swift`) doubles up with the tablet events.
- Krita logs `Cannot get the size of your RAM` (7.5 GB device) and can't write `/var/jb/tmp/krita-opengl.txt`.

### R11. Other cut or failing pieces
- `xwayland` links Mesa GLES (unverified whether it matters; guide 8.45). Check before `xios-x11` in R14.
- `kwin_wayland_wrapper --version` aborts. The session doesn't use it. Low priority.
- Discover isn't packaged, so its panel launcher is pruned. Leave it unless asked.
- Other KDE effects and KWin dialogs weren't tried individually after the Qt Quick OpenGL change; frame rate wasn't measured.
- A held key is released when the input connection closes: use `sleep:<s>` in `xios-inject-keys.py`, or a switcher test closes itself.
- Kickoff's Leave buttons were not clicked, and Log Out from the menu is untested (the dialog was opened over D-Bus).

### R12. Krita's window is larger than the desktop
Not a priority (owner, 2026-11-14: mostly uses KDE). Under KDE it fits. Under iosc it opens past the right and bottom edge, and the New Image dialog's Create button is off screen; the dock also covers the lower canvas. *Unknown* origin: probably Krita's saved geometry or the dockers' minimum size.

### Deploy hazard and black screen (*Confirmed*, not fixed)
- Installing `iosc` restarts `xios-metal-event-broker`; a desktop started before that can't be shown again (the app attaches and drops about twice a second, black screen; guide 8.70). Start a new desktop after an `iosc` upgrade.
- After the app restarts, a running desktop shows black until it next repaints.

---

### Owner's list of 2026-11-24, the rest (done, device-tested)
- **`killall bash` and the constant `sleep 1`** (`xios-session 1.0.86-34`): the KDE supervisor is a bash that holds the session bus (and so the global shortcuts) and polled every second. It now waits in `wait -n` and answers TERM with a no-op; a stop signals the whole group, so KWin ends and the loop with it. `killall bash` leaves the shortcuts working, `stop all` leaves nothing behind. `kded6`, `kactivitymanagerd` and PowerDevil are exec'd, not children of extra bashes. `killall -9 bash` still ends the desktop's bus.
- **mpv (iosc GPU)** (`mpv 0.36.0+ios4`): started without a file it printed usage and exited. Now `--player-operation-mode=pseudo-gui`. It has no on-screen controls (built without Lua) and decodes on the CPU.
- **iOS passwords** (`com.max.xios 0.2.2+ios24`, `xios-session -34`): an "iOS Passwords" sheet over the desktop with real text fields, so iOS AutoFill works, which then types name, Tab, password into the focused desktop field. Opened from the KDE menu (`xios-passwords`, a Darwin notification), the switcher sheet, or Cmd+Option+P. Tested with dummy text; iOS offers its Password key. Not tested: picking a real login (Face ID), the chord, the switcher row. With a hardware keyboard the key is in the bar at the bottom (long-press the pill, Expand, if collapsed).
- **`xios-metal-event-broker` was SIGKILLed once** (21:07, launchd status -9, no jetsam report found, cause unknown) while a desktop ran. The desktop went on until the app restarted, then was black (8.70). A desktop can't survive a broker restart: worth making it re-register its fence.

## P2: Packaging and tooling

### R14. Package what's missing: done 2026-11-14
`xios-x11 0.1.14`, `xios-native 0.1.10` and `com.max.xiosprefs 0.1.1` have native recipes (`recipes/xios-x11.mk`, `xios-native.mk`, `com.max.xiosprefs.mk`; controls in `build_info/`) and are installed from the LAN repo with no unmet dependencies. The Settings pane loads in Settings (Xios entry in the tweak group), talks to `ioscd` (111 launcher candidates) and caused no crash, even with the old-ABI arm64e build. Not tested: toggling an app, the Dry Run/Apply buttons, and `xios-x11` with a live X11 session. R11's Mesa question for `xwayland` is still open. Bug found by the owner and fixed 2026-11-14 (`xios-launcher-tools 0.1.15-6`): Apply used to skip disabled apps without deleting the Home Screen icon a previous sync had made, so unticking an app never removed it. Apply now removes the bundle (`ark` and `krita` were removed on the device). Apps whose `.desktop` file was uninstalled still keep a stale bundle; not handled.

**iOS apps in the KDE launcher (fixed 2026-11-14, `xios-launcher-tools 0.1.15-8`, `xios-session 1.0.86-26`).** `xios-ios-apps` writes one `xios-iosapp-*.desktop` per iOS app into the desktop menu and regenerates them at every session start. The Settings pane lists those entries, but its toggles only fed the Home Screen sync, so unticking an app never hid it. Now the same toggle file (`com.max.xios-launchers.conf`) decides: `xios-ios-apps refresh` skips disabled apps and removes their entries, `xios-launcher-sync` makes no Home Screen bundle for them and runs `refresh` at the end of an Apply, and `--list` still shows hidden apps (`xios-ios-apps hidden`) so they can be switched back on. Tested on the device by script (enable and Apply creates the entry, disable and Apply removes it; all 95 are hidden now); the pane's own buttons and the live KDE menu were not checked. `xios-launcher-sync` now spawns through libiosexec (`xios-iosexec.h`), which scripts need on rootless. A layout/scale page for non-KDE desktops (R7 step 4) would go in this bundle; it is not written.

### Native apps showed a black window (fixed 2026-11-14, `iosc 0.9.54-18`, `xios-launcher-tools 0.1.15-9`)
The Home Screen host binds to the compositor under the app id of its bundle (the desktop entry's `StartupWMClass`, else its file name: `krita`, `konsole`), but Qt/KDE apps report their desktop file id as the Wayland app id (`org.kde.krita`, `org.kde.konsole`; Krita calls `setDesktopFileName`). The compositor matched ids exactly, so no host got the window, and after 30 s the host quit ("launch produced no native window"). `xios_canvas.c` now falls back to a host whose id is the last dot-separated component of the window's id, or the reverse, only when exactly one host qualifies. Device-tested: native Konsole and Krita both open and sit side by side in Split View. Not tested: other apps, and apps whose Wayland id differs from their desktop id in another way. The sync also now finds Breeze-layout icons (`apps/<size>/name`), which gives Konsole its Home Screen icon. Stale native `iosc` and app processes survive `xios-session stop all` (kill them by hand after upgrading `iosc`).

### Home Screen icons: standalone from the icon, in the desktop from the desktop (done 2026-11-14)
Owner's rule: an app with a Home Screen icon opens as a standalone iPad window from the icon (Native) and as a desktop window when started from the KDE launcher. Both work now. The Classic icon (`IOSCLaunch`, opens the app inside the running desktop) was also repaired, but is not the default.
- **Classic icons** were broken twice: the launcher was signed with `com.apple.private.security.no-container`, which makes RunningBoard refuse to start it ("Launch failed", POSIX 111), and `ioscd` answered `ERR active session is not iosc` whenever KDE or GNOME was active. The entitlement is gone from `launcher-ent.xml`, and `handle_launch_request` now starts the app in the active desktop through the `SESSION app` path and brings the Xios app forward. Device-tested: the Classic Konsole icon opened Konsole in the KDE session (seen in a compositor screenshot).
- **Stale registration:** `uicache -a` keeps the registration a bundle id first got, so switching an app between Classic and Native (or changing entitlements) gave "Launch failed" again. `xios-launcher-sync` now runs `uicache -u` on each bundle it rewrites. Tested: classic sync, native sync, then launch works with no manual step.
- **Stale processes:** `xios-session stop all` and an `iosc` upgrade now stop the native compositor (`iosc -native`, started with a bare argv[0] that no pattern matched) and with it its apps, and `stop all` removes the native sockets. Tested both on the device.
- A second tap on an icon starts another instance (no raise); the owner is fine with that for now.
- Open: attaching the Xios app to a KDE session that was started over SSH showed a black screen on the iPad although `grim` saw the desktop (the known black-after-attach case). Start desktops from the app. `setsid` does not exist on the iPad; use `(nohup cmd &)`.

### R15. `preferenceloader` and the apt pin
Deferred. `apt upgrade` would downgrade `preferenceloader` because the LAN repo pins everything at 1005 (`device_pin_content` in `bin/serve-lan-repo.py`). Matters once `com.max.xiosprefs` needs it.

### R20. Mixxx as a desktop app (works; `mixxx 2.6.0~alpha+ios14` installed 2026-11-24)
The owner's iOS Mixxx 2.6 port runs as a desktop window in the Xios session (Wayland, ANGLE, PulseAudio). Trimmed 2026-11-24: the full history, with every measurement and investigation note, is in `git show 6ef1569:x11/docs/handoff/ROADMAP.md`.

**Source and build**
- **Source (D7):** the owner's checkout `~/repos/mixxx`, branch `ios-desktop` (from `ios`, 12 commits, local; the owner pushes). `recipes/mixxx.mk` clones it from `MIXXX_REPO`; commit there, not in `build_work` (`rebuild-` wipes it) and not as port patches. Dependencies use port patches as usual. The iOS app tree `~/repos/Procursus-mixxx` must not be modified.
- **Loop:** `x11/tools/mixxx-dev-loop.sh` (fetch, ninja, install into the stage, package). `make mixxx-package` alone repackages the old stage (guide, section 1).
- **What the branch does:** `IOS_DESKTOP` hides `APPLE`/`IOS` from CMake so the Linux branches apply; `MIXXX_APP_IOS` (UIKit app only) replaces `Q_OS_IOS`, `MIXXX_APPLE` replaces `__APPLE__` for behaviour, `Q_OS_LINUX` sites also accept `MIXXX_IOS_DESKTOP`; GLES through ANGLE; `~/Music` is created before the first-run chooser; `PulseAudio` is the default sound API. iTunes import is expendable and the first milestone has no MIDI (owner, 2026-11-15).
- **Traps:** install rpath must be in the recipe's cmake flags (a reconfigure outside `make` loses it); the binary needs the GPU entitlements plus the HID set (`build_info/mixxx-ent.xml`); GL needs the wrapper `bin/mixxx` around `mixxx.real` (guide 8.72); the stock `.desktop` used `pasuspender` (8.74). Mixxx reloads a controller script when its file changes, so editing or restoring an installed script re-runs its startup. Closing the window through KWin saves settings; don't kill it.
- **Dependencies (2026-11-15):** ported as native recipes, shared and static, `+ios1`, real controls: `taglib soundtouch libmad libid3tag libebur128 portmidi chromaprint libkeyfinder libdjinterop zix serd sord sratom lilv lv2 libmodplug wavpack opusfile hidapi utfcpp microsoft-gsl abseil` (`abseil` static-only on purpose), plus `portaudio` (upstream master, PulseAudio host; the RemoteIO host is patched in but off by default because it is silent in a plain process). Rule (owner): a library recipe ships `.dylib` and `.a` where the build allows. `libprotobuf 3.31.1`, `rubberband`, `mpg123`, `lame` and `fftw` still lack Mixxx-grade packages (some came from the stock repo).
- If a batch `make` loop is killed mid-setup, work dirs stay half-extracted: use `make rebuild-<pkg>`.

**Done and device-tested**
- Full LateNight skin, GL waveforms, beat grid, BPM and key analysis, library, mouse input; audio through the `xios` sink is clean.
- Latency work (`pulseaudio +ios4`, `xios-audio-server 0.1.6`): sink to `xios.monitor` 6-10 ms, over the air about 76 ms median at 128 frames, 0 underruns; output alone estimated at 40-45 ms. Numbers and method are in the guide, section 9. Direct RemoteIO measured 40 ms but bypasses PulseAudio's mixing.
- KDE volume applet, slider, mute key and volume sync with the iPad (several fixes; owner-confirmed for the bar and the switch-back bump). `pulseaudio-qt` is unpatched upstream on the GLib loop (`+ios3`).
- `qtbase` rebuild (`qt6-base 6.10.3-2+ios5`, 2026-11-23): `FEATURE_glib=ON` (GUI apps only; `QT_NO_GLIB=1` falls back) and user folders under `$HOME` (`0004`). Only `qtbase` was rebuilt, the ABI is unchanged. Mixxx's own path helper is removed (`+ios10`).
- Traktor Kontrol S3 (2026-11-23/24): opens (HID entitlements, `+ios9`), owner-confirmed. Headphone cue: second stereo sink `xios.cue` on USB channels 3-4 (`pulseaudio +ios5`, `xios-audiod 0.1.8`; in Mixxx: Main on `Default Sink`, Headphones on `xios.cue`), heard by the owner, latency same as main within measurement.
- S3 FX section (`+ios11` to `+ios13`, 2026-11-24), three script bugs: (1) selecting an effect reset the knobs to the preset's saved value (upstream removed `loaded_chain_preset_preserving_super_knob_value` in `550531e219`; it is back and the script uses it); (2) the preset offset was one too far, now Filter loads the first quick effect preset and FX 1-4 the second to fifth; (3) the initial state read looked like a release of every FX button and left FX 4 selected at startup. Tested by a temporary script self-test with the S3 attached, not by pressing the buttons. All three read as upstream bugs from the code; not reproduced on another platform.

**Open**
- Owner to confirm the S3's physical FX buttons, including hold FX plus FX Enable for one deck; Filter loads Echoverb HP until a filter preset is moved to the top of the quick effect list.
- Mixxx: no fonts directory shipped (cramped in plain Qt); the first-run "press Alt" dialog keeps asking; a track given on the command line once failed with a duplicate `track_locations` insert; small initial window; direct-RemoteIO audio as an option (owner wants a choice) not written; `Depends` never checked on a clean iPad.
- Not tested in Mixxx: MIDI, two decks playing, effects by ear, recording, preferences dialogs (Library 'Add' start folder), Browse view, two sound devices' extra latency, low-latency input. One of three 2026-11-24 recordings of `xios.monitor` was silent, unexplained.
- Audio: main sink on S3 outputs 1-2, plugging the S3 in or out while playing (channel count applies after 5 s idle), `suggestedLatency` below 10 ms. While the mic is active the hardware buffer goes back to 1024 frames (`xios-mediad`). With the S3 attached `xios_mic` records the S3's line input: whether to keep the iPad mic is undecided.
- PulseAudio: `module-stream-restore`, `module-device-restore`, `module-default-device-restore` and `module-suspend-on-idle` `.so` files are missing, so volume/default memory and idle suspend don't work. `xios-session` doesn't restart PulseAudio: kill it by hand after upgrading.
- Mute key: iOS offers no query, so the app assumes unmuted at launch and misses presses while suspended.
- Qt: nothing creates the default folders (Pictures, Movies, Downloads, ...) at session start, as `xdg-user-dirs` does. Not tested: the volume applet's slider, mute and default-device switch by click on `+ios3`, GNOME, frame rate with the GLib loop.
- Sync conflict: `build_info/libprotoc-dev.control` and `protobuf-compiler.control` changed on both sides (ours are for 3.31.1). Force-push those two and write real controls before packaging `libprotobuf`.
- Test leftovers on the iPad, safe to delete: `~/.mixxx.fresh-firstrun-test`, `~/.mixxx.fresh-ios10-test`, helper binaries and logs in `/var/jb/tmp/`, the track `Test Beat 120bpm.wav` in `~/Music`.

### R22. Ladybird (the 2026.48 upgrade is installed and renders pages; most tests open)
The Qt desktop browser as a Wayland window (owner's choice; the UIKit app was not touched). Engine pin `b9c913c0`, the one `docs/ladybird-rebase-2026-10.md` ported. Installed on the iPad.

**Source and build**
- `recipes/ladybird.mk`, `recipes/skia.mk` (static m148, Metal on, system FreeType, no deb; needs host `gn`, installed by the owner), `recipes/dav1d.mk` (1.5.3). Port series `x11/ports/ladybird/patches`: 0001-0020 are the creator's engine patches unchanged, 0021 on are ours.
- `+ios3` is a from-scratch `rebuild-ladybird-package` (about 35 min) of the series; it opened Wikipedia on the iPad. The other tests and the measurements below were on `+ios2` or the same code built incrementally.
- The JS interpreter layout is formatted by the target compiler into an object file and extracted (`Meta/extract-interpreter-layout.py`, patch 0021), so nothing runs on the host and the offsets are the target's own.
- Rust: the host's stable toolchain (patch 0025; upstream pins 1.98, 1.97 built it). The four allocator symbols are made weak (`Meta/weaken-rust-allocator.py`); ld64 still prints duplicate-symbol warnings for them. `llvm-ar` because cctools `ar` cannot read response files.
- HSTS data is downloaded from Chromium's main branch at configure time (not pinned).
- `qt6-common.mk` rewrote `qt-ios-iosexec-fixup.h` at every `make`, which rebuilt every object of every Qt package; it is now written only when it changes. Never delete the CMake cache of a large tree: it changed every compile command (cause not found).
- One iteration without `rebuild-`: edit the build tree, delete `.build_complete`, `make ladybird`; a one-file change takes about a minute plus the copy. Source of truth is the port series; a new patch already present in the tree needs its `.done` file touched.

**Tested on the iPad (injected input and screenshots, KDE)**
- HTTPS sites (Wikipedia, ladybird.org, Hacker News), complex scripts, H.264 and AV1 video (muted), WebGL 1 and 2, typing in the address bar, closing the window (no process left). Profile in `/var/jb/var/mobile/{.config,.cache,.local/share}/Ladybird`.
- **Page drawing is now on the GPU** (Skia Metal, patch 0031). Same scrolling page at 2358x1389, app attached at 60 Hz, presented frames counted in the UI's paintEvent, CPU from `proc_pid_rusage`: CPU painting 29 fps (Compositor 58%, UI 3%, KWin 35%); Metal 60 fps (Compositor 39%, UI 19%, KWin 39%). JavaScript's rAF says 60 in both, so don't use it as the measure. `ps` shows 0 CPU for KWin. `--force-cpu-painting` goes back.

**Owner's list of 2026-11-24 (all verified on the device; `+ios5`)**
- **YouTube mobile layout** (no volume slider, only the pause button pauses): the user agent said iPhone and `navigator.platform` iOS. Patch 0034 sends upstream's Linux token. The desktop player, click-to-pause, `m`, `f`, the settings menu work.
- **2K/4K video:** patch 0032 enables upstream's VideoToolbox decoder and its surface path on iOS. VP9 is answered only with the entitlement `com.apple.coremedia.allow-alternate-video-decoder-selection` (`build_info/ladybird-ent.xml`): without it `VTIsHardwareDecodeSupported` says no and session creation returns -12906. A probe decoded 4K VP9 at 165 fps. YouTube 2160p60 fullscreen plays in real time: UI 17%, Compositor 29%, WebContent 29%, MediaServer 15% CPU (KWin not measured). M1 has no AV1 decoder: AV1 is still played on the CPU but reported not smooth, so sites pick VP9.
- **PDF crash:** `load_pdf_document` aborts when `pdfjs/web/viewer.html` is missing; pdf.js came only from vcpkg. The recipe now fetches upstream's pinned pdf.js 5.6.205 with its patch (0035). Tested with a plain PDF, not on Virtuale (login).
- **Cursor over ads:** on the desktop site it shows over an ad and hides after a few idle seconds (YouTube's own). All 16 CSS cursor shapes tried were visible. The mobile player wasn't rechecked.
- **Google sign-in "not secure":** plausibly the iPhone user agent (inconsistent with the Chrome token). An unknown address now gets the normal "Couldn't find this account"; only the owner's real sign-in proves it.

**Shared packages changed for it (owner: one version for everything)**
- `ffmpeg` 5.1.10 to **7.1.5+ios2** with dav1d (sonames 61/61/59/10/5/8). Rebuilt on it and installed: `mixxx +ios14` (starts, reports FFmpeg 7.1.5, decodes an AAC file; playback, S3 and library not retested), `mpv 0.36.0+ios3` (patch 0003; decodes H.264 and AV1 with null outputs, no window tested), `kf6-filemetadata 6.30.0+ios3` (TagLib now a declared dependency) and `libchromaprint1` (both rebuilt only, not exercised). The 5.1 libraries are still installed and can be removed. The stock Procursus `dav1d 1.0.0` deb is also in `build_dist` and should be deleted.
- `curl` 8.7.1 to **8.22.0+ios1** with WebSockets, my decision overnight: 8.7.1 crashed RequestServer (null pointer in `curl_multi_socket_action`). 8.22 drops NTLM, TLS-SRP and SMB by upstream default. `curl -I https://` works; other users of libcurl were not retested. The old debs are in `build_dist/curl`.
- `simdutf`, `simdjson`, `libfmt`, `fast-float` had debs labelled newer than their bytes (guide 8.43): rebuilt at the same version. `libtommath +ios2` exports `mp_set_double`. `wuffs +ios2`.

**Open**
- **Zero-copy presentation: done** (patch 0033, `UI/Qt/WebContentViewIOS.cpp`): the page is an OpenGL `QRhiWidget` in its own native child window, which imports the Compositor's IOSurface through ANGLE (`eglCreatePbufferFromClientBuffer`). `setApi(OpenGL)` must come before the native window exists: Qt's default on Apple is Metal. Not a true zero copy: the GPU copies it into the widget's texture and then its swapchain. WebGL still copies through the CPU (patch 0031).
- Cosmetic: a JavaScript `alert` shows the page black behind it instead of dimmed (its native overlay window has no alpha; adding alpha to the QWindow before creation did not help).
- **Feedback of 2026-11-25** (all installed on the iPad): Google sign-in confirmed by the owner. `ladybird +ios7`: claude.ai crash (style records freed while held: patch 0036, upstream a282c03153 + 06de9c59e4 ported), fields focused by the page take input-method text (0037), observer index (0038), M1/ThinLTO build (0039; needs A14+, `LADYBIRD_CPU`). `mpv +ios6`: LuaJIT on-screen controls, `videotoolbox-copy`, PulseAudio output, FFmpeg 7 audio conversion (had been failing: any remix/resample gave no sound). `kwin +ios12`: window imports cached. `iosc -23`: presentation ack by wakeup. iOS Passwords: the owner never got the username typed (password works, alone or after the username); not looked at.
- **Performance audit of 2026-11-25** (tools: `x11/tools/ios-profile`; Minstr/s is the number to compare, CPU % follows the clock):
  - Nothing open: whole iPad 8-9% of a core; Xios's display link (~1.4%, 80 wakes/s) plus backboardd's 64 wakes/s is the only constant cost of ours. Pausing the link when nothing is dirty needs an event-driven `PresentView.tick` (pacing, clipboard, input traits are polled there).
  - Each presented 60 fps frame costs, after the fixes (Minstr/s): KWin 220 -> 129, iosc 75 -> 45 (1,590 -> 120-230 wakes/s), Ladybird UI 71, Xios 42, backboardd 150. A page with any visible animation (Wikipedia's bookmark dot, unibo.it) pays it all the time.
  - Left in KWin: panel blur (14% of its frame before the import fix), ANGLE. Left in Ladybird: the compositor (530 on Wikipedia: full flush plus damage computation), the UI process (a wl_subsurface with the page's IOSurface would remove it).
  - Idle YouTube page: WebContent 393 -> 277 (intersection observers and animation bookkeeping each frame).
  - PDF zoom step: 707 -> ~560; it is style recomputation of pdf.js's text layer. Speedometer 3.1: 6.06 -> 6.34. The profile is flat, so the engine itself is the limit.
  - **Ladybird upgrade (owner approved, 2026-11-25): ported and built from scratch (LTO, JIT), never run.** `0.1.0~git20261125.492ad9f1+ios1`, upstream branch `release/2026.48`. `+ios7` is what is installed; its deb is in `build_dist`, its patches in `~/.cache/xios-ladybird/patches-ios7` and in commit 1aebff1, its trees in `build_work/.../ladybird-ios7.old` and `build_stage/.../ladybird-ios7.old` (delete them once the new one works).
    - The C++ JS runtime is gone upstream; the engine is Rust, with an optimizing JIT (`ENABLE_JS_JIT`, on). The interpreter layout is computed in the build script, so `extract-interpreter-layout.py` and the host programs are gone. 39 patches became 9, by topic, each with its reason. New recipes `zmij` and `llvm-libc` (no debs); fmt, libtommath, libxml2 and libavformat are no longer used.
    - Probed on the iPad before the owner left: 32 GiB of address space with `extended-virtual-addressing` (now in `ladybird-ent.xml`, which `mpv` shares), `MAP_JIT` fails, `mprotect` JIT works.
    - **Test first:** (1) it starts: the heap must get its fixed address at 32 GiB (the reservation was probed, that exact address was not) and the new Hub process must get its Mach ports; (2) helpers send a task name port where the old port sent none; (3) pages paint (frames are handed over once GPU work is scheduled); (4) WebGL, now on the GPU path (the creator used the CPU one); (5) YouTube VP9 with the new VideoDecoderServer, sound with the new AudioServer; (6) claude.ai, Google sign-in, typing in self-focused fields, PDF zoom, Speedometer 3.1 (was 6.34).
    - **Run on the iPad (2026-11-25):** `+ios1` crashed every page: each zone reserves 16 GiB of address space (one per parsing thread, four per compiling thread), now 512 MiB. `+ios2`: "Call stack size limit exceeded": the main stack is 1 MiB on iOS; `tools/macho-stack-size.py` sets 8 MiB in LC_MAIN, because `ld64.lld` accepts `-stack_size` and writes 0 (cctools `ld64` writes it), and StackInfo trusts `getrlimit`, which doesn't know. `+ios3`: RequestServer killed with SIGSYS: iOS forbids `sendfile` (first use of the disk cache). **`+ios4`**: Wikipedia renders twice, the second time with a disk cache, no errors. Test list items (1) and (3) pass; the others were not run.
    - Cut: WebRTC (its `nix` crate has wrong iOS gates), WebAssembly JIT (its gates list macOS and Linux only), AVIF, gamepads, notifications (the Freedesktop backend should work here). Rust 1.97 instead of the pinned 1.98. FFmpeg 7.1.5: upstream pins 9.0.2 and accepts libavcodec 60-63. Curl 8.22: upstream 8.23 with patches.
    - If the JIT misbehaves, build with `-DENABLE_JS_JIT=OFF`.
  - Rust LTO was tried and can't be linked (std duplicated in every staticlib).
- Not tested: audible audio, a real keyboard, trackpad or touch, the on-screen keyboard, downloads, file dialogs, printing, clipboard, the GNOME and iosc desktops, launching from the KDE menu or a Home Screen icon (all runs were from SSH), long sessions. JS heap and typed arrays are limited to 1 GiB each.
- Cut: AVIF images, WebAssembly JIT, gamepads (SDL has no joystick backend), fontconfig (fonts come from `/System/Library/Fonts` and `/var/jb/usr/share/fonts`), opening external URL schemes, helper sandboxes.
- ImageDecoder and Compositor wrote crash reports when their processes were killed during an early test (mimalloc on a thread during exit); not seen on a normal close.
- The KDE taskbar showed no window during the tests. plasmashell logged `PlasmaWindowManagement protocol hasn't activated in time` in that SSH-started session; other apps were not checked.
- `bin/serve-lan-repo.py` once rebuilt its index without a deb written in the same second and never looked again (mixxx `+ios14`): `touch` the deb. Not fixed.

### R23. Patch audit (2026-11-25, in progress)
`PATCH_AUDIT.md` has the findings and, in section 7, what is fixed; the lessons are guide section 15. Done: `DO_PATCH` and the three Plasma fix scripts fail on a dead edit, and the bugs that could be checked by building.
- **Tested on the iPad (2026-11-25):** GNOME ran over 4 minutes with the 60 s crash limit (no apps opened in it); swayimg draws and uses no CPU after its timer; waybar shows the right local time; imv draws; foot draws 2000 lines with render workers; fuzzel draws and filters typed keys (on KDE).
- **Not verified:** epiphany `+ios6` starts with and without a session bus but loads no page, and neither does `+ios4` (WebKit, not looked into). openttd `+ios3` has no video driver: `xios-sdl2 +ios3` was configured without Wayland, silently (`SDL_VIDEO_DRIVER_WAYLAND` undefined); fix that first. portmidi `+ios2` needs a MIDI program.
- **On the iPad, still:** fuzzel's focus (iosc), gtk4 0002, mpv 0001, Plasma's `kioworkers` (`desktop:/`).
- **At the desk:** the other unneeded patches (section 2), the shared compat package (section 3), Klipper's barcode page (prison is built now).
- **Later (owner): audit the rest of `linux-build/patches`.** Only parts of mutter, gnome-settings-daemon and bun were read. `qt610-cve` was not read either.

### R24. Compilers on the iPad (owner, 2026-11-25; not started)
Goal: build ordinary projects on the iPad with their own build systems (not Procursus packages). **Languages (decided): C, C++, Rust, Go, Swift**; Zig later. Binaries must come out signed with `ldid` and with the needed rpath, without the user doing anything.
**Versions (decided): the newest that works with the iOS 16.5 SDK, without many patches for missing standard library symbols.** Our SDK is the directory `iPhoneOS16.5.sdk`, whose `SDKSettings.json` says 16.4; its libc++ headers are version 15.

| | Upstream on 2026-11-25 | Procursus recipe (not built here) |
|---|---|---|
| clang, lld | LLVM 23.1.6 (ours: 16, from Swift 5.10.1) | Apple LLVM 16, with Swift |
| Rust | 1.100.0 | 1.56.1, marked WIP |
| Go | 1.27.4 | 1.22.4 |
| Swift | 6.4.3 (ours: 5.10.1) | 5.9.2 |

Also there and to be checked for age: `cctools` 1010.6, `ldid`, `cmake` 3.30.2, `meson` 0.64, `ninja` 1.11.1, `make`, `pkg-config`, `tapi`.
- **C++ library (proposal, not tried):** pair clang with libc++ headers newer than the SDK's (clang 16 takes libc++ 16 or so, so fewer gains than with a current one: `std::expected` is in, `ranges::to` is not; check), linked to the device's libc++ with Apple's availability annotations. Header-only features then need no shim, and what needs a newer dylib fails at compile time. Shipping our own libc++ dylib instead would mix two C++ libraries in one process with Qt and the rest. The same headers could retire the shims in KWin, btop and the others (`PATCH_AUDIT.md`, section 3).
- **Decided by the owner (2026-11-25): Swift 5.10.1, and its LLVM 16 as the only clang** (clang 16 is enough for C and C++). swift-build is left out for now; **SwiftPM is ported** (its 5.10.1 `Package.swift` allows iOS 15; watch for `sandbox-exec` and for how it compiles and runs manifests on an iOS host). Go stays at the newest version. **Rust 1.100 with its own LLVM (decided).** For the record, rustc's own check wants LLVM >= 15 (1.75), 16 (1.77, 1.78), 17 (1.79-1.82 checked), 21 (1.100), so **1.78.0 is the newest for LLVM 16**; Apple's fork would also need patches like Torrekie's `02-apple-llvm`.
- **Swift, versions and their LLVM** (read from the release tags): 5.8.1 = 15.0.0, 5.9.2 and 5.10.1 = 16.0.0, 6.0.3 = 17.0.6, 6.1.2 = 19.1.4, 6.2.4 = 19.1.5, 6.4.3 = 21.1.6. Procursus's recipe is 5.9.2, so its LLVM is 16. The owner's memory is right that the docs ask for a given Xcode, hence its SDK ("may change frequently", 6.4.3; 5.9.2's text is stale): that is for *building* Swift. Our SDK belongs to Swift 5.8. 6.4.3's default deployment target is iOS 16.0.
- **Compiling programs with 6.4.3 against our SDK: mostly works** (2026-11-25, official Linux toolchain in `~/.cache/xios-swiftprobe`, `-target arm64-apple-ios16.0`, Swift 5 mode; objects compiled, nothing run on the iPad). It needs `Dispatch.apinotes` and `os.apinotes` from Swift's source in the resource directory, and not the Linux `dispatch`, `os`, `CoreFoundation` and `Block` directories (otherwise: `DispatchQueue` missing, or UIKit compiles that never end).
  - Works: plain Swift, Foundation, Codable/JSON, Dispatch, URLSession, async/await, actors, task groups, regex literals, parameter packs, `if` expressions, noncopyable types, UIKit. Two link with our cctools, against the system Swift libraries.
  - Fails: SwiftUI (one line of its 5.8 interface is rejected), typed throws (the compiler crashes; probably the 5.8 standard library lacks what it calls), `InlineArray` and `Observation` (newer than the SDK; `Observation` needs iOS 17).
  - Idea, not tried: build 6.4.3's own standard library module for iOS, with its availability markings, and link to the system's, which is what Xcode's newer SDKs amount to. It could fix typed throws.
- **Building the compiler for iOS: still unknown**, and the real test of a bump. Start from Procursus's recipe, which cross-compiles 5.9.2 (six small LLVM patches, one Swift). Its native stage asks `xcrun --find swiftc`; here use the Linux toolchain. Order: 5.10.1 (same LLVM 16), then 6.x if it goes well.
- **Owner's goal for Swift: at least build Theos's default Swift iOS app template on the iPad.** The sources of both templates (`application_swift_modern` with UIKit, `application_swiftui`), compiled from this machine for iOS 16: **5.10.1 compiles both**; 6.2.4 and 6.4.3 compile only the UIKit one (SwiftUI's interface: an `os_log` line; not settled whether that is the version or the Linux toolchain's missing pieces). Objects only: not linked, not run.
  - Theos calls `swiftc` itself, but first runs **SwiftPM** (`swift build`, the program also named `swift-build`) to build `vendor/swift-support` (two small tools, 416 lines, no dependencies). So the iPad needs `swiftc` plus either SwiftPM, or those two tools built here and installed where Theos looks (`TARGET_SWIFT_SUPPORT_BIN`, with its marker file). The swift-build engine isn't needed.
  - A real Theos build on this machine fails today: its Swift 5.8 `swift-build` needs `libxml2.so.2`, which the host lacks.
- **swift-build** (`swiftlang/swift-build`, public since 2025-01-28; the engine behind Xcode, wanted by the owner; not the `swift build` command, which is SwiftPM's). Its first release tag is 6.2 (tools version 6.0, so **a 5.9 or 5.10 compiler can't build it**; floor iOS 17), and main wants 6.2 and iOS 18. 25 files of 6.2 and 63 of main import `Synchronization`, whose runtime is iOS 18, so iOS 16 needs a replacement for `Mutex` and atomics at least. 7 files of 6.2 use typed throws, which crashed the probe. SwiftPM also needs to be ported: check whether its native build system covers the owner's projects before taking swift-build on.
- **SDK on the iPad (decided):** the one in Theos, `~/theos/sdks` on the iPad. Not looked at there; the host's Theos one is also `iPhoneOS16.5.sdk` with 16.4 in its metadata.
- **Rust starting point:** [Torrekie's patches](https://github.com/Torrekie/apt.torrekie.com-patches/tree/main/r/rust/rustc) (the owner's pointer; 1.76.0 and 1.79.0, last changed 2024-06-27; file lists and part of the diffs read 2026-11-25). They make `aarch64-apple-ios` a host that builds itself on the device. Good as a map, not as a base:
  - Skip `01-debian` (2,439 lines), `02-apple-llvm` and `06-fake-llvm-config` (they exist to use Apple's LLVM 16), the jemalloc override (marked as working only with Torrekie's builds), and the config (`optimize = false`, nightly channel). It builds for `/usr`, ours is `/var/jb`.
  - Worth reading: `03-rust-tools-darwin19` (554 lines; std `posix_spawn`, bootstrap, cargo, tests of `macos` that should include iOS) and `04-vendor` (3,621 lines: the crates cargo and the tools use that gate on `macos`).
  - The parts `03` and `04` fix tell what breaks for users too: crates that gate on `macos` won't build on an iOS host. Check each against 1.100 first; upstream may have taken some.
  - Plan: cross-build from this machine (bootstrap takes `host = aarch64-apple-ios`) with Rust's own LLVM, and write only the patches it asks for. Proc macros need dylibs loaded by rustc, so they must be signed as they are linked.
- **Go:** check whether the toolchain itself runs on `GOOS=ios` (it spawns processes and needs `/tmp`), and read the Procursus patches.
- **Where to sign:** at link time, so every build system gets it: one linker wrapper that runs the real linker, adds `-rpath /var/jb/usr/lib` unless given, and signs the output with a default entitlement set. `rustc` takes it through `-C linker`, Go through `-linkmode=external -extld`; Go's internal linker would bypass it. Anything that edits a binary after linking (`strip`, `install_name_tool`, CMake's install step rewriting rpaths) breaks the signature and needs the same.
- **Entitlements (decided):** Procursus's `general.xml`, the same our packages get; debug builds add `get-task-allow` (lets a debugger attach; the debugger itself is what needs `task_for_pid-allow`). Debug is chosen only by an environment variable (owner; name to be picked, e.g. `XIOS_SIGN_DEBUG=1`), not guessed from the binary: on Darwin the debug information stays in the object files or a `.dSYM`.

### R25. SFML for the Wayland desktops (owner, 2026-11-25; not started)
No recipe exists. SFML 3's Unix backend is X11 (plus DRM); whether there is a Wayland backend upstream has to be checked first. If not: a Wayland backend of ours (window, input, EGL through the iosc shim), or XWayland as a stopgap. SFML's own iOS backend is UIKit and is not what we want, so its `APPLE`/`IOS` detection has to be steered away, as for Mixxx (guide, "Per application"). Dependencies in the tree: `freetype`, `flac`, `libvorbis`, `openal-soft` (only for SFML 2).

### R26. btop bugs (owner, 2026-11-25; fixed in `+ios5`, verified on the iPad)
Both are upstream's code (1.4.8) and show up only here. The earlier explanations in this section were wrong.
- **Keys lost when a key is tapped fast.** Not two presses read together: they are lost 150 ms apart too. *Reproduced* in a pty (30 Downs at 300/150/150/80/40 ms): 29, 10, 13, 12, 26 arrive, all 30 on the laptop. `Runner::run` triggers the drawing thread and waits at most 10 ms for it to become `active`; `Input::process` then calls `run` a second time ("proc", then "cpu"), and if the thread hasn't started, `Config::unlock` copies the thread's old selection over the new one. On the iPad the thread often starts later than 10 ms (62 of 150 times; why is unknown). *Fix (patch 0002):* `run` waits until the thread has taken the job. 30 of 30 at 300, 150, 80 and 40 ms.
- **The kill confirmation draws its buttons at the far left.** `Mv::save` and `Mv::restore` in `btop_tools.hpp` are globals built from `Fx::e`, which is defined in `btop_tools.cpp`: the order of initialisation between files is not defined, and here the header's copies come first, so the prompt prints a bare `s` and `u` instead of the escape codes. Seen in the raw output on the iPad; correct on the laptop. Fix (patch 0003): literals; the raw output now has the codes. Not looked at in a terminal window. Both could go upstream.

### Changelogs in debs (2026-11-23)
`build_info/<pkg>.changelog` is installed by `PACK` (guide, section 11). Present for `mixxx`, `qt6-base`, `kf6-pulseaudio-qt`, `pulseaudio`, `btop`, `xios-audio-server`; other packages get one when next touched. Sileo reads the `SileoDepiction` JSON that `bin/serve-lan-repo.py` generates from it. The production repo has its own route (`changelog` in `repo/meta/<pkg>.json`).

### R21. btop (2026-11-23, `btop 1.4.8+ios4`, installed on the iPad; `+ios4` only adds the changelog)
Procursus's `bpytop` can't install (it needs `python3-psutil`, not in our repo) and is the old Python version, so btop++ is built natively (`recipes/btop.mk`, `build_info/btop.control`, patch `x11/ports/btop/patches/0001`). **Device-tested** over `ssh -tt`, as `mobile` and as `root`: CPU per core, memory, disks, network, battery, the full process list (names, users, memory) and CPU temperatures (about 41-49 °C). No special entitlements: temperatures read through the IOHID thermal sensors with the standard `general.xml` set, so the HID entitlement tried first was dropped (it would also allow observing key events). The patch exists because the SDK's libc++ is version 15: no `std::expected`, `ranges::to` or `views::split` (btop's `Result` type, `ssplit`, `main`, the default-config printer), and the `__MAC_OS_X_VERSION_MIN_REQUIRED` guards are false on iOS, which compiled the sensor code out. Not done: GPU (`-DBTOP_GPU=OFF`; needs IOReport), killing a process or changing priority from inside btop, the mouse, other themes, and a run inside Konsole in the KDE session (tested over SSH only). Testing aid: btop refuses to start without a tty, so `ssh -tt` plus a `q` keystroke, with the stream rendered on the host.

### R17. Small cleanups
- `gen-kf6-recipes.py` is guarded (dry run by default, never overwrites a differing file without `--force`; done).
- Undeclared libraries (`scan-deb-links.py`, 2026-11-05): fixed 2026-11-14 in `libstartup-notification0 0.12+ios3` (`libxcb-util1`, which the iPad was missing; installed there), `wesnoth 1.18.5+ios2` (`libreadline8`, for `libhistory.8`) and `tigervnc 1.11.0+rootless4` (`libice6`, `libsm6`, `libxext6`). Repacked only, not run on the device. The earlier note that the XFCE commit had updated the startup-notification control was wrong. `wesnoth`'s control lists `libiosexec1` twice (Procursus adds it too): harmless.
- The header comment in `recipes/konsole.mk` was wrong (it said no source used Multimedia); fixed 2026-11-14.
- `libtiff` stays at 4.2.0 to match `libtiff5`; revisit only if something needs newer.
- Duplicate control sources (`packages/*/DEBIAN`, `package-*.sh`) can drift from `build_info/`.
- `dash` crashed once with a bad free in `popstackmark` (`dash-2026-11-05-092303.ips`); stock Procursus. Look only if it recurs.
- Sileo was SIGKILLed once; Krita's "request timed out" while installing was never reproduced. Sileo has never been tested against the LAN server.

### R18. Don't hardcode `/var/jb` in iOS-specific sources
Done for `x11/wayland`, `apps/iosc-desktop/src` and `apps/iosc-shell` with the build-time `ROOT_PATH()` from `apps/shared/root-path/xios-root-path.h` (not `rootless.h`: libroot's preboot paths are about 150 characters and break Unix sockets, which are limited to 104 bytes; roothide would need its own answer). Still literal: the Xios app and `iosc-host` Swift (`Paths.swift`, `CameraBroker.swift`, `HostA11y.swift`, ...), `XSurface.c`, `HostLaunch.c`, `apps/shared` (`XiosProtocol.h`, `iosc_status.c`; Swift can't import a `ROOT_PATH` macro), `packages/xios-fhs`, `linux-build/audio`, `linux-build/media`, `pwquality-stub`, `powerdevil-xiosbacklight`, `ladybird-app` and 20 port patches. `build-panel.sh`, `build-stub.sh` and `build-atspi-dump.sh` don't pass `$XIOS_ROOT_CFLAGS` and stop at the header's `#error`.

---

## P3: Low priority

- **L1. Gwenview video (was D4).** Owner confirmed skip, 2026-11-14: `x11/ports/gwenview/patches/0001` cuts video because Qt Multimedia isn't built (`ffmpeg` and `phonon` are). It would need a Qt Multimedia recipe. `dolphin` also lists an unused `phonon4qt6`; decide that together.
- **L2. Performance check (was R8).** Deferred by the owner 2026-11-14 (performance looks good). Animations look smooth to the owner now, but the earlier lag was never measured and its cause is unknown, so there is no before and after. Do it when there's time: one session only, device awake with the app attached; `bin/xios-profile-session kde` and `KWIN_LOG_PERFORMANCE_DATA=1` (it did not reach `kwin_wayland` when exported before `xios-session kde`; the launcher must pass it through); split frame time across plasmashell/QML, KWin, iosc and the app's present; check GPU sync (`xios_metal_sync`) and per-process CPU during a window move, Kickoff and an overview. Hypotheses on record, none proven: CPU-bound QML (old A10 numbers, `docs/handoff/kde-kf6.md:608`), the old 2.75 fractional scale (Auto now gives 2.0), blur and translucency, ANGLE costs, a second desktop running, and the cursor plane (it made animations laggy twice and is off by default in `iosc`, `IOSC_CURSOR_PLANE=1` enables it; worth re-measuring now the third-party cursor tweak is out). `FrameClock.holding` runs at 10-20 fps (`apps/Xios/Sources/Present/FrameClock.swift:12`), so check whether a transition starts in that range. Resolution and the display clock are ruled out (`fb=2360x1640`, vblank 60 fps).
- **L3. Build the Metal pieces locally.** Owner: do this when there is new MSL code to build, not before. Try the wine Metal compiler (guide, section 13) on `Shaders.metal`, then `default.metallib` for `com.max.xios` and `xios-launcher-tools`, and `angle`. Compare against the pinned binaries and test on the iPad before replacing anything. `Assets.car` still needs a Mac's `actool`.

- **L4. Screen recording in GNOME (was F1).** Owner: not a priority. Needs GStreamer (core, base, and typelibs taken from a device or a pinned deb, guide 8.58), PipeWire, and mutter rebuilt with PipeWire support, because mutter's screencast hands frames to the service through PipeWire. None of the three exists in the build tree. When it is done, delete the override `share/xios/dbus-1/services/org.gnome.Shell.Screencast.service` from `packages/xios-session-stubs`.

- **L5. Package the AT-SPI to VoiceOver daemon (was F3).** Owner: low priority. `x11/wayland/xios-a11yd.c` is tracked, and so are `wayland/build-atspi-dump.sh` and `wayland/package-a11y-tools.sh`. What is missing is a native Procursus recipe and `build_info/` control for `xios-a11y-tools` (it builds `atspi-dump` and `xios-a11yd`, and needs `libatspi`), so the package is not in the LAN repo and not on the iPad. With `xios-a11y-force` set and KDE started, no `xios-a11yd` or `at-spi` process ran and `/var/jb/tmp/xios-a11y.sock` did not exist, so VoiceOver as `mobile` can't be tested until the package exists. `xios-session` still has `Breaks: xios-a11y-tools (<< 0.2.17)`. Real VoiceOver gestures were never validated (`polish.md`).

## Testing traps worth keeping

- `iosc-input-test` coordinates are physical pixels, not points; `icli screen tap` uses points. `-T` types text (`iosc-input-test "text"` sends physical keys, so Italian gives the wrong characters), `-k` sets only a flag and sends no modifier; use `x11/tools/xios-inject-keys.py` for real modifier presses.
- Click the dock icon (`iosc-input-test -c`) to test a dock launch; `xios-session app` and hand launches bypass D-Bus activation and use `GSETTINGS_BACKEND=memory`. Hand launches must use `HOME=/var/jb/var/mobile`.
- A slot started from an SSH shell shares its process group; a logout's stop can end that SSH command.
- `run-kde-plasma.sh` lines ~950-1278 are one single-quoted `bash -c` script: an apostrophe in a comment there broke a session (guide 8.71).
- A probe built without `-Wl,-rpath,/var/jb/usr/lib` can't load libroot and gets the fallback `/var/jb`, which looks fine.
- Check the clock in screenshots: a frozen one means the image proves nothing. `icli screen shot` shows the real screen; `icli log syslog` shows sandbox denials.
- Krita: `xios-session app krita <file>` drops the file argument. Injected input doesn't move with the dock (open windows add icons), so take positions from a screenshot.
- Don't use `IOSC_DEBUG=1` for performance tests (per-frame readbacks).

## Not Now

- `tigervnc-xorg-extension`: uninstallable because `xserver-xorg-core` is missing. Not a priority.
