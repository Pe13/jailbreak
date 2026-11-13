# Xios Roadmap

Trimmed 2026-11-13: finished work was removed and lives in the git history. The full earlier text, with every investigation note, is in commit `6cc6594` (`git show 6cc6594:x11/docs/handoff/ROADMAP.md`). Read `AGENT_GUIDE.md` first; it has the workflow, device access and rules, and this file assumes them.

**Evidence labels:** *Confirmed* means seen on the device or in the code. *Likely* means the evidence fits but the cause hasn't been proven: test it before building on it. *Unknown* means it still needs diagnosing.

---

## State of Things

- The work is committed on branch `xios-work` (10 topic commits, `a6fcfff` to `5b28ba9`, plus the docs). Nothing is pushed.
- Every package the repo defines or modifies is built and served from the LAN repo, except the four in R14. The KDE session, Krita and the KDE apps are installed on the iPad.
- Before installing anything: confirm the iPad's and host's addresses (they change with the network), start the LAN server, and rerun `--device` if the host's IP changed (guide, section 10). A KDE or iosc session may be running: check `ps` before stopping anything, the owner may be using it.
- The Metal shader compiler now runs under wine (guide, section 13), so `default.metallib` and `angle` are candidates for local builds (see L3).

## Decisions

- **Decided:** D1 build the Xios app on Linux; D2 Cmd stays Super and Ctrl stays Ctrl (Linux-style); D3 Italian as the default layout; KDE scale is a setting with Auto; commit in topic groups (done).
- **D6. The apt pin on the iPad** (R15): deferred by the owner.
- **R14's four packages:** the owner doesn't remember what they are. Left unanswered on purpose; don't build them until asked.

---

## P0: Open items from the owner's latest test (2026-11-13)

### R19. Meta+Q, and paste in micro
- **Meta+Q: cause found (*Confirmed*, 2026-11-13), not fixed.** SpringBoard owns Cmd+Q as a system key command, so the Xios app never receives the Q. Evidence from the owner's presses with the `com.max.xios 0.2.2+ios11` diagnostic and a live `icli log syslog` capture of backboardd:
  - Cmd+E: backboardd `KCMD: no match in pid:<SpringBoard> systemKeyCommandOverlay`, then `match in pid:<Xios> keyboardFocus`; the app logs both `gc` and `uikit` events (the key reaches GameController and UIKit).
  - Cmd+Q: backboardd `sequence starting with key command <BKSHIDEventKeyCommand; cmd-q (14:q)>` dispatched to `systemKeyCommandOverlay; pid:<SpringBoard>` and `KCMD: match in pid:<SpringBoard>`. The app logs only the Cmd press and release, never a Q. So the `UIKeyCommand` claim in `PresentView` can't help (backboardd consumes it before the app).
  - Ruled out: key mapping, the claim, KWin and installed tweaks.
  - **Only fix: a SpringBoard tweak (Theos, `com.apple.springboard` filter)** that stops SpringBoard registering `cmd-q`. The registration goes through `BKSHIDEventKeyCommandsRegistration` / `BKSMutableHIDEventKeyCommandsRegistration` (BackBoardServices, `keyCommands` is an `NSSet` of `BKSHIDEventKeyCommand`). Plan: hook the mutable registration's key-command setter inside SpringBoard and drop commands for usage `0x14` with Command, keeping a small list so other chords can be freed later. Not verified: the exact selector names (they weren't found by string search in the dyld cache; dump them with lldb on SpringBoard or from iOS runtime headers), which SpringBoard component registers it (the `ShortcutHUD` and `systemKeyCommandOverlay` code is a lead), and what Cmd+Q does there on a stock iPad (nothing visible happened for the owner). Risk: it changes system behaviour, so make it opt-in with a preference. Remove the `xios-key` diagnostic logging from the app when this is settled.
  - Useful trick: `icli log syslog --process backboardd --seconds 30` is a *live* window, not history; start it before the test (background loop writing to a file) and press Cmd+E as a time anchor.
- **Paste in micro adds a newline: fixed in `pasteboard-utils 1.0.0+ios3`, installed.** Upstream `pbpaste` printed `\n` after the text. Now `hello` pastes as 5 bytes. Not yet seen inside micro by the owner.
- **Console's big cursor:** `xios-desktop-theme 1.1.3` sets `cursor-size=24` for GTK. The trace is right; the owner hasn't said whether it looks right.

## P1: Awaiting the owner's confirmation or a real-hardware test

- **R2:** neofetch no longer hangs on Konsole (`neofetch 7.3.11+ios2`); Home Screen launches give a zsh login shell and `/var/jb/var/mobile`. The `Terminal Font` line is missing in neofetch because `qdbus` and `qtpaths` aren't on the device.
- **R6:** Cmd alone and Cmd+E work. Konsole prints `s` before Cmd+letter (upstream behaviour, left as is).
- **R7, hardware keyboard:** the Italian `<` and `\` keys (Apple ISO swap, `iso_keys=apple|standard` in `.config/xios/keyboard`) and AltGr haven't been confirmed with a real keyboard; shifted keys and the real on-screen keyboard were not tested. Settings page for other desktops (step 4) is open, see R14.
- **R9:** Krita quits with the X button (Qt dialog fix), tested by injection only. The autosave recovery dialog is window-modal without a parent, so clicking the main window hides it and Krita looks frozen. A recovered document closed with No leaves its autosave file behind. Other `Q_OS_MAC` guards in Qt's widgets (17 in `dialogs`, 13 in `kernel`, 29 in `widgets`) were not reviewed.
- **R3 / Krita:** one instance per desktop now works by handoff (`krita +ios6`). Open: why the native host (`iosc -native`) never presented and held Krita's lock for 4 days, and native apps outliving their host.
- **GNOME clock:** `xios-session-stubs 0.2.14+ios3` fixes `TZDIR`; retest in a new GNOME session.

## P1: Known gaps

### R1. Everything as `mobile`: what's left
- Not tested: tapping a Home Screen icon (only injected `LAUNCH`), `systemsettings` from a dock pin, `run-mutter.sh` (no package ships the standalone `mutter`), VoiceOver with the session as `mobile`.
- Still root: `iosc`, Xwayland (spawned by `iosc`), PulseAudio, `xios-audiod`, `xios-mediad`.
- `kwinrc [Wayland] InputMethod` holds a per-slot runtime path and every KDE start rewrites it, so a second KDE slot can disturb the first one's keyboard bridge. Seen once; not fixed.
- `org.gnome.Nautilus` is `DBusActivatable` and probably needs the same `WAYLAND_DISPLAY` activation fix as Console; the GNOME session's bus wasn't checked.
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
Under KDE it fits. Under iosc it opens past the right and bottom edge, and the New Image dialog's Create button is off screen; the dock also covers the lower canvas. *Unknown* origin: probably Krita's saved geometry or the dockers' minimum size.

### Deploy hazard and black screen (*Confirmed*, not fixed)
- Installing `iosc` restarts `xios-metal-event-broker`; a desktop started before that can't be shown again (the app attaches and drops about twice a second, black screen; guide 8.70). Start a new desktop after an `iosc` upgrade.
- After the app restarts, a running desktop shows black until it next repaints.

---

## P2: Packaging and tooling

### R14. Package what's missing
Left unanswered by the owner. Native recipes per the guide; each meta's control is in `x11/packages/meta/<pkg>/DEBIAN/`.

| Package | Notes |
|---|---|
| `xios-x11` | Meta. Needs `iosc (>= 0.9.52)`, `xwayland (>= 24.1.14+ios1)`, `xauth`. Check the local `xwayland` version and R11's Mesa question. |
| `xios-native` | Meta. Needs `xios-runtime`, `xios-launcher-tools`, `com.max.xiosprefs`. |
| `com.max.xiosprefs` | Real code in `tweaks/XiosPrefs` (Theos PreferenceBundle, `arm64 arm64e`), needs `preferenceloader`. This is also where a layout/scale page for non-KDE desktops (R7 step 4) would live. |

`xios-gnome` is done (0.1.14, installed). **Done when:** each installs from the LAN repo with no unmet dependencies and its sessions start.

### R15. `preferenceloader` and the apt pin
Deferred. `apt upgrade` would downgrade `preferenceloader` because the LAN repo pins everything at 1005 (`device_pin_content` in `bin/serve-lan-repo.py`). Matters once `com.max.xiosprefs` needs it.

### R17. Small cleanups
- `gen-kf6-recipes.py` is guarded (dry run by default, never overwrites a differing file without `--force`; done).
- Undeclared libraries (`scan-deb-links.py`, 2026-11-05): `libstartup-notification0` needs `libxcb-util1` (control updated in the XFCE commit, verify); `wesnoth` needs `libreadline8`; `tigervnc-common` needs `libice6`, `libsm6`, `libxext6` (not a priority).
- The header comment in `recipes/konsole.mk` is wrong.
- `libtiff` stays at 4.2.0 to match `libtiff5`; revisit only if something needs newer.
- Duplicate control sources (`packages/*/DEBIAN`, `package-*.sh`) can drift from `build_info/`.
- `dash` crashed once with a bad free in `popstackmark` (`dash-2026-11-05-092303.ips`); stock Procursus. Look only if it recurs.
- Sileo was SIGKILLed once; Krita's "request timed out" while installing was never reproduced. Sileo has never been tested against the LAN server.

### R18. Don't hardcode `/var/jb` in iOS-specific sources
Done for `x11/wayland`, `apps/iosc-desktop/src` and `apps/iosc-shell` with the build-time `ROOT_PATH()` from `apps/shared/root-path/xios-root-path.h` (not `rootless.h`: libroot's preboot paths are about 150 characters and break Unix sockets, which are limited to 104 bytes; roothide would need its own answer). Still literal: the Xios app and `iosc-host` Swift (`Paths.swift`, `CameraBroker.swift`, `HostA11y.swift`, ...), `XSurface.c`, `HostLaunch.c`, `apps/shared` (`XiosProtocol.h`, `iosc_status.c`; Swift can't import a `ROOT_PATH` macro), `packages/xios-fhs`, `linux-build/audio`, `linux-build/media`, `pwquality-stub`, `powerdevil-xiosbacklight`, `ladybird-app` and 20 port patches. `build-panel.sh`, `build-stub.sh` and `build-atspi-dump.sh` don't pass `$XIOS_ROOT_CFLAGS` and stop at the header's `#error`.

---

## P3: Low priority

- **L1. Gwenview video (was D4).** Skipped for now: `x11/ports/gwenview/patches/0001` cuts video because Qt Multimedia isn't built (`ffmpeg` and `phonon` are). It would need a Qt Multimedia recipe. `dolphin` also lists an unused `phonon4qt6`; decide that together.
- **L2. Performance check (was R8).** Animations look smooth to the owner now, but the earlier lag was never measured and its cause is unknown, so there is no before and after. Do it when there's time: one session only, device awake with the app attached; `bin/xios-profile-session kde` and `KWIN_LOG_PERFORMANCE_DATA=1` (it did not reach `kwin_wayland` when exported before `xios-session kde`; the launcher must pass it through); split frame time across plasmashell/QML, KWin, iosc and the app's present; check GPU sync (`xios_metal_sync`) and per-process CPU during a window move, Kickoff and an overview. Hypotheses on record, none proven: CPU-bound QML (old A10 numbers, `docs/handoff/kde-kf6.md:608`), the old 2.75 fractional scale (Auto now gives 2.0), blur and translucency, ANGLE costs, a second desktop running, and the cursor plane (it made animations laggy twice and is off by default in `iosc`, `IOSC_CURSOR_PLANE=1` enables it; worth re-measuring now the third-party cursor tweak is out). `FrameClock.holding` runs at 10-20 fps (`apps/Xios/Sources/Present/FrameClock.swift:12`), so check whether a transition starts in that range. Resolution and the display clock are ruled out (`fb=2360x1640`, vblank 60 fps).
- **L3. Build the Metal pieces locally.** Try the wine Metal compiler (guide, section 13) on `Shaders.metal`, then `default.metallib` for `com.max.xios` and `xios-launcher-tools`, and `angle`. Compare against the pinned binaries and test on the iPad before replacing anything. `Assets.car` still needs a Mac's `actool`.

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
