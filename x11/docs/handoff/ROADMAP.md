# Xios Roadmap

Written 2026-11-05 from the owner's on-device testing. Read `AGENT_GUIDE.md` first; it has the workflow, device access and rules, and this file assumes them.

**Evidence labels:** *Confirmed* means seen on the device or in the code. *Likely* means the evidence fits but the cause hasn't been proven: test it before building on it. *Unknown* means it still needs diagnosing.

---

## State of Things

- Every package the repo defines or modifies is built and served from the LAN repo, except the four in R14. `xios-kde`, `xios-core`, `xios-runtime`, `xios-fhs`, Krita and the KDE apps are installed on the iPad.
- Working in KDE: Konsole and Console as `mobile`, Dolphin, System Settings, Kate, KWrite, Okular, KCalc, Ark, Gwenview, and Krita (opens images, brushes load). The owner confirmed the Krita fixes.
- **Nothing is committed.** Branch `xios-work` has about 490 changed paths, all real work from this effort (see D5). Don't reset or clean.
- The LAN server was not running when this was written, and the iPad was on another network (iPad 10.101.253.201, host 10.101.253.13). `device.env` still says 192.168.1.8. Before installing anything: confirm the addresses, start the server, and rerun `--device` if the host's IP changed (guide, section 10).
- A KDE session and an iosc session were both running on the iPad. Check `ps` before stopping anything: the owner may be using it.

---

## Decisions for the Owner

Ask these when you reach the task that needs them, not all up front. Recommendations are the previous session's view.

- **D1. How to build the Xios app: decided 2026-11-06, built on Linux.** `recipes/com.max.xios.mk` compiles the Swift and C with `~/theos`'s Swift 5.8 and the iOS 16.5 SDK, and reuses `default.metallib`, `Assets.car`, `Info.plist` and the icons from the pinned published deb. `0.2.2+ios2` is installed and starts, built from unchanged source. It hasn't been used in a desktop yet. Changing `Shaders.metal` or the asset catalog would still need a Mac.
- **D2. What Cmd should mean (R6): decided 2026-11-06, Linux-style.** Cmd stays Super so its shortcuts stay usable, Ctrl stays Ctrl, and Qt's labels are corrected to say Ctrl.
- **D3. Keyboard layout (R7): decided 2026-11-06, Italian** as the default.
- **D5. KDE's default scale: decided 2026-11-08, a setting with Auto.** The owner asked for a Xios app setting with an Auto value from the screen's resolution and room for a custom value. Settings > KDE Desktop Scale (`com.max.xios 0.2.2+ios8`) writes `scale=auto` or `scale=<1..4>` to `/var/jb/var/mobile/.config/xios/scale`; `kde_resolve_output_scale` in `run-kde-plasma.sh` (`xios-session 1.0.86-19`) reads it at each KDE start. Auto keeps the desktop about 820 points on its short edge, in 0.25 steps: 2.0 on this 2360x1640 iPad, which gives a 1100x740 desktop (the 80-point inset applies), instead of 800x538 at the old 2.75. Tested by file in a slot: no file and the out-of-range or garbage values give 2, `scale=2.5` gives 2.5. The owner confirmed the Settings section on hardware, 2026-11-08. Live change isn't possible yet: `kscreen-doctor -o` says "Invalid config" on this backend, so the setting offers "Restart KDE to Apply". Still a suspect for R8, unmeasured.
- **D4. Gwenview video** (R11). It's listed under "fix the failing pieces", but it needs Qt Multimedia or similar. Confirm it's worth the size once the cost is known.
- **D5. Committing.** The owner hasn't asked for commits, so don't commit without being told. It's worth raising once: months of work sit uncommitted in one worktree.
- **D6. The apt pin on the iPad** (R15): the owner said "no hurry".

---

## P0: Foundations

These affect how most other findings look, so do them first.

### R1. All apps run as `mobile`, in one place
**Owner's words:** "All apps should be spawned as mobile user not root. I guess that this can be fixed somewhere one time for all the actual and future programs."

**Evidence (*Confirmed*):**
- In a KDE session `plasmashell` and `konsole` run as root, and apps inherit that. Under iosc, Konsole launched through `ioscd` runs as `mobile` (`ps`, same session).
- `drop_to_mobile()` at `apps/iosc-desktop/src/ioscd.c:406` already handles the `LAUNCH` route. This proves clients work as `mobile` under a root compositor.
- Root-specific environment comes from `apps/iosc-desktop/xios-session-lib.sh:478,1730,1796` and `wayland/run-kde-plasma.sh:914,917` (`HOME` and `XDG_CONFIG_HOME` under `/var/jb/var/root`).
- Terminals only look right because `src/xios-user-shell.c` drops privileges for the shell. It's a per-app patch.

**Plan:**
1. Work out which processes really need root. Start from `iosc` and ioscd. Test whether `kwin_wayland`, `plasmashell`, `kded`, `gnome-shell` and helpers can run as `mobile`. `docs/handoff/session-launcher.md:125,236-250` records earlier bus-ownership problems between uids, so read that first.
2. Run the user session as `mobile` so that everything it spawns inherits it (panel launches, KRun, D-Bus activation). If a compositor must stay root, drop privileges at the point where clients are spawned. Per-app wrappers are what we're replacing.
3. Route `xios-session app` through the same path (`xios-session-lib.sh:1796`), so testing over root SSH matches real use.
4. Move config seeding to the `mobile` home, including Plasma defaults and panel pruning. Decide what to do with existing state in `/var/jb/var/root/.config`. Check socket ownership in the runtime dir and the session bus.
5. Reconcile the two `mobile` homes, `/var/jb/var/mobile` and `/var/mobile` (guide, section 12).

**Done when:** on KDE, GNOME and iosc, launched from the panel, the dock, the Home Screen and `xios-session app`, `ps -axo user,command` shows every app as `mobile`. Dolphin has no root warning. A newly installed app needs no per-app config. Also recheck R9 and R10 afterwards.

**Status (2026-11-05): mostly done; the open items are listed below.** Only `iosc` stays root. `xios-user-shell <cmd>` is the single privilege drop, and the KDE, GNOME, Mutter and iosc-shell launchers and `xios-session app` all go through it. The owner confirmed Dolphin, System Settings, Console with Ctrl+D, and seeing GNOME on screen. `/var/jb/var/mobile` is now the only home (guide, section 12): Xios data was moved out of `/var/mobile`, which holds only iOS's files again.

| Tested on the iPad | Result |
|---|---|
| KDE, non-slot | KWin, Plasma and helpers `mobile`; wallpaper and favourites carried over; Kate from Kickoff search `mobile` with `plasmashell` as parent |
| KDE, `xios-session app` | Dolphin, Konsole `mobile`; prompt is `mobile` in the home directory |
| KDE, session death | Killing KWin marks the status `down` and removes the active marker |
| iosc, slot | Wallpaper, bar, dock, bus, helpers `mobile`; KWrite from a dock tap `mobile`; slot stop leaves no processes |
| GNOME, slot | gnome-session, gnome-shell and stubs `mobile`, `GNOME Shell started`, Console `mobile`, no crash report |

Open:
- **Home Screen route, tested 2026-11-06 by sending `LAUNCH` to `ioscd.sock` in a non-slot iosc session; not by tapping an icon:** `konsole`, `org.gnome.Console` and `systemsettings` run as `mobile`, no crash, so the `QSG_RHI_BACKEND` change holds. This found a real bug, see R2. App ids come from `StartupWMClass`, so Konsole's is `konsole`, not `org.kde.konsole`.
- **`systemsettings` from the iosc launcher, tested 2026-11-06:** injected launch from the apps overview runs it as `mobile`, no crash. Not tapped from a dock pin.
- **`run-mutter.sh`:** changed the same way but not run, because no package ships the standalone `mutter` binary.
- **R9 and R10** not rechecked yet.
- **VoiceOver** with the session as `mobile` is untested (a11y logs moved to the runtime dir).
- **Not `mobile`:** Xwayland, when installed, is still spawned by root `iosc`. PulseAudio, `xios-audiod` and `xios-mediad` stay root.

Found and fixed along the way, none caused by `mobile`:
- `dbus` bound session sockets in a root-only directory (now `/var/jb/tmp`, upstream's default).
- `ios-inputd` was refused the keyboard proxy role by a root-only check. It's now identified by its executable, and reconnects at most once a second instead of spinning.
- `libmozjs-115-0` shipped a dangling symlink to the build tree instead of the library.
- `gio-launch-desktop` was built but not packaged.
- `libgnome-bg` and `libgnome-rr` were misfiled in `-dev`.
- `gjs` was missing `GjsPrivate-1.0.typelib`.
- **libffi closures crashed with SIGBUS on this iPad, as root too and whatever the signature** (guide 8.56). Fixed by remapping a dylib's whole `__TEXT`, as libffi PR #621 does. Tested with 3000 GJS callbacks and 3000 `ctypes` closures.
- GNOME's screencast service logs a missing `Gst` typelib. Not fixed: GStreamer isn't packaged.
- **Console froze when its shell exited** (Kickoff route). Closing the last tab renders a thumbnail off screen, and GTK waited forever on an unflushed fence. Fixed by port patch `x11/ports/gtk4/patches/0003-gskglframe-flush-before-waiting-on-fence.patch` (`libgtk-4-1 4.14.5+wl4`), tested with `exit`.

Owner's test report, 2026-11-05, still open:
- **KDE static second cursor, not a Xios bug:** the owner found a third-party tweak on the iPad was overriding the stock cursor and drawing it inside the Xios app too. The owner confirms the iPadOS circle no longer appears while typing, and that the lag is gone with the plane off. Still ours: **animations turned laggy with the cursor plane on, twice (on, off fixed it, on again), cause unknown, so `iosc 0.9.54-8` defaults it off** (`IOSC_CURSOR_PLANE=1` publishes), at the cost of a recomposite per pointer move. Unmeasured, the owner's report only, and it may be worth re-measuring now the tweak is out of the picture.
- **Top-left input (owner's finding), fixed and confirmed by the owner in `com.max.xios 0.2.2+ios3`:** not touches, but pointer motion to (0,0). `handleHover` sent a move for ended and cancelled hovers too, and iPadOS reports (0.0, 0.0) for those (20 of 20 logged). On a desktop that fills the screen that is a real point, so it reached the top-left hot corner. On a 4:3 desktop the point falls in the letterbox and is dropped (invariant 71).
- **GTK4 resize ghosts, fix in `angle ...+xios3`, ghosts confirmed gone by the owner:** GTK keeps its context current between frames and skips `eglMakeCurrent` when nothing changed, and that was the shim's only resize hook. So during a resize the buffer stayed 2569x1656 while `wp_viewport` shrank the window, and GTK drew the new size into a corner of the old buffer, among stale pixels. Qt calls `eglMakeCurrent` every frame, so it was unaffected. The shim now also applies the size from `wl_egl_window`'s `resize_callback` when the calling thread is rendering to that window. Verified with injected drags in a test slot: ghost frames before, 20 buffer resizes and none after, on Console. Text Editor and Konsole opened and took resize drags on the new shim.
- **Console bypassed KWin when opened from the dock, solved in `xios-session 1.0.86-11`, confirmed by the owner in a new session (2026-11-06):** the owner reported that moving Console after a resize returned it to its original size, with no grabbing hand; Text Editor, Konsole and Dolphin were fine. `DBusActivatable` apps are started by the session bus, and in `run-kde-plasma.sh` that bus started with `WAYLAND_DISPLAY` naming iosc, while only plasmashell was switched to KWin. So a dock-launched Console was a direct iosc client (`configure_bounds(1180, 820)` in its trace): above the panel, opening offset, and with no KWin move. The script now runs `dbus-update-activation-environment WAYLAND_DISPLAY=$KWIN_SOCKET` before plasmashell. Verified with injected drags on a dock-launched Console in a test slot: under the panel, hand shown, and move, resize, move keeps the new size. The size revert was never reproduced by injection, but the owner confirms hand, move and size now behave correctly. Before the fix, an injected title-bar drag on the dock-launched window gave an arrow and no move. Sessions started before the fix keep the old behaviour. `org.gnome.Nautilus` is also `DBusActivatable` and should be fixed the same way, but that is not tested. The GNOME session's bus was not checked for the same problem.
- **Testing trap:** `xios-session app kgx` and hand launches do not reproduce a dock launch. They bypass activation, and `app` uses `GSETTINGS_BACKEND=memory`, so they ignore Console's saved size. Click the dock icon (`iosc-input-test -c`) to test the real route. To trace it, run `dbus-update-activation-environment WAYLAND_DEBUG=client` on a test slot's bus; the trace goes to `kde-plasma-<slot>.log`. Hand launches must use `HOME=/var/jb/var/mobile`, since `HOME=/var/mobile` writes outside `/var/jb`.
- **Cursor too big over the terminal (owner's report, 2026-11-06):** over Console's terminal area the cursor is larger than elsewhere. Not new, and not investigated. It was lower priority while two cursors were showing. Leads, not causes: Console runs at a fractional scale of 2.75 (`preferred_scale(330)`) under KWin, so check how GTK sizes its cursor there. Retested by the owner in a new session after the KWin fix above: still too big, so running directly on iosc was not the cause.
- **Key row with a hardware keyboard (R5), fix in `com.max.xios 0.2.2+ios5`, confirmed by the owner:** the row above the keyboard shows only when no physical keyboard is connected (invariant 72). iPadOS's own floating shortcut bar is separate and untouched.
- **Portrait is 4:3, solved in com.max.xios 0.2.2+ios4:** New Desktop's default was a hard-coded 1440x1080, and rotating it gave 1080x1440 (`kde-12c6` log). `com.max.xios 0.2.2+ios4` takes Landscape and Portrait from the screen (1180x820 and 820x1180 here), so 1440x1080 is now only reachable through Custom.
- **GNOME clock:** was one hour behind because `TZDIR` pointed at a missing `/var/jb/usr/share/zoneinfo`. `xios-session-stubs 0.2.14+ios3` uses `/usr/share/zoneinfo`; retest in a new GNOME session.
- **R8:** the owner reports animations are smooth now. Not measured, and the cause isn't known. Still do the before and after measurement.
- **`kwinrc` `[Wayland] InputMethod`** holds a per-slot runtime path, and every KDE start rewrites it. `run-kde-plasma.sh` notes that KWin watches this key, so a second KDE slot can disturb the first one's keyboard bridge. Seen 2026-11-06: the value did change while another session ran. Its `ios-inputd` wasn't restarted and no fault was reported, but not otherwise tested. Not fixed; tests restored it by hand.
- **Injected modifiers:** `iosc-input-test -k 0x64 2` arrives as a plain `d`, so the tool can't send Ctrl. Check this for R4 and R6.
- Console opening partly off screen on KDE: seen on dock launches, which ran directly on iosc until `xios-session 1.0.86-11`. With the fix it opens at the desktop's full size (858x548) and fits. The saved `last-window-size` is still 1100x739 from those iosc runs, until a Console window is next closed normally. The 2569x1656 surface in the earlier note fits that 858x548 window at 2.75 plus its shadow (inferred from the numbers, not measured). Compare R12.

### R2. Terminal environment
**Owner's words:** in KDE, neofetch run as `mobile` tries to create files in root's dir, though not in NewTerm or SSH. In iosc, Konsole shows the wrong path, Up prints escape codes, it starts from `/`, and it may not source `.zprofile`.

**Evidence:**
- *Confirmed:* the iosc Konsole's child is `/var/jb/bin/sh`, which is dash. That explains the escape codes and the prompt. `ioscd.c` hardcodes `prefixed_path(shell, ..., "/bin/sh")` at about line 1649 and exports it as `SHELL` at line 1697. The login shell in `/var/jb/etc/passwd` is zsh.
- *Confirmed:* the fix KDE has, `kde_seed_konsole_profile`, lives only in `wayland/run-kde-plasma.sh:330`, so iosc never gets it.
- *Likely (code reading only):* neofetch. `xios-user-shell` resets `HOME`, `USER`, `LOGNAME` and `SHELL` but not `XDG_CONFIG_HOME`, which stays under root's home, and neofetch uses it (line 39 of the script).
- `ioscd.c:1700` also sets `LANG=C`, which causes Qt's locale warning.

**Plan:** independent of R1, and do this even if R1 lands first:
1. `xios-user-shell` clears or resets the `XDG_*` user directories.
2. ioscd sets `SHELL` from the user's real login shell.
3. Move the Konsole default out of the KDE-only script into a package, as system defaults in `xios-desktop-defaults` (`etc/xdg/konsolerc` and a profile in `share/konsole/`), using `xios-user-shell` as the command so it's a login shell in the home directory.
4. Replace `LANG=C` with a UTF-8 locale that exists on the device.

**Done when:** Console and Konsole on KDE, GNOME and iosc all start a zsh login shell in `mobile`'s home, Up recalls history, `.zprofile` is sourced, and neofetch prints no errors.

**Status (6-11-26): done; The user confirmed that now console and konsole in KDE, GNOME and iosc don't try to create files in root home.**

**neofetch hang on Konsole only (owner's report, 2026-11-06), fixed in `neofetch 7.3.11+ios2`, awaiting the owner's confirmation:** it hung without printing CPU, GPU, Memory and the terminal colors. Its Konsole-only font lookup walks up the parent processes looking for `konsole`. On iOS `ps -o comm=` prints the full path and `ps -o ppid=` pads with spaces, so neither the name check nor the stop at pid 1 ever matched; the walk reached an empty pid, which restarts it from `$PPID`, forever (port patch `0001`). Tested with a real Konsole (`QT_QPA_PLATFORM=offscreen`, as `mobile`, so nothing appears on screen): stock stops after `Terminal: konsole` and was still running at 60 s; patched exits 0 in 2 s and prints CPU, Memory and the colors. Not tested from a visible Konsole window. Patch `0002` fixes `GPU: prin`, because the GPU table had no iPad13,16 entry.
- **Still missing on neofetch:** the `Terminal Font` line on Konsole. The lookup needs `qdbus` and `qtpaths`, which aren't on the device even though `qt6-tools` is installed. Without them neofetch skips the line and carries on.

**Home Screen route was still wrong, fixed 2026-11-06 in `xios-launcher-tools 0.1.15-5`, `konsole 26.08.1+ios3`, `iosc-shell 0.9.14-7`, `xios-session 1.0.86-13`; awaiting the owner's confirmation.** The owner's confirmation above covered routes that had the seeded profile. A Konsole launched through `ioscd` still ran dash, with `SHELL=/var/jb/bin/sh`.
- **Cause (*Confirmed*):** `ioscd` used libSystem's `getpwnam`, which reads `/etc/passwd` and returns `/var/mobile`. `ioscdock` and `xios-user-shell` get libiosexec's `ie_getpwnam`, which returns `/var/jb/var/mobile`. So `ioscd` gave its apps `HOME` and `CFFIXED_USER_HOME` of `/var/mobile`: they missed the seeded Konsole profile and wrote outside `/var/jb` (`konsolerc`, `konsolestaterc`, `systemsettingsstaterc`, `Caches/systemsettings`). Those four were deleted from `/var/mobile`. `State/` was removed too if it ended up empty.
- **Fix:** `ioscd` takes mobile's home and shell from `ie_getpwnam` (added to `sdk/libiosexec.tbd`), and `ioscd` and the shell's launcher export the real login shell as `SHELL`. The Konsole wrapper sets `SHELL` to `xios-user-shell`, because the fallback profile runs `$SHELL`. `kde_seed_konsole_profile` is gone from `run-kde-plasma.sh`.
- **Tested:** `LAUNCH konsole` gives `-zsh` with `HOME=/var/jb/var/mobile`. Console and System Settings launched the same way wrote no new files under `/var/mobile/Library/{Preferences,Caches,Application Support}`, searched two levels deep and leaving out `com.*` names. Konsole in an empty home (`SHELL=xios-user-shell`, set by hand before the wrapper was built) gives `-zsh`. Konsole from the iosc launcher gives `-zsh`, on the new wrapper. KDE's Konsole, which lost the seeding, gives `-zsh` through `xios-session --slot <name> app konsole`; its home still holds the old `Mobile.profile`, so a fresh home on KDE wasn't tested.
- **Plan steps that can't work as written (*Confirmed*):** Qt on Apple platforms ignored `/var/jb/etc/xdg/konsolerc` and `/var/jb/usr/share/konsole/*.profile` in a test with an empty home, so step 3 uses the wrapper instead. `en_US.UTF-8` doesn't exist in `/usr/share/locale` or `/var/jb/usr/share/locale`, so step 4 wasn't done: `LANG=C` stays, with `LC_CTYPE=UTF-8` from the profile.

### R3. Console won't start under iosc
**Owner's words:** "console was looking good but now it doesn't start anymore".

**Evidence (*Likely*):** a bare `kgx` (`mobile`, pid 95085, parent 1, with two zsh children) started at 14:38 was still alive when the iosc session started at 14:49. `kgx` is a single-instance GApplication, and `ioscd` launches use a shared bus. So a new launch probably hands off to the old instance, whose windows open on the old compositor. `ioscd.log` also shows `raise ... (pid live)` behaviour tied to one live pid.

**Plan:** reproduce with one session. Check whether a window appears on the other compositor. Kill the old instance and retry to prove it. Then scope single-instance apps per compositor or slot: a bus per slot, or a launch mode for `kgx` that doesn't hand off. The same check applies to Krita (`qtsingleapp-Kritav-*` locks) and to `ioscd`'s raise logic. Also check panel launches on KDE, where `Exec=kgx` and `DBusActivatable=true` take a different route that hasn't been tested (no `gapplication` on the device).

**Done when:** Console opens on the compositor it was launched from, every time, with another session running or after a restart.

**Status (2026-11-06): cause proven; Console fixed and tested in slots, awaiting the owner's confirmation. Krita stays single-instance.** Console's fix arrived in `iosc-shell 0.9.14-6` and `xios-session 1.0.86-12` (current versions are newer, see R2).
- **Cause (*Confirmed*):** every iosc desktop launched apps on one fixed bus, `/var/jb/tmp/iosc-shell-bus`, which was never stopped with its session. With two iosc slots, launching Console in the second opened another window on the first, and nothing on the second.
- **Fix:** `sd_launch` uses `iosc-shell-bus-<wayland socket name>`, records the daemon's pid in `bus.pid`, and session teardown stops and removes it.
- **Tested with injected launches from the apps overview, in two iosc slots:** each slot gets its own Console and bus; stopping one leaves the other's Console running and removes the stopped slot's bus; after a restart Console opens there again. After `xios-session stop` and the last slot's stop, no `iosc-shell-bus*` directory or daemon was left, though the test didn't confirm a non-slot bus existed at that moment beyond launcher launches having used it.
- **Krita has its own handoff, left as it is on purpose (*Confirmed*):** launching it on a second desktop while it runs on another opens nothing there, and the first instance receives the launch. `qtsingleapp` keys on app and uid only. Port patch `0020`, which added the compositor to that key (`+ios3`), was **a mistake and is reverted in `+ios4`**: I reported it working after seeing only a splash screen. The second instance stays on its splash indefinitely (at 0% CPU after 78 s, no progress), in SQLite's busy wait in `KisResourceCacheDb::addResources`, because both instances share `resourcecache.sqlite`. An instance with a separate `HOME` loads normally. To really get one Krita per desktop, each needs its own resource database, which hasn't been tried. The owner's 'Done when' is about Console, so this doesn't block R3. A second instance could at least be avoided or explained in future.
- **Not tested:** `ioscd`'s raise logic across sessions; `ioscd-bus`, which is still one shared bus, though `ioscd` only serves the active non-slot session. KDE and GNOME have per-session buses already, not retested for this. Console on iosc also opens partly off the right edge (saved `last-window-size`, see R1).

### R4. Injected drag input
**Owner's words:** "We should fix you being unable to inject drag."

**Evidence (*Likely a test error*):** the failed Krita test used `iosc-input-test -D 250 250 650 500`. The tool takes physical pixels, so (250,250) is on Krita's toolbar, and the press would be grabbed there. The brush cursor never moved onto the canvas. `-D` itself sends motion, press, 10 motion steps and release (`wayland/iosc-input-test.c:216`). Nested KWin input hasn't been ruled out as a cause, though.

**Plan:** retry with a drag that starts on the canvas, e.g. from (800,800) to (1400,1100) in `xios-device input drag`, and also try `pencil`. If nothing draws, trace it: iosc input socket to KWin (run the session with `IOSC_DEBUG=1`, which also adds per-frame readbacks, so don't use it for performance tests) to the client. Fix what's broken and add a smoke test.

**Done when:** an injected drag leaves a visible Krita stroke and moves a window in KDE, and works under iosc too. Painting in Krita is itself still untested, so this settles that as well.

**Status (2026-11-06): the drag works; it was a test error, as suspected.** Under iosc, `iosc-input-test -D 800 700 1400 1100` on a new image leaves a clean black stroke (seen in a screenshot), so painting works with mouse input. Under KDE, in a test slot, the same kind of drag also leaves a clean stroke. Injected drags moving a window under KDE are recorded in R1.

**The owner's real Pencil draws under Krita (2026-11-06), but pressure and tilt change nothing: not normal. See 'Pencil' in R11.** The rest of this note is about injected tablet input.

**Open: an injected pencil doesn't draw a stroke (*Confirmed*, cause unknown).** Under KDE the injected pencil left no visible mark and the cursor stayed where the earlier drag ended, so nested KWin may not be passing it on, which wasn't traced. The rest of this note is about iosc. `iosc-input-test -p` on a fresh canvas marks the document modified and leaves one tiny dab at the start point, while the brush cursor ends at the stroke's end. A `WAYLAND_DEBUG` trace shows Krita receiving correct `zwp_tablet_tool_v2` events: `down`, motion with pressure ramping and tilt, `up`, `proximity_out`. So the compositor side looks right and the moves are lost in Qt or Krita. Qt's `qt.qpa.input*` and Krita's logging rules printed nothing per event. Real Pencil input uses the same protocol, so it may fail the same way, but **a real Pencil has not been tried**: that's the next step. Then Krita's `KisTabletDebugger` (`libs/ui/input/kis_tablet_debugger.cpp`).

**Testing traps found:**
- `xios-session app krita <file>` drops the file argument; Krita opens its welcome page.
- Injected input doesn't move with the dock: open windows add dock icons, so take the apps button's position from a screenshot.
- **Unexplained freeze, seen once (*Unknown*):** in a non-slot iosc session at about 13:00, grim kept returning the same frame with the bar's clock stuck, while iosc sat idle in `poll` and clients stayed alive. A traced Krita kept committing but got no frame callbacks. The freeze began around a `kill -9` of Krita and a Krita launch that aborted with no display. The app showed `presented=(home)`, `phase=detached`, but that isn't the cause by itself: other detached sessions kept updating. A clean retry (`kill -9` of Krita, 70 s later) didn't reproduce it, and the aborted launch wasn't retried. Check the clock in screenshots: a frozen one means the image proves nothing.

**Noticed, not investigated:** Krita logs `Cannot get the size of your RAM. Using 1 GiB by default` (on a device with about 7.5 GB) and can't write `/var/jb/tmp/krita-opengl.txt` (`Permission denied`).

---

## P1: Input and Performance

### R5. Hide the key bar when a hardware keyboard is attached
**Owner's words:** the esc/tab bar "is useless when I have an hardware keyboard attached".

**Evidence (*Confirmed*):** the bar is `KeyboardController.accessoryView` (`apps/Xios/Sources/Input/KeyboardInput.swift:29,244`), returned by `PresentView.swift:263`. The app already tracks `GCKeyboard` in `apps/shared/XiosHardwareKeyboard.swift`.

**Plan:** return `nil` when `GCKeyboard.coalesced != nil`, and call `reloadInputViews()` on connect and disconnect (those notifications are already observed). Read `apps/Xios/INVARIANTS.md` first. The code change is small; **the build route is D1**. `apps/iosc-host` may need the same change.

**Done when:** connecting and disconnecting the keyboard shows and hides the bar live, with no effect on the on-screen keyboard without one.

**Status (6-11-26): Done**

### R6. Cmd shortcuts and wrong labels
**Owner's words:** Cmd shortcuts don't work; Konsole displays Shift+Cmd+N but accepts Shift+Ctrl+N.

**Evidence:**
- *Confirmed (code):* the labels are a Qt artifact. On Apple platforms `qkeysequence.cpp` displays `Qt::ControlModifier` as ⌘ and Meta as ⌃, unless `Qt::AA_MacDontSwapCtrlAndMeta` is set. Physical Ctrl arrives over Wayland as Control, so it's labelled ⌘. Krita's "⌘N" has the same cause.
- *Confirmed (code):* physical Cmd (HID `0xe3`, `0xe7`) goes out as the Super modifier bit (`XiosHardwareKeyboard.swift:110`, `iosc.c:4986`), which Qt calls Meta, so it matches no app shortcut.
- *Unknown:* whether iOS delivers all Cmd chords to GameController. System shortcuts such as Cmd+Tab and Cmd+Space may never arrive. Check with `IOSC_DEBUG=1`, which logs each key iosc receives (`iosc: key keysym=...`).

**Plan:** get D2. Both options should be possible in `iosc.c` `handle_key` and `qtbase` without an app rebuild. For the labels, try setting `AA_MacDontSwapCtrlAndMeta` under the Wayland platform in a `qtbase` patch, then check that standard key bindings still behave. Check GTK apps too; they aren't affected by Qt's swap.

**Done when:** every shortcut shown in a Qt menu works when pressed as shown, on KDE and iosc, and the owner's Konsole example works.

**Global shortcuts were off, fixed 2026-11-06 in `xios-session 1.0.86-15` (*Confirmed*).** `run-kde-plasma.sh` started KWin with `--no-global-shortcuts`, from the original port with no reason recorded, so no KDE global shortcut could fire: not Super, and not Alt+F1 either. Removed. With injected keys in a test slot, a Super tap opens the launcher and Super+E opens Dolphin. Super+W showed nothing on an empty desktop, not investigated. Watch for KDE shortcuts now taking keys apps expected. **Real Cmd is still to be confirmed by the owner:** they report Cmd alone did nothing, before this fix, and Cmd+C gives `sc` in Konsole and `c` in Dolphin. Under D2 Cmd+C isn't copy. The `s` in Konsole isn't explained. iPadOS shows its shortcut overlay when Cmd is held; the app reads keys only through `GCKeyboard`'s `keyChangedHandler` and declares no `UIKeyCommand` or `GCEventViewController`. If Cmd still doesn't arrive, check with `IOSC_DEBUG=1` for `keysym=0xffeb`, then try `GCEventViewController`, or `wantsPriorityOverSystemBehavior` on key commands.

**Owner's hardware test after the fix, 2026-11-06:** Cmd alone opens the launcher, Cmd+E opens Dolphin, and `<` and `\\` type correctly. iPadOS's shortcut overlay still shows while Cmd is held and goes when it's released. So iOS does deliver Cmd to GameController. Follow-ups:
- **Cmd+W closed the Xios app:** iPadOS closes the scene. `com.max.xios 0.2.2+ios7` claims the chord with a hidden `UIKeyCommand` (`wantsPriorityOverSystemBehavior`, invariant 73), and the keys still reach the desktop through GameController. Owner confirmed: the app stays open when showing a desktop (the owner accepts that it isn't claimed elsewhere). In KDE Meta+W is Toggle Overview, not close (close is Ctrl+W), so on the desktop it opens Overview, which draws since `kwin 6.7.5+ios8`; see R11. Other iPadOS chords may need the same, and some (Cmd+Tab, Cmd+Space) probably can't be claimed.
- **Option+Tab didn't switch windows:** `kwin.mk` built with `-DKWIN_BUILD_TABBOX=OFF`, no reason recorded, so the switcher didn't exist. ON in `kwin 6.7.5+ios6`. It also needed `kwin-wayland` in `run-kde-plasma.sh`'s Application Support links (`xios-session 1.0.86-16`): Qt on Apple platforms looks for data under `Library/Application Support`, so `Could not load window switcher package "thumbnail_grid"`. KWin's other data in `share/kwin-wayland` was unreachable the same way, which may have hidden other faults. Tested with injected Alt+Tab in a slot, Dolphin over Konsole: Konsole came to the front and stayed. Owner confirmed switching on a hardware keyboard, and that no thumbnail panel appeared; the panel draws since `kwin 6.7.5+ios8`, see R11.
- **Konsole prints `s` with Cmd+letter:** upstream behaviour, not a port bug. `Vt102Emulation.cpp:3312` prepends `\\030@s`, the Emacs Super prefix, when Meta is held, and zsh shows the `s`. Console and Dolphin don't do this. The owner decided to leave it as is (2026-11-06).

**Status (2026-11-06): labels fixed in `qt6-base 6.10.3-2+ios3`, Ctrl shortcuts confirmed by the owner on a hardware keyboard (D2: Linux-style).** Port patch `x11/ports/qtbase/patches/0002` limits `qkeysequence.cpp`'s Apple blocks to `Q_OS_MACOS`, so there is no Ctrl/Meta swap and no glyphs. Krita under KDE now shows `Ctrl+N`, `Ctrl+O`, `Ctrl+Shift+S`, `Ctrl+Alt+S` (seen in screenshots). It also re-enables mnemonics, as on any other Unix (`qt_sequence_no_mnemonics`). `iosc-input-test -k 0x6e 2` did nothing in Krita, the injected modifier limit noted in R1. Its cause is now clear: `-k` sets a flag but sends no modifier key, and KWin derives modifiers from key events. A control in Konsole: flag-only Ctrl+C left `cat` running, a real Ctrl press then C ended it. `x11/tools/xios-inject-keys.py` sends real presses. GNOME's Super is untested. Still unknown whether iOS delivers Cmd chords to GameController (see above).

### R7. Keyboard layout setting, across all desktops
**Owner's words:** the layout is English; "I'd like to do this in all desktops"; KDE says `org.kde.plasma.private.kcm_keyboard` isn't installed, and the setting isn't in System Settings.

**Evidence (*Confirmed*):**
- Layout is hardcoded at `wayland/iosc_input.c:54-55` (`layout = "us"`). The app sends US keysyms from `apps/shared/XiosHardwareKeymap.swift`, and `iosc.c` `handle_key` maps keysyms back to evdev codes through that keymap.
- KWin has its own xkb state from its own config (comment in `handle_key`). Mutter has `ios_compile_keymap` at `wayland/meta-backend-ios.c:275`, which takes a layout.
- The KCM and applet are cut: `linux-build/recipes/plasma-desktop-ios-fixes.sh:96-97` skips the `keyboardlayout` applet package, and line 489 notes the `keyboard` KCM is dropped. The log shows the applet failing to load. XKB data is installed (`symbols/it` exists).

**Plan:**
1. One per-user setting read by iosc at start and by Mutter's backend. KWin gets it through `kxkbrc`, so choose a source of truth and sync the other from it, so that changing it in KDE or elsewhere applies everywhere.
2. Physical keys must not depend on the chosen layout: a US keysym looked up in an Italian keymap gives the wrong key. iosc needs a physical path (a fixed US table to evdev) separate from the path for typed text. `inputLink.key` and `.keyTap`/`.text` are different records on the wire, so this may not need an app rebuild. Confirm that in `iosc.c` and `apps/Xios/Sources/C/IoscInput.c`.
3. Re-enable `kcm_keyboard` and the `keyboardlayout` applet in `plasma-desktop`, working through whatever X11-only parts stopped them (`kcms/keyboard/CMakeLists.txt`).
4. Offer the setting for non-KDE desktops: at least a documented config file, ideally a page in `com.max.xiosprefs` (R14).

**Done when:** after choosing a non-US layout (D3), hardware typing, shortcuts and the on-screen keyboard are all right on KDE, GNOME and iosc, and the layout appears in System Settings.

**Status (2026-11-08): Italian works on iosc, KDE and GNOME, and the System Settings page works: the owner confirmed it on hardware on 2026-11-08 (step 3). Step 4, other desktops, is open (R14).**
- **The setting:** `/var/jb/var/mobile/.config/xios/keyboard`, lines `layout=it` and `variant=`, Italian if the file is absent. `iosc_input.c`, `meta-backend-ios.c` and `run-kde-plasma.sh` (writes `Library/Preferences/kxkbrc` at each KDE start) read it. It is read at session start, so a change needs a new session. gnome-shell's own `set_keymap` request is now ignored in favour of this file.
- **Physical keys:** `iosc_input_lookup` uses a fixed US table, since the app names keys by US keysym; the client's keymap gives them meaning. Mutter does the same (`notify_physical_key`, `libmutter +ios15`).
- **Typed text:** `iosc_input_lookup_text` uses the active layout, levels 0 to 3, with synthetic Shift and AltGr.
- **AltGr:** the wire has one Alt bit. Right Alt held in a layout where it's AltGr now means AltGr (`iosc_input_mod_altgr`). Not tested with a real key.
- **App (`com.max.xios 0.2.2+ios6`):** HID `0x32` was `#`, i.e. Shift+3 through the table, now `\\`'s position; HID `0x64` was `\\`, now `IOSC_KEYSYM_ISO_102ND`.
- **Owner's hardware test, 2026-11-06:** Italian keys good except `<` and, the message was cut off here, presumably `\\`, the Apple ISO swap of HID `0x35` and `0x64`. Keyboard file `iso_keys=apple` or `standard`, defaulting to Apple on layouts other than us, because the app can't tell ANSI from ISO. In `iosc 0.9.54-12` and `libmutter +ios16`, **not yet confirmed by the owner**. Injected on GNOME, US grave gives `<` and the 102nd key gives `\\`. A non-Apple ISO keyboard needs `iso_keys=standard`.
- **Tested by `cat` to a file, in Konsole on an iosc slot and a KDE slot, and in Console on a GNOME slot (`libmutter-14-0 46.0+ios15`; press Escape and click the window first, or the Shell's overview takes the typing):** `-T 'abcXYZ019 @#[]{}|\\<>?/-_:;=+*&%$!()"'` comes out exact. `-k` of US `; ' [ ] \\ <102nd> = - / \`` gives `ò à è + ù < ì ' - \\`. Not tested: shifted or AltGr hardware keys, the real on-screen keyboard.
- **Testing trap:** `iosc-input-test "text"` sends physical key records per character, so under Italian `/` arrives as `-` and `>` as `:`. Use `-T` for text.
- **System Settings page and applet (step 3), owner-confirmed 2026-11-08:** `plasma-desktop 6.7.5+ios16`, `kf6-config +ios2`, `xios-session 1.0.86-18`. Added a layout through the real page in a KDE slot with injected input.
  - **Live apply:** with `it,us` reordered to `us,it` and Apply pressed, the same physical key in the same Konsole went from `ò` to `;` with no restart, and KWin's `/Layouts` reported the new order. This needed `kconfig` built with `-DUSE_DBUS=ON`: upstream defaults it OFF on Apple, so `KConfigWatcher` never fired anywhere in the KDE stack. **Other KDE settings that rely on it may now apply live too, and code that was dormant now runs; watch for anything odd.**
  - **Sync:** `.config/xios/keyboard` holds the primary layout and is written by `kcm_keyboard.cpp` on Apply. `kxkbrc` holds the whole list; `kde_seed_keyboard_layout` rewrites it only if its first layout differs from the file, so hand edits win and a list survives restarts. Tested: a new session after choosing `us` gives `iosc_input: layout us` and KWin `us,it`; editing the file back to `it` gives `it` on both. GNOME and a plain iosc session read the same file but weren't run for this.
  - **Cut, X11-only:** `kded_keyboard`, `tastenbrett` and its Preview buttons (hidden), and X11Helper's X branches, which return nothing on Wayland anyway. So there's no keyboard preview. The `Key Bindings` XKB options page wasn't tried, and whether it applies under KWin is untested.
  - **Short windows:** at the default scale the page has about 420 points of height, and its fixed header and footer left the layout list none. Below 32 grid units the hardware settings hide behind a toolbar button, `Hardware`. See D5.
  - **Applet:** `org.kde.plasma.private.kcm_keyboard` now ships, the import error is gone, and the tray shows `us` when there are two layouts. Clicking it to switch wasn't tried.
- **Not done:** a settings page for other desktops (step 4, R14). The file is the only way to change layout outside KDE.

### R8. Animations are still laggy
**Owner's words:** "Animations are still laggy", at 1180x820 which correctly produces 2360x1640.

**Evidence:**
- *Confirmed, ruled out:* resolution and the display clock. `xios-geom.txt` shows `fb=2360x1640`, and `iosc.status` shows `vblank fps=60 range=30-60` on KDE.
- *Old data:* `docs/handoff/kde-kf6.md:608-614` blames CPU-bound QML and about 30 fps, measured on an A10 iPad. The QML JIT gave only 10-15%. This device is an M1, so measure again and don't assume those numbers hold.
- A second desktop was running at the same time as the owner's test, which may affect it. `FrameClock.holding` is 10-20 fps (`apps/Xios/Sources/Present/FrameClock.swift:12`, used at `PresentView.swift:176`), so check whether a transition starts in that range.

**Plan: measure before changing anything.**
1. One session only, device awake and in the foreground, app attached.
2. Use `bin/xios-profile-session kde` and `KWIN_LOG_PERFORMANCE_DATA=1`. Its CSV exists (a `kwin perf statistics WL-0.csv` was seen in the session's home), though it wasn't found at the first path checked.
3. Split frame time across plasmashell/QML, KWin compositing, iosc and the app's present. Check GPU sync (`xios_metal_sync`) and per-process CPU during a window move, Kickoff, and an overview.
4. Then try the largest suspects one at a time: blur and translucency in the theme, KWin's effects, the 2.75 fractional scale, and ANGLE's costs. Compare with iosc alone and Mutter to see which layer is responsible.

**Owner's report, 2026-11-06: animations look smooth now.** No before and after exists, so nothing can be claimed as improved, and the cause of the earlier lag is unknown. Lower priority unless it returns.

**Status (2026-11-06): not measured, blocked on attaching the app.** `xios-session kde` leaves the app on its home screen (`presented=(home)`, `phase=detached`, pacing `event-loop`), and `xios-device foreground` doesn't change that. The app has no URL scheme, so step 1 needs a tap on the session in the app. Also, `KWIN_LOG_PERFORMANCE_DATA=1` exported before `xios-session kde` did not reach `kwin_wayland`, and no script sets it, so the launcher must pass it through.

**Done when:** a measured before and after is recorded, and the owner agrees it feels smooth. Be honest if a limit turns out to be structural. Don't claim an improvement that wasn't measured.

---

## P2: Missing and Failing Pieces

**Owner's words:** "We need to provide the missing pieces and fix the failing ones you pointed out."

### R9. Krita can't always quit
**Fixed 2026-11-06 in `qt6-base 6.10.3-2+ios3`, tested with injected input on a KDE slot, awaiting the owner's confirmation.** With an unsaved document the X button now shows the Save dialog and No exits the process; with no document File > Quit (keyboard: Up, Enter) exits. Note: the autosave recovery dialog opens before the main window can be used, and clicking the main window raises it over that dialog, which makes Krita look frozen (window-modal without a parent; not fixed). A recovered document closed with No left its autosave file behind, so Krita offered it again next launch. Cause (*Confirmed* on the owner's KDE session, with lldb): The X button reaches `KisMainWindow::closeEvent`, then `KisPart::closeSession`, then `KisView::queryClose`, which asks to save with `QMessageBox::warning`. That dialog never stays up: inside `QDialog::exec()`, `QDialog::open()` runs `setParent(..., Qt::Sheet)` under `#ifdef Q_OS_MAC`, which is true on iOS too. Re-parenting hides the dialog and `QDialogPrivate::setVisible` exits `exec()`'s loop. `warning` returns no button, which Krita treats as Cancel, so the close is refused with nothing on screen. What queues that `open()` wasn't found. This probably explains R9's 'worked on another run': with no unsaved changes no dialog is asked for. Not proven. Port patch `x11/ports/qtbase/patches/0001` uses `Q_OS_MACOS` there. Any app's Qt dialog that takes this route was likely affected too, so recheck those. File > Quit with injected clicks under iosc is inconclusive: Quit lies in the dock's strip and the click may have hit the dock. Other `Q_OS_MAC` guards remain in Qt's widgets: 17 in `dialogs`, 13 in `kernel`, 29 in `widgets` (not reviewed).

Earlier notes. Neither the X button nor File > Quit worked on one run, and it worked on another. Leads: `ioscd.log` shows `raise ... (pid live)` for Krita, so the process may outlive its window; a modal dialog may be hidden behind the window or off-screen (see R12). When it happens, sample the process and check its threads. Retest after R1.

### R10. Krita under iosc couldn't access the test file
`/var/jb/tmp/ktest.png` exists and `mobile` can read it (*Confirmed*), so permissions aren't the cause. *Likely*: root and `mobile` have separate Krita state, so its recent files list didn't carry over. Ask the owner what they saw, or test the file dialog under iosc. Note that `/var/jb` is a symlink into a long preboot path, which can confuse file dialogs. Retest after R1.

### R11. Other cut or failing pieces
- **`org.kde.LogoutPrompt` missing: fixed 2026-11-08; the owner confirmed Log Out, Restart and Shut Down end the session on hardware (2026-11-13). Guide 8.67 and 8.68.** Three causes:
  - ECM builds KDE executables as `.app` bundles on Apple, so the D-Bus services' `Exec=` paths didn't exist: `libexec/ksmserver-logout-greeter` (LogoutPrompt), `bin/plasma-shutdown` (Shutdown) and `libexec/knighttimed` (NightTime). `plasma-workspace-ios-package-fixes.sh` now links every bundled tool in `bin` and `libexec`, plus `plasma-shutdown`, `plasma-apply-lookandfeel` and `kcolorschemeeditor` from `Applications/KDE`; `knighttime.mk` links its daemon (`knighttime +ios2`). This also fixed the dangling `lookandfeeltool` link.
  - Started by D-Bus, the dialog had only the bus's environment, so Qt Quick chose Metal and crashed on its first frame (`QRhi::updateSwapChainProxyData`). `run-kde-plasma.sh` now passes the Qt render variables (`QSG_RHI_BACKEND=opengl`, `QT_WAYLAND_CLIENT_BUFFER_INTEGRATION`, ...) to `dbus-update-activation-environment` with `WAYLAND_DISPLAY` (`xios-session 1.0.86-21`).
  - Logout ran `xios-session stop` as `mobile`, which couldn't update the slot's root-owned registry file, so the slot stayed marked "up" and couldn't be started again under that name. `plasma-shutdown` now asks `ioscd` (`xios-session -d stop`, as the app does) and stops directly only if that fails, and quits afterwards instead of lingering (`plasma-workspace +ios20`).
  - **Tested:** the dialog shows (screenshot), its countdown ends the test slot, and the owner's other desktop stays up. Stopping through `ioscd` as `mobile` marks the registry "stopped". With `+ios20`, Enter on Log Out Now stopped the slot through `ioscd` (`SESSION stop lgo` from uid 501), the registry read "stopped" and `plasma-shutdown` exited. Not tested: Log Out clicked from the menu (the dialog was opened over D-Bus), and Cancel (the countdown beat the injected Escape). **Testing trap:** a slot started from an SSH shell shares its process group, so a logout's stop can end that SSH command.
- **`plasma_engine_powermanagement` failed to load: fixed 2026-11-08 (`plasma5support +ios2`).** Plasma 6.7 moved the data engines to `plasma5support`, whose fixes skipped them all. Kickoff's Leave buttons read this engine (`KickoffSingleton.qml`). Only `powermanagement` is built; the others stay off (`devicenotifications` needs KSysGuard, and no other engine was asked for). The load error is gone from a new session's log; the Leave buttons weren't clicked.
- **KDE launcher search stalls 1 to 2 seconds when typing starts (owner, 2026-11-06): much reduced 2026-11-08, owner-confirmed good on hardware the same day.** The owner said the first round was "still not optimal". Two more causes, both in `kf6-iconthemes 6.30.0+ios3` (`x11/ports/kiconthemes/patches/`):
  - `0001`: each icon directory's listing is read once into a hash set and re-read only when its mtime changes, checked at most every 5 s, so a name check is a hash lookup instead of a stat, and new icons still appear while apps run. A hit is still confirmed by a stat.
  - `0002`: `KIconEngine::iconName()` returned the file's base name for icons given as a path, so Kirigami called `QIcon::hasThemeIcon("md.obsidian")` on every repaint, through every theme and every dash-shortened name. Each of the 101 generated iOS-app launchers uses a PNG path. Now such icons have no theme name. Seen with `QT_LOGGING_RULES=qt.gui.icon.loader.debug=true`.
  - **Measured, `plasmashell` CPU in a fresh test session, two runs:** first key 713 -> 475 (after `0001`) -> 265 and 267 ms; second key 260 -> 208 -> 146 and 152 ms; the same letter again 181 and 191 ms. A breakpoint count found no file checks on a later keystroke, and samples taken 30 ms after one found the main thread idle, so the remaining per-key CPU is *likely* search work in KRunner's threads; not proven. The first key still loads the search plugins from disk. iOS-app icons still draw in results.
  - **History (first round, 2026-11-06):** Sampling `plasmashell` during the first keystroke with lldb put the main thread in `Kirigami Icon -> QIcon::hasThemeIcon -> access()` each time: icon lookups, not app search. No icon theme had an `icon-theme.cache` (Breeze: 54,093 files in 130 directories), because the tool was in `gtk-3-bin`, which nothing pulled in, so every postinst's `command -v` guard skipped it (compare 8.61). Now a small `gtk-update-icon-cache` package (`3.24.52+ios2`, needed by `xios-desktop-defaults 1.1.16`) rebuilds all caches through a dpkg trigger on `share/icons`. Tested: deleting caches and reinstalling an icon package rebuilds them, with no directory newer than its cache. Measured `plasmashell` CPU on the first key in a fresh session: **1187 ms -> 713 ms**; later keys 391 -> 260 ms and 193 -> 186 ms (one run each, so treat as approximate). **Remaining:** `KIconLoader` (kiconthemes) has its own lookup that ignores these caches, up to 3 extensions x about 100 directories x 2 size passes per name, and also dash-shortened retries. It remembers results, so it mostly costs the first search of a session. The owner approved patching it on 2026-11-08; see above.
- **KWin's Qt Quick had no OpenGL: fixed, and the owner confirmed Overview, the Option+Tab panel and smoothness on a real keyboard with `kwin 6.7.5+ios8` (2026-11-06).** Overview (Meta+W) took focus but drew nothing, and the window switcher had no panel. Log: `QRhiGles2: Failed to create temporary context`, `Failed to create RHI`. Cause: a port cut in `kwin-ios-fixes.sh` removed `eglplatformcontext.cpp` and stubbed `createPlatformOpenGLContext`. (`hasCapability(OpenGL)` was true all along: the hunk meant to turn it off never matched.)
  - **Fix:** the GPU build keeps upstream's context and epoxy includes, since the `KWIN_IOS_GL_COEXIST` shim handles the header collision. Both Qt Quick routes render into `ioscGpuAllocator()`, the allocator the compositor's own output already uses: `OffscreenQuickView` (effects) and QPA internal windows (the switcher). See "Qt Quick inside KWin" in `kwin-ios-gpu-backend.sh`. IOSurface textures are GL origin, so upstream's vertical flips are off. `KWIN_IOS_GPU=0` still takes the old raster-only cut, but that build wasn't rebuilt or tested here.
  - **Tested in a slot with injected input, viewed in screenshots:** Overview, Window View and Desktop Grid draw upright with live thumbnails. Alt+Tab shows its panel, and Alt's release closes it. In Overview, a thumbnail's X closed that window and clicking the other window returned to it. No `kwin_wayland` crash through the tests or a clean stop. `kwin` footprint on a warm session: Overview 132.6 → 130.5 MB over 15 more open/close cycles; Alt+Tab 138.3 → 138.7 MB over 20 more.
  - **Not tested:** frame rate was not measured. Both contexts share one Metal queue, so ordering by flush should hold, but Metal doesn't track hazards between different textures wrapping one IOSurface, so a torn frame is possible in principle; the owner saw none. Other QML effects and KWin dialogs weren't tried individually.
  - **Teardown warnings:** the cursor texture really was leaked, once per close; fixed in `+ios8` (`ios-gpu-quickview-restore-context`). `Could not delete render time query` fired because the query outlives the Qt context that made it. Query objects aren't shared and die with their context, so it was a false alarm rather than the leak I first reported; `+ios9` handles it (`ios-gpu-query-context-gone`).
  - **Other:** Dolphin once ran about 40 s with no window during testing; a retry opened in 12 s, so it's *Unknown* and not reproduced. A held key is released when the input connection closes: use `sleep:<s>` in `xios-inject-keys.py`, or a switcher test closes itself and proves nothing.
- **Keyboard layout applet:** see R7.
- **GTK windows showed the Wayland logo in the switcher and Overview (owner, 2026-11-08): fixed in `qt6-base 6.10.3-2+ios4`, owner-confirmed on hardware 2026-11-08 (guide 8.66).** GTK4 sends no icon of its own (no `xdg-toplevel-icon` in this GTK), so KWin reads `Icon=` from the desktop file named by the app id, through `QStandardPaths::locate(ApplicationsLocation)`. Qt's UIKit build leaves `ApplicationsLocation` empty, so that always failed and KWin fell back to `wayland`. Qt apps hid it by sending their icon. Port patch `x11/ports/qtbase/patches/0003` maps it to `Application Support/applications` (the session's existing link) and also searches `<Qt prefix>/share/applications`. Tested: Console's window icon is `org.gnome.Console` and the switcher shows it; Dolphin unchanged. Other Qt callers of `ApplicationsLocation` now find desktop files too.
- **Pencil pressure and tilt under KDE (owner's report, 2026-11-06): pressure fixed 2026-11-08 in `kwin 6.7.5+ios11`; the owner confirmed on hardware 2026-11-13 (a borrowed Pencil, theirs has faulty sensors): Pencil strokes look right and finger drawing is unchanged.** The real Pencil draws in Krita, at uniform width whatever the pressure or tilt. *Confirmed (code):* KWin's nested Wayland backend has no tablet code (`src/backends/wayland/wayland_backend.cpp`, no matches), and `handle_pencil` in `wayland/iosc_tablet.c` returns when a client has no tablet seat, so KWin never gets tablet events from iosc. The app also has a code path sending a pointer press for Pencil and trackpad (`TouchRouter.swift`, about line 151), which fits drawing still working, *likely* not proven. Plan: make KWin's Wayland backend a tablet-v2 client and feed its tablet input device. Check iosc separately: there Krita does bind tablet-v2, and pressure reaches it (`WAYLAND_DEBUG`, injected), yet an injected stroke leaves one dot. Whether the owner's test covered iosc isn't known.
  - **Fix:** port patch `x11/ports/kwin/patches/0003-xios-wayland-backend-tablet.patch` makes the nested Wayland backend a tablet-v2 client. New `wayland_tablet.{h,cpp}`: `WaylandTabletSeat` (from `zwp_tablet_manager_v2`, bound in `wayland_display.cpp`), one `WaylandTabletDevice` per host tablet (a KWin tablet-tool `InputDevice`), and `WaylandTabletTool`, which collects each frame and emits KWin's proximity, tip, axis and button events. Pressure is 0..65535 scaled to 0..1, tilt is in degrees, and positions use the pointer's mapping, including `hostSurfaceScale()` from `ios-bringup-fractional-scale`. `kwin-ios-fixes.sh` rewrites the backend's `CMakeLists.txt`, so it lists `wayland_tablet.cpp` too. Pads are dropped.
  - **Tested in a slot with `iosc-input-test -p`, which sends only tablet records:** iosc logs `tablet seat created`, KWin logs `host tablet added: "Apple Pencil"` (with `kwin_wayland_backend.debug`), a Pencil tap on kcalc's 7 typed 7, and a stroke in Krita with pressure rising from 20% to 100% drew a line that goes from thin and faint to full width (screenshot). **Testing trap:** `iosc-input-test` coordinates are physical pixels (iosc converts them with `physical_to_logical`), not points.
  - **Not tested:** tilt (the default brush doesn't use it), the real Pencil, hover, and the barrel button. Whether the app's own pointer press for Pencil (`TouchRouter.swift`) now doubles up with the tablet events needs the owner's hardware test. The iosc-only "one dot" report wasn't revisited.
- **Gwenview has no video:** `x11/ports/gwenview/patches/0001-ios-no-qt-multimedia.patch` cut it. See D4. `dolphin` also lists unused `phonon4qt6`, so decide on that together.
- **`xwayland` links Mesa GLES** (unverified whether it matters; guide 8.45). Check before R14's `xios-x11`.
- **`kwin_wayland_wrapper --version` aborts.** The session doesn't use it. Low priority.
- **Discover isn't packaged,** so its panel launcher is pruned. Not requested; leave it unless asked.

### R12. Krita's window is larger than the desktop
Its surface was 1920x1440 on a 1180x820 desktop at KWin scale 2.75, and the status bar sits under the panel. Find where the default comes from: probably Krita's saved geometry, or a minimum size from its dockers. *Unknown*.

**Under KDE, in a test slot, it opened to fit the screen (2026-11-06).** **This also blocks use under iosc (seen 2026-11-06):** the window opens past the right and bottom of the screen, and the New Image dialog's Create button is off screen, so only Enter can confirm it. The dock also covers the lower canvas and brush presets.

### R13. `exa -l`: "Unable to determine time zone"
*Confirmed:* `/etc/localtime` doesn't exist on this iOS. The real file is `/var/db/timezone/localtime` (linking to `zoneinfo/Europe/Rome`), and `/usr/share/zoneinfo` exists. `exa` 0.10.1 is stock Procursus and reads `/etc/localtime`.

**Plan:** first try setting `TZ` in `/var/jb/etc/profile.d/` from that link, because it helps every program that reads `TZ`. It only covers login shells, though. If it isn't enough, add a local `exa` recipe with a patch that reads `/var/db/timezone/localtime`. Check other tools for the same problem.

**Done when:** `exa -l` shows correct local times as `mobile` in every terminal.

**Status (2026-11-13): done, the owner confirmed `exa -l` in a desktop terminal.** `TZ` is set from the link `/var/db/timezone/localtime` (`Europe/Rome`) when unset, in `etc/profile.d/xios.sh` (`xios-desktop-defaults 1.1.17`, login shells and SSH) and in `xios-session-lib.sh` (`xios-session 1.0.86-20`, every desktop and its terminals). As `mobile` over SSH, `exa -l` now shows 03:29 for a file `ls` shows at 03:29, with no error (it was 02:29, UTC). A running desktop keeps the zone it started with.

### R19. Owner's report, 2026-11-13
**Owner's words:** fix Console's bigger mouse cursor; Krita hasn't opened for some days; Meta+Q can't be set as a shortcut; with something copied, the Xios app prompts "(pid:x) wants to paste from (pid:y)" and nothing pastes even when allowed; copy and paste in micro don't work; `bat` prints wrong escape sequences. The owner also pointed out `icli` (installed on the iPad): iOS-level screenshots, taps, HID keys and clipboard, which made most of this testable without them.

- **Krita not opening: fixed and tested in `krita +ios6`.** *Cause (Confirmed):* a Home Screen tap on Nov 9 started Krita in `ioscd`'s native mode (`iosc -native`, `wayland-native-0`), whose host never presented it (`iosc-native-native-0.status`: no display clock since). It held Krita's single-instance lock and its resource database for 4 days, so any launch with `TMPDIR=/var/jb/tmp` (every desktop) handed off to it and exited in 0 s, and one without waited forever on `database is locked`. Stopped with the owner's permission. *Fix:* port patch `x11/ports/krita/patches/0020-ios-single-instance-per-desktop.patch`. The running instance writes its Wayland display to `$TMPDIR/qtsingleapp-krita-display-<uid>` (from `QGuiApplication::platformName()`, since sessions use `wayland-egl`; `+ios5` read `QT_QPA_PLATFORM` and recorded nothing). Same display: hands off as before. Another display: it sends `xios-quit-if-clean`, and the old instance quits if no document is modified, never prompting; the new one waits up to 15 s for the lock, then starts, or shows "Krita is already open on another desktop and has unsaved changes". *Tested on the iPad:* KDE launch records `.../kwin-kde-8019`; a launch from a test iosc slot closed the KDE one within 2 s and opened there (screenshots of both); a second launch on the same slot handed off (one process); with an unsaved stroke on the slot, a KDE launch showed the message and left the drawing alone. *Open:* why the native host never presented, and native apps outliving their host. Krita's window still overflows an iosc desktop (R12).
- **Meta+Q: built and installed in `com.max.xios 0.2.2+ios10`, not tested; the owner will test (with the clipboard in Konsole and micro) after this session.** The owner saw the shortcut editor record Meta alone, so Q never arrived while Cmd was held. The app now claims every Cmd chord (invariant 73). `icli`'s HID modifiers don't reach GameController (Cmd+E and Cmd alone did nothing while plain keys typed), so this needs the owner's keyboard. KDE binds Meta+Q to "Show Activity Switcher" by default, so assigning it will report a conflict.
- **Paste prompt and "nothing pastes": fixed and tested (guide 8.69).** *Cause (Confirmed):* on iPadOS 16 reading another process's copy from the sandboxed app makes UIKit stage it in the app's container tmp, the sandbox refuses (`Xios(<pid>) deny(1) file-write-create .../Containers/Data/Application/<id>/tmp/CoordinatedZipFile*`, seen with `icli log syslog`), and the read returns nil, after the "Allow Paste" prompt. Neither a home-relative nor the exact absolute path exception lifted it. So: `ClipboardLink` no longer reads (`readsPasteboard = false`, invariant 48) and tags what it writes with `com.max.xios.from-desktop`; desktop -> iOS writes stay in the app and work.
- **Clipboard bridge: new `xios-clipboard-bridge` in `iosc 0.9.54-17`, tested.** KWin's nested backend has no clipboard code, so iOS and KDE apps never shared it either way. The bridge is a data-control client of iosc (`zwlr_data_control_v1`) and KWin (6.7 serves only `ext_data_control_v1`; same messages, sent by opcode) and mirrors new selections lazily. `--ios` reads the iOS pasteboard from outside the sandbox (`xios-pasteboard.m`, entitlements `xios-clipboard-bridge-ent.xml`, polled twice a second; it must spin the run loop or `changeCount` never moves) and skips items tagged by the app. Echo rule: while its own source on a side is uncancelled, selections there are its own. Started by `run-kde-plasma.sh` (`--ios <iosc> <kwin>`, as `mobile`, `xios-session 1.0.86-24`) and `run-shell.sh` (`--ios <iosc>`, `iosc-shell 0.9.14-8`). `--paste`/`--copy` make it a wl-paste/wl-copy stand-in. *Tested in a KDE desktop started from the app:* iOS copy -> iosc and KWin; data-control copy on KWin -> iOS; no bounce after 3 s; `pbcopy` -> KWin; KWin -> `pbpaste`; an iOS copy pasted into Konsole with Ctrl+Shift+V; a Konsole selection copied with Ctrl+Shift+C reached iOS. *Not tested:* images, GNOME (Mutter has no data-control, so iOS copies don't reach it), a plain iosc desktop, multiple desktops at once (each bridge pushes every iOS copy to its own desktop).
- **`pbcopy`/`pbpaste`: fixed and tested in `pasteboard-utils 1.0.0+ios2`.** Recipe `recipes/pasteboard-utils.mk` (the stock one, re-signed): `pasteboard-utils-ent.xml` adds `com.apple.Pasteboard.background-access` (TheRealKeto's fork, quiprr/pasteboard-utils PR #2) and `com.apple.Pasteboard.paste-unchecked` (checked by `pasted`: no prompt). Port patch `0001`: `pbcopy`'s write is asynchronous and the process exited first, so nothing was stored; a `changeCount` read waits for it. 3 of 3 round trips as `mobile`; read "hello" copied in Notes with no prompt. micro uses these on iOS, and through the bridge its copies reach KDE apps and back (tested from the shell, not inside micro).
- **`bat`: fixed and tested in `xios-desktop-defaults 1.1.18`.** `PAGER` is `less` through the `pager` alternative, and with no `LESS` it printed colour codes as text. `etc/profile.d/xios.sh` now defaults `LESS=-R`, which also helps git and man. `bat /var/jb/etc/profile` in Konsole renders with colours and frame (screenshot).
- **Console's big cursor: fixed in `xios-desktop-theme 1.1.3` (owner chose 24 everywhere, 2026-11-13), tested by trace:** the override now says `cursor-size=24`; Console's cursor buffer went from 96x96 to 48x48 at scale 2, i.e. 24 points like KWin's. GNOME's cursor shrinks to match. Not yet seen by the owner. `xios-desktop-theme`'s `zz-xios-desktop-theme.gschema.override` sets `org.gnome.desktop.interface cursor-size=48` (the original port's, see `docs/gnome-touch-ux.md`). GTK 4.14 has no cursor-shape support and draws its own cursor at that size (96x96 buffer at scale 2), while KWin draws the 24 default. So in KDE every GTK app's cursor is double; GNOME uses the same key. Separately fixed in `libgtk-4-1 4.14.5+wl5` (port patch `gtk4/0004`): GTK drew the cursor at buffer scale 1 until KWin sent `wl_surface.enter` for the cursor surface, about 6.5 s after the pointer entered; it now starts from the entered window's scale (trace: `set_buffer_scale(2)` from the first cursor).
- **Deploy hazard (*Confirmed*, guide 8.70):** installing `iosc` restarts `xios-metal-event-broker`, and a desktop started before that can't be shown again: the app attaches and drops about twice a second (`client fd dropped`), black screen. Start a new desktop after an `iosc` upgrade. Not fixed.
- **Black screen after reattaching (*Confirmed*, minor):** after the app restarts, a running desktop shows black until it next repaints (seen with `+ios8` too).
- **Testing traps:** (guide 8.71) `run-kde-plasma.sh` lines ~950-1278 are one single-quoted `bash -c` script; an apostrophe in a comment there broke a session (`xios-session -22`/`-23`: no plasmashell, no log, bridge as root). `icli screen shot` shows the real screen (notifications included); `icli screen tap` uses points.

---

## P3: Packaging and Tooling

### R14. Package what's missing
Native recipes, per the guide. Each meta's current control is in `x11/packages/meta/<pkg>/DEBIAN/` and `repo/Packages`; follow `linux-build/recipes/xios-kde.mk` and add each to `.xios_targets.txt`.

| Package | Published version | Notes |
|---|---|---|
| `xios-gnome` | 0.1.13 | **Done locally, 0.1.14, installed.** Recipe added, plus `xios-gnome-typelibs` (pinned, data only, no Mach-O). Session starts: see R1 for what's still unverified. |
| `xios-x11` | 0.1.13 | Meta. Needs `iosc (>= 0.9.52)` (0.9.54 built), `xwayland (>= 24.1.14+ios1)`, `xauth`. Check the local `xwayland` version and R11's Mesa question. |
| `xios-native` | 0.1.9 | Meta. Needs `xios-runtime`, `xios-launcher-tools`, `com.max.xiosprefs`. |
| `com.max.xiosprefs` | 0.1.0 | Real code: `tweaks/XiosPrefs` (Theos bundle, `arm64 arm64e`), needs `preferenceloader`. Build as a native recipe, or use Theos if that's the sensible way to get a PreferenceBundle (`THEOS=/home/pi/theos`). |

**Done when:** each installs from the LAN repo with no unmet dependencies, and GNOME, X11 and native sessions start.

### R15. `preferenceloader` and the apt pin
`apt upgrade` would downgrade `preferenceloader` because of the Procursus pin. This matters more once `com.max.xiosprefs` needs it. See D6 and `device_pin_content` in `bin/serve-lan-repo.py`.

### R16. Guard `gen-kf6-recipes.py`
*Confirmed:* `x11/linux-build/tools/gen-kf6-recipes.py` has no argument parsing, so `--help` runs the generator and overwrites recipes and controls with hand fixes in them (this happened once and was restored from Procursus).

**Plan:** add argument handling, make dry-run the default, and require an explicit flag to write. Refuse to overwrite a file that differs from what the table would generate unless forced. Follow the pattern in `x11/tools/sync-packages-to-repo.py` (dry-run by default, `--apply`).

**Done when:** `--help` and a bare run change nothing (check with `git status`).

### R17. Small cleanups
- **Undeclared libraries found by `x11/tools/scan-deb-links.py` on 2026-11-05.** Add each to the package's control and bump its version:
  - `libstartup-notification0` needs `libxcb-util1`.
  - `wesnoth` needs `libreadline8` (for `libhistory.8.dylib`).
  - `tigervnc-common` needs `libice6`, `libsm6`, `libxext6`. Not a priority, like the rest of tigervnc.
- The header comment in `recipes/konsole.mk` is wrong.
- `libtiff` stays at 4.2.0 to match `libtiff5`. Revisit only if something needs newer.
- Duplicate control sources (`packages/*/DEBIAN`, `package-*.sh`) can drift from `build_info/`. Consider removing them.
- `dash` crashed once with a bad free in `popstackmark` (`dash-2026-11-05-092303.ips`); stock Procursus, and `/var/jb/bin/sh` is dash. Look only if it recurs.
- Sileo was SIGKILLed once at 12:44 on 2026-11-05, in its run loop with no fault. Probably unrelated.
- Krita's original "request timed out" while installing was never reproduced. The server was hardened anyway (guide, section 10). If it recurs, find out which app showed it: Sileo has never been tested against this server.

### R18. Don't hardcode `/var/jb` in iOS-specific sources
**Owner's words:** every absolute path should get the `/var/jb` prefix only on a rootless jailbreak, handled by Theos's `rootless.h` (`roothide.h` if we try roothide). Procursus's general-purpose packages should already be fine.

**Done for the planned sources (2026-11-06), with a build-time prefix instead of `rootless.h`; the owner chose this after the finding below.** `ROOT_PATH()` comes from `apps/shared/root-path/xios-root-path.h` and expands to `MEMO_PREFIX` plus the path. `$(XIOS_ROOT_CFLAGS)` supplies it, defined by `procursus-common-edits.py`. No `"/var/jb` string literal remains in `x11/wayland`, `apps/iosc-desktop/src` or `apps/iosc-shell`, only comments describing the layout. libffi gets its prefix from `MEMO_PREFIX` in its recipe. Installed: `iosc 0.9.54-10`, `iosc-shell 0.9.14-5`, `xios-launcher-tools 0.1.15-4`, `xios-session-stubs 0.2.14+ios5`, `angle ...+xios5`, `libmutter-14-0 46.0+ios14`, `libffi8 3.7.1+ios4`.

**Why not `rootless.h` (*Confirmed*):** once `libroot.dylib` loads, `ROOT_PATH()` returns `/private/preboot/<96 hex>/dopamine-xxx/procursus/...`, about 150 characters, while a Unix socket path is limited to 104 bytes. `0.1.15-3` of `ioscd` built that way lost `ioscd.sock`, so it was rolled back. **Testing trap:** a probe built without `-Wl,-rpath,/var/jb/usr/lib` can't load the dylib and gets libroot's fallback, `/var/jb`, which looks fine. Session slots also passed, because they pass short socket paths explicitly. Roothide would need its own answer for sockets, since its root has no short path.

**Tested:** `iosc`, GNOME and KDE each start in a slot with no preboot paths in their logs, `ioscd` answers `STATUS` on `/var/jb/tmp/ioscd.sock`, and `xios-launcher-sync --list` shows `/var/jb` paths. GNOME's evidence is the session's "painted" report and running processes, because grim can't capture Mutter. The `mutter` preset wasn't tested: `/var/jb/usr/bin/mutter` isn't installed, so it refuses to start.

**Still literal, outside the planned sources:**
- The Xios app and `iosc-host` Swift (`Paths.swift`, `CameraBroker.swift`, `HostA11y.swift`, ...), plus `XSurface.c` and `HostLaunch.c`.
- `apps/shared` (`XiosProtocol.h`, `iosc_status.c`), which Swift also uses. Swift can't import a `ROOT_PATH` macro, so this needs a different approach.
- `packages/xios-fhs` (`xios-hwbridged.c`, `xios-sensord.m`), `linux-build/audio`, `linux-build/media`, `pwquality-stub`, `powerdevil-xiosbacklight`, `ladybird-app`, and 20 port patches.

**Scripts not updated:** `build-panel.sh`, `build-stub.sh` and `build-atspi-dump.sh` (the only builder of `xios-a11yd`) don't pass `$XIOS_ROOT_CFLAGS`, so they stop at the header's `#error`. `build-iosc.sh`, `build-session-stubs.sh` and `build-sysintd.sh` read it from the environment, so they only work when run from their recipes, not by hand.

---

## Not Now

- `tigervnc-xorg-extension`: uninstallable because `xserver-xorg-core` is missing. The owner says it's not a priority.
