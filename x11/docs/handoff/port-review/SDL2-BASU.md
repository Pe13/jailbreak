# Work queue item 17: xios-sdl2 main readiness and audio driver, basu (questions 61, 60)

2026-12-08, one agent. Owner answers (fourth round): 60 and 61 yes. Findings behind them:
`O11.md` (crispy-doom row 2, basu rows 1-2, questions 5 and 6), `S6.md` (wesnoth, openttd 0007,
zero-ad rows).

Device: iPad over Tailscale, the running KDE session (not restarted). Programs ran as `mobile`
with `HOME`, `CFFIXED_USER_HOME` and `XDG_*` in `/var/jb/var/mobile/tmp/sdltest`, deleted
afterwards. Built one at a time with `make rebuild-<pkg>-package`.

## 1. xios-sdl2 2.32.10+ios6: SDL_Init without SDL_SetMainReady (question 61)

### What was wrong
- The target is iOS, so SDL2's public `SDL_main.h` defines `SDL_MAIN_NEEDED` for
  `__IPHONEOS__`. `src/SDL.c` includes it through `SDL.h` and then starts with
  `SDL_MainIsReady = SDL_FALSE`; `SDL_InitSubSystem` refuses with "Application didn't
  initialize properly, did you include SDL_main.h ...".
- On a UIKit build the flag is set by `SDL_UIKitRunApp()`, which libSDL2main's `main()` calls.
  xios-sdl2 is built with `SDL_XIOS_WAYLAND` (Unix Wayland backend, no UIKit video, no UIKit
  main), and its libSDL2main is SDL's dummy main (`src/main/dummy`), which calls `SDL_main`
  directly. Nothing could ever set the flag, so every program had to call `SDL_SetMainReady()`.
- SDL3 does not have the problem: its port patch 0005 defines `SDL_MAIN_HANDLED` inside
  `SDL_internal.h`, so the library starts ready.

### Fix
- New patch `ports/sdl2/patches/0007-xios-sdl-init-without-uikit-main.patch`: the initial
  value is false only `#if defined(SDL_MAIN_NEEDED) && !defined(SDL_XIOS_WAYLAND)`.
  `SDL_SetMainReady()` stays exported (now a no-op).
- Not copied from SDL3's way (defining `SDL_MAIN_HANDLED` in `SDL_internal.h`): in SDL2 the
  dummy main includes `SDL_internal.h` too, so libSDL2main would lose its `main()`. The one-line
  change in `SDL.c` touches only the flag.
- Series 0001-0007 applies to a fresh 2.32.10 tarball. `SDL_XIOS_WAYLAND=1` is on the compile
  line of `SDL.c` (build.ninja).

### SDL_AUDIODRIVER
- Nothing exports `SDL_AUDIODRIVER=coreaudio` any more. `profile.d/xios-audio.sh`
  (`linux-build/audio/xios-audio-session.sh`) stopped in xios-audio-server 0.1.1 (games.md says
  2026-10-01), and its comment now says why. Checked on the iPad: no `SDL_*` variable in the
  environment of any of the 417 running processes (`ps axeww`), no `AUDIODRIVER` in
  `/var/jb/etc`; nothing in `apps/`, `xios-capability-profiles.sh` or the session scripts sets it.
  O11's finding was already stale for the session; what remained was crispy-doom's wrapper.
- xios-sdl2 picks PulseAudio by itself: its only audio drivers are `pulseaudio` and `dummy`
  (`SDL_config.h`), and SDL2's dummy driver is `demand_only` (used only when asked for by name).
  So no build-order change was needed; SDL3 is not forced by anything either.
- crispy-doom's wrapper lost its `coreaudio -> pulseaudio` mapping (the per-app workaround O11
  named). openttd, wesnoth, warzone2100 and 0ad keep `SDL_AUDIODRIVER=${SDL_AUDIODRIVER:-pulseaudio}`
  (a default, not a force; question 3).

### Per-app workarounds dropped
grep of `x11/ports`, `recipes` and `apps` for `SDL_SetMainReady`:
- **openttd 15.3+ios7**: patch 0007 out of `series` (sync removed it from `build_patch`),
  `OPENTTD_PATCH_REV` 31. `Depends: xios-sdl2 (>= 2.32.10+ios6)`.
- **crispy-doom 7.1+ios5**: patch 0002 dropped; the port now has a `series` file (0001, 0100;
  O11 noted it had none), which is what makes the sync drop 0002. Patch 0001's comment no longer
  says i_main.c marks SDL ready. Wrapper change above. `Depends: xios-sdl2 (>= 2.32.10+ios6)`.
- **xios-sdl-smoke 1.0.4**: both clients no longer call it (`recipes/xios-sdl2-smoke.c`,
  `xios-sdl3-smoke.c`). `Depends: xios-sdl2 (>= 2.32.10+ios6)`. Note: the first 1.0.4 build was a
  plain `make` and reused the old objects; it was rebuilt with `rebuild-`, and `nm -u` of both
  packaged binaries has no `_SDL_SetMainReady`. openttd.real and crispy-doom.real have none either.
- No others: wesnoth, warzone2100 and 0ad never had one (they define `SDL_MAIN_HANDLED` only).

**The lead deletes (tracked, no longer used):**
- `x11/ports/openttd/patches/0007-xios-sdl-main-ready.patch`
- `x11/ports/crispy-doom/patches/0002-xios-sdl-main-ready.patch`

### Tests on the iPad (KDE session, as mobile)
- `xios-sdl2-smoke` 1.0.4: `XIOS_SDL_SMOKE_READY api=SDL2 driver=wayland renderer=ANGLE ... Apple
  M1 GPU`. `xios-sdl3-smoke`: the same with `api=SDL3`.
- **wesnoth 1.18.5+ios3, unchanged binary**: starts to its main menu (grim screenshot: title,
  map, Campaigns ... Quit, "Version 1.18.5"). Before, it exited with "Couldn't initialize SDL"
  (O11, S6). PulseAudio shows one sink input from `wesnoth.real` (44.1 kHz s16 stereo); 5 s of
  `parec -d xios.monitor` measured -19 to -20.5 dBFS RMS per second (peaks about -7 dBFS): the
  title music plays. (Its wrapper still defaults the driver to pulseaudio.)
- **crispy-doom 7.1+ios5** with freedoom1.wad, `-warp 1 1`: E1M1 drawn with the touch controls
  (screenshot). Log: `I_InitSound: SDL audio driver is pulseaudio` with no `SDL_AUDIODRIVER` set
  anywhere (the environment was `env -i` plus the wrapper, which no longer sets it), sound
  effects precached, `S_ChangeMusic: D_E1M1`. Sink input from `crispy-doom.real`; xios.monitor
  -26 to -27 dBFS RMS over 5 s: the music plays, so SDL chose PulseAudio by itself.
- **openttd 15.3+ios7**: window with the "Missing graphics" dialog, as in S6 (no base set
  installed; sound not exercised).
- Over the air (`xios_mic`) was not recorded; the digital tap proves the app-SDL-PulseAudio path,
  not xios-audiod or the speaker.
- 0ad not tested (its 1.7 GB data was not installed). Its binary links xios-sdl2 and has no
  `SDL_SetMainReady`, the same case as wesnoth, so it should now pass `SDL_Init`. **Inferred.**

## 2. basu 0.2.1+ios2 (question 60)

### What was wrong (O11)
- Patch 0002 searched only `bus_standard_errors` on Apple (Mach-O has no `__start_/__stop_`
  bounds for the `BUS_ERROR_MAP` section), so names from `bus_common_errors` mapped to EIO.
- `getpeercred` returned pid -1 although Darwin has `LOCAL_PEERPID` (`sys/un.h`).

### Fix (patch 0002 regenerated with `diff`, not a new patch on top)
- `bus_error_name_to_errno` searches a list of both built-in tables on Apple; `bus-error.c`
  includes `bus-common-errors.h` there. A comment says to keep the list in step with the
  tables registered with `BUS_ERROR_MAP_ELF_REGISTER`. (Test-only tables in `test-bus-error.c`
  are not covered; the tests are not built on Darwin.)
- `getpeercred` asks `getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID)` under `#ifdef LOCAL_PEERPID`
  (FreeBSD has no such option and keeps -1).
- Regenerating the whole patch also dropped five no-op hunks in `bus-socket.c`
  (`-#elif defined(__FreeBSD__)` replaced by the same line) and the timestamps; the patch header
  describes both changes. 0001-0003 apply to a fresh v0.2.1 tarball.
- New `build_info/basu.changelog` (none existed).

### Tests on the iPad
- Probe `basu-probe.c` (scratch, not kept: `sd_bus_error_set` + `sd_bus_error_get_errno` for four
  names, then `sd_bus_open_user` and `sd_bus_get_owner_creds` on the KDE session bus), as mobile:

  | | +ios1 | +ios2 |
  |---|---|---|
  | `org.freedesktop.DBus.Error.ServiceUnknown` (standard) | 65 EHOSTUNREACH | 65 |
  | `org.freedesktop.systemd1.NoSuchUnit` (common) | 5 EIO | 2 ENOENT |
  | `org.freedesktop.login1.NoSuchSession` (common) | 5 EIO | 6 ENXIO |
  | unknown name | 5 EIO | 5 EIO |
  | bus peer pid | none (`sd_bus_creds_get_pid` -ENODATA) | 94095 = the session's `dbus-daemon` |

- **mako 1.9.0+ios2** (the one package that links basu; dunst does not) on a private
  `dbus-daemon` in the test folder (KDE owns `org.freedesktop.Notifications` on the session
  bus) and KWin's display: `basuctl --user call ... Notify` returned id 1, the notification was
  drawn top right (screenshot), `makoctl list` printed it, and a call to a missing method
  failed cleanly with "Unknown method" (rc 1).

## Cleanup
Installed for the tests and purged afterwards (none was installed before): basu, mako,
xios-sdl2, xios-sdl-smoke, crispy-doom, freedoom, openttd, wesnoth, libsdl2-mixer-2.0-0,
libsdl2-image-2.0-0, libboost-game1.90. `apt-get clean` run; the test folder and probe deleted.
No new crash reports. `/var/jb/var/mobile/.wesnoth` (2026-12-06 23:07) predates this work
(O11's wesnoth run) and was left.

## Questions for the owner

1. **(xios-sdl2, low) Programs that keep SDL's `main` renaming.** The installed `SDL_main.h` still
   renames `main` to `SDL_main` on this target, so a program that does not define
   `SDL_MAIN_HANDLED` needs libSDL2main's `main()`. build_base has `libSDL2main.a`, but the
   xios-sdl2-dev deb does not ship it (and `sdl2.pc` doesn't list it), so such a program would not
   link on the iPad. Options: (a) ship `libSDL2main.a` in xios-sdl2-dev (SDL's dummy main, now
   correct since the library starts ready); (b) also make the installed header skip the renaming
   for this build, so no `SDL_MAIN_HANDLED` is needed at all; (c) leave it, every port defines
   `SDL_MAIN_HANDLED`. Recommended: (a), at the next xios-sdl2 rebuild; it is what upstream SDL2
   provides on every platform and needs no header change.
2. **(wesnoth, 0ad, low) Versioned dependency.** wesnoth and 0ad start only with xios-sdl2
   >= 2.32.10+ios6, but they depend on it unversioned (wesnoth through SDL2_mixer). Options: repack
   both now with `xios-sdl2 (>= 2.32.10+ios6)` (wesnoth's deb is 396 MB, 0ad's data is separate);
   or add it at each game's next rebuild (wesnoth NLS, S6 question 1). Recommended: at the next
   rebuild; `apt upgrade` already brings +ios6 with anything else.
3. **(games, low) The remaining `SDL_AUDIODRIVER`/`SDL_VIDEODRIVER` defaults** in the openttd,
   wesnoth, warzone2100 and 0ad wrappers are now redundant for xios-sdl2 (only Wayland and
   PulseAudio drivers, dummy and offscreen only on request). Drop them at each game's next rebuild,
   or keep them as harmless defaults? Recommended: drop at the next rebuild (SDL3, used by
   warzone2100, was not checked for its driver list here).

## Notes
- `docs/handoff/games.md` still says OpenTTD's series carries "`SDL_SetMainReady()` for the
  non-`SDL_main` entry point" and that wrappers reach xios-sdl2 with `DYLD_LIBRARY_PATH`; both are
  stale (not edited here).
- `x11/docs/ios-wiki` was not changed. A possible entry ("SDL2's iOS build refuses `SDL_Init`
  without the UIKit main") is about SDL, not iOS, so none is proposed.
