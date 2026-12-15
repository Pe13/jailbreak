# Keyboard: iOS layouts in the desktops, KeyRemap (key remapping on iOS)

Hardware-keyboard work that is not specific to one desktop. Started 2026-12-11 from
`niri-noctalia.md` (its items 58-61 moved here and renumbered). The niri layout fix itself
stays there (item 56: niri takes `~/.config/xios/keyboard` through `XKB_DEFAULT_LAYOUT`).

The owner's keyboard: Logitech Combo Touch (vendor 1133, product 53521 = 0xd111) on the Smart
Connector (HID transport `AID`, product name "Apple AM003"); its top row has iOS keys (Home,
Lock, ...) instead of Esc and the F-keys. iOS keyboards enabled: Italian, Greek.

Probe for everything below: `x11/linux-build/probes-ios-platform/hid-keys.c` (`list`, `watch`,
`map`, `unmap`, `prefmap`), results in `hid-keys-results-2026-12-11.txt`.

## Owner questions and status

1. **Desktop layouts follow the iOS keyboards. Approved: option (a) (owner, 2026-12-11), not
   started.** Today nothing in Xios reads iOS's layout: the app sends key positions (HID usage ->
   a fixed US keysym) and iosc, KWin, Mutter and niri take the layout from
   `~/.config/xios/keyboard` (default `it`). iOS keeps the active keyboard in
   `com.apple.keyboard.preferences` `KeyboardLastUsed` (`it_IT@sw=QWERTY;hw=Automatic`; Greek:
   `el_GR@sw=Greek;hw=Automatic`), readable without a tweak. Measured: Ctrl+Space in Notes
   changes it within a second; with the Xios app in front it does not change, because iOS only
   switches keyboards while a text field is focused and Xios has none.
   (a), approved: at desktop start Xios reads `KeyboardLastUsed` and the enabled keyboards, maps
   them to xkb layouts (`hw=Automatic` -> by language: it_IT -> it, el_GR -> gr; named `hw=`
   layouts through a table) and gives the desktop the whole list; switching happens inside the
   desktop with its own shortcut. (b), rejected: make Xios a text input client so iOS switches
   and Xios follows (iOS text handling would sit on the raw key path).
2. **Home and Lock as Esc and Canc, no tweak (done, 2026-12-11).** What the keys send (watch,
   owner pressing): Home = consumer Menu 0xC00000040; Lock = consumer Power 0xC00000030, then
   keyboard Power 0x700000066 (the system also posts a vendor-0 Power). Settings > Modifier Keys
   stores its remaps in `com.apple.keyboard.preferences` `ModifierKeysRemapping`, keyed
   `"<product>-<vendor>"`, as `{HIDKeyboardModifierMappingSrc, HIDKeyboardModifierMappingDst}`
   pairs (code = page << 32 | usage; the owner's Globe -> Escape was 0xC0000029D ->
   0x700000029), and iOS applies the list to the keyboard as the service property
   `HIDKeyboardModifierMappingPairs` at every connect. Monitor clients see events after it.
   Measured: (i) `UserKeyMapping` set live on the service (HID admin client) remaps Home -> Esc
   and Lock -> Delete Forward 0x70000004C at once (owner confirmed); (ii) the same pairs written
   into `ModifierKeysRemapping` are applied by iOS after the keyboard is reattached (all four
   pairs on the service, owner confirmed). So iOS keeps non-modifier remaps by itself: no
   daemon, and it should also hold before the jailbreak is re-run after a reboot (reboot not
   tested). Backup of the plist from before the tests: `/var/jb/var/mobile/tmp/kbbackup/`.
3. **KeyRemap app (built 2026-12-11, 0.1.0; a deb since 0.4.0, see item 4).** Owner:
   configurable in a Theos app, nothing hardcoded in a daemon, permanent, can be switched off. `apps/KeyRemap`
   (scaffolded with `nic.pl`, bundle id `com.pe13.keyremap`, `.tipa` only, built with
   `make package FINALPACKAGE=1 PACKAGE_FORMAT=ipa`; see its README). It edits
   `ModifierKeysRemapping`, sets the same list live on the keyboard, has a per-keyboard switch
   (off keeps the pairs in the app's own defaults) and records keys for new remaps. Installed
   with `trollstorehelper install`. Tested: lists the keyboard and its pairs; the switch off
   removed the entry and the live pairs, on put them back (me); "Add Remap" works (owner).
   Not tested: a reboot; whether Settings > Modifier Keys edits replace the app's pairs.
   Nothing similar found online (2026-12-11).
4. **Globe as Fn, Fn+Esc as Fn lock, top row as F1-F12 (owner, 2026-12-11): investigating.**
   Apple's keyboard filter (IOHIDFamily-2238.120.5, `IOHIDKeyboardFilter.mm`, read online) has
   Fn layers, but its Fn tables (`FnKeyboardUsageMap`, `FnFunctionUsageMap`) are read only when
   the keyboard opens and cannot be set afterwards (`setPropertyForClient` accepts the modifier
   pairs, `UserKeyUsageMap`, `FKeyMode`, a Ctrl map, but not those); it has no Fn lock. Its
   order: Fn-layer and modifier-layer lookups, then the modifier pairs, then the user map; the
   Fn state comes from keys already down, after remapping. So a static remap cannot give an Fn
   layer on this keyboard. Proposal: a small helper in KeyRemap that watches the keyboard
   (monitor client) and, while Globe is held or Fn lock is on, sets `UserKeyMapping` on it
   (top-row codes -> F1-F12); Fn+Esc toggles the lock. It has to run in the background, so it
   needs starting at boot (a jailbreak LaunchDaemon installed and switched on/off by the app).
   Top row codes (watch, 2026-12-11), between Home and Lock, F1-F12 in order: consumer
   0x70 brightness down, 0x6F up, 0x1AE on-screen keyboard, 0x221 search, 0x7A/0x79 keyboard
   backlight down/up, 0xB6 previous, 0xCD play/pause, 0xB5 next, 0xE2 mute, 0xEA/0xE9 volume
   down/up (page 0x0C). **Owner: the helper; the Fn key a setting in the app (default Globe).**
   **Built, KeyRemap 0.2.0:** per keyboard an "Fn layer" section (switch, Fn key and Fn lock key
   recorded by pressing them, Fn pairs editable, "Restore Default Top Row"); `keyremapd` in the
   app bundle, installed as root by the app (`/var/jb/usr/libexec/keyremapd`, LaunchDaemon
   `com.pe13.keyremapd`, runs as mobile) when the first layer is switched on, removed when the
   last is switched off. Tested by me: switching on installed and started it (launchd state
   running) and removed the Settings Globe -> Esc pair.
   **Owner test of 0.2.0: the layer did nothing** (Globe held + top row = the iOS actions).
   Checked: keyremapd read the settings (12 pairs) and, as mobile, can set and clear
   `UserKeyMapping` on the keyboard (`keyremapd layer on|off`, read back 12/0). Suspected cause:
   its monitor client called `IOHIDEventSystemClientSetMatching` with an empty dictionary (for
   reconnect callbacks), which the probe never did; 0.3.0 drops it and detects reconnects from
   the events. 0.3.0 also: helper log of transitions only (`/var/mobile/Library/Logs/keyremapd.log`),
   `keyremapd status`, the app reinstalls an outdated helper at launch, pairs removed for the Fn
   key are restored when the layer is switched off (owner; 0.2.0 removed Settings' Globe -> Esc
   without keeping it, so that one must be re-added by hand), and a Key Tester screen (UIKit
   presses as an app gets them, plus every HID key event after all remaps).
   **0.3.0 result:** the helper log shows Fn down/up and the layer switching on 2-4 ms after
   each Fn down, so the matching call was the cause (not yet confirmed by the owner that the
   F-keys reach apps).
   **0.4.0 (owner, 2026-12-11): a deb in the LAN repo, not a .tipa** (recipe
   `com.pe13.keyremap.mk`; `keyremapd` owned by the package in `/var/jb/usr/libexec`, the app
   only adds or removes its LaunchDaemon). Also: a normal remap of the Fn key is refused while
   its layer is on (owner found Globe -> Esc accepted and shown as both); an app icon
   (`icon/icon.svg`). Tested by me: installed from the LAN repo after removing the TrollStore
   copy; postinst restarted the helper on the new binary; the settings survived; the switch off
   removed the LaunchDaemon and restored the Globe pair, on put the LaunchDaemon back (helper
   running) and removed the pair again. Not checked: the icon on the Home Screen.
   **Owner 2026-12-11: F-keys work with Globe held.** Open: (1) the icon's arrows don't say
   "keys" clearly enough (the owner thought of a globe, but it reads as a layout switch); I
   proposed two keycaps "A" and "B" with the arrows between them, not applied. (2) The key light
   keys now only raise the backlight to the first level and can't lower it; cause unknown.
   UserKeyMapping is empty with the layer off, and the codes are 0xC00000079/0x7A. CoreBrightness
   has keyboard auto-brightness on, with a learned curve that falls to 0.13 at 300 lux
   (`KeyboardBacklight` in com.apple.CoreBrightness.plist). Asked the owner to check in the Key
   Tester whether the keys arrive unchanged, and to try with the Fn layer off.
   **0.5.0: removing the package restores the remaps from before the install** (owner). postinst
   of a fresh install runs `keyremapd snapshot` (to /var/mobile/Library/KeyRemap/original.plist);
   prerm on removal runs `keyremapd restore`: it writes the list back and sets it live, clears
   UserKeyMapping and the app's FnLayers/DisabledKeyboards, and deletes the copy. On this iPad
   the copy was seeded by hand with the pre-KeyRemap list (Globe -> Esc only; probe results
   line 5). Tested by running restore for real, then putting the owner's setup back. The app's
   prefs live in /var/jb/var/mobile/Library/Preferences: Dopamine's passwd gives mobile that HOME.
   cfprefsd wrote them there even with HOME=/var/mobile. Note: `ps aux` truncates over ssh, so
   use `ps -axww`. One unexplained state: at 14:34 the helper was running but its LaunchDaemon
   plist was gone (the app showed the layer on); switching the layer off and on fixed it. Explained by the owner: they had uninstalled and reinstalled 0.4.0 just
   before. Its prerm removed the plist but left FnLayers on, and the old helper kept running
   after the bootout. 0.5.0's restore clears FnLayers; 0.5.1's prerm also runs `killall keyremapd`.
   **0.5.1:** two-keycap icon (A, B, swap arrows; the heads continue the curves), checked on
   the Home Screen. Backlight: the owner sees Key Light Up arriving unchanged in the Key Tester,
   with the layer on and off, and the light still doesn't change; they tried a reboot.
   After the reboot and re-jailbreak (the first attempt kernel panicked), the backlight was
   still stuck. A few minutes later it worked again by itself. So it was not KeyRemap: the keys
   arrived unchanged, and the Fn layer was off at the time, so the helper wasn't running. Most
   likely the cause is in iOS's keyboard brightness (CoreBrightness) or the keyboard. If it
   comes back, look there first.
6. **Phantom Canc, fixed (2026-12-11).** The keyboard sends bare keyboard-Power downs
   (0x700000066, no key-up, no key pressed) in bursts; item 2's pair 0x700000066 -> Delete
   Forward turned each into a Canc. That pair was removed from the saved setting and the live
   list; Lock keeps consumer Power -> Canc. Not tested: whether the Lock key still locks now.
   KeyRemap records every code a key sends within 0.6 s, so it would add such a pair again for
   Lock: to fix there (skip codes that also arrive with no key pressed, or let the user untick
   them). Also seen once, not reproduced: a live list reset to Settings' pairs right after the
   setting changed; KeyRemap should re-apply its list shortly after each change.
5. **DriverKit instead of a helper? (owner asked, 2026-12-11).** Found on the iPad: the Combo
   Touch is already driven by a DriverKit driver, Apple's `AppleUserHIDEventDriver`
   (`com.apple.AppleUserHIDDrivers.dext`, personality on `IOHIDInterface`, `IOProbeScore` 1),
   and HIDDriverKit, USBDriverKit, PCIDriverKit, AudioDriverKit are present
   (`/System/DriverKit/System/Library/Frameworks`, `driverkitd`). So a dext matching this
   vendor/product with a higher probe score would replace Apple's driver, and an Fn layer there
   has no timing race. Obstacles: (i) one driver serves keyboard, trackpad and mouse
   (DeviceUsagePairs 1/6, 1/7, 1/8, 1/128 and the digitizer pages); Apple's subclass is private,
   so ours would have to subclass the generic `IOUserHIDEventDriver` and could lose trackpad
   behaviour; (ii) building: Theos's SDK has only the DriverKit `.tbd` stubs, no headers, and
   `iig` (the generator for `.iig` interfaces) is a macOS Xcode tool; (iii) loading: dexts need
   Apple-granted DriverKit entitlements and approval in Settings; whether a fakesigned dext from
   a TrollStore app is accepted by `driverkitd` and the kernel is unknown (no public precedent
   found yet). Recommendation given: the helper first; a DriverKit spike only if the helper is
   not good enough.
7. **Done (2026-12-11, zsh 5.9+ios1): Canc (Delete) printed `~` in foot and Konsole, deleted in Firefox (owner, 2026-12-11).**
   Cause, checked on the iPad: the key arrives correctly (Firefox acts on the Delete keysym;
   foot's terminfo `kdch1` is `\E[3~`, the sequence the terminal then sends). The shell is the
   problem: mobile's shell is zsh, zsh reads `/var/jb/etc/zshrc` (compiled-in etcdir), that
   file does not exist, Procursus's zsh 5.9 ships none, and zsh's default keymap binds only
   `^D`, `^H` and `^?`. An unbound `ESC [ 3 ~` makes zle swallow `ESC [ 3` and insert `~`.
   Linux distributions hide this with a system zshrc that binds keys from terminfo (Debian's
   `/etc/zsh/zshrc`; CachyOS's `cachyos-zsh-config`). Home, End, Insert, Page Up/Down and
   Ctrl+arrows have the same problem. Reproduced (niri test slot, foot, injected keys):
   `xyz`, Left, Left, Delete gave `x~yz`; with a test zshrc binding `$terminfo[kdch1]` and
   `^[[3~` to `delete-char` it gave `xz`. Konsole was not tested (same zsh, same cause).
   Proposed fix: ship `/var/jb/etc/zshrc` in `xios-desktop-defaults` (already owns
   `etc/profile.d/xios.sh`), binding those keys from `$terminfo` plus the raw CSI forms, and
   turning on keypad mode in `zle-line-init` as Debian does. It also fixes the iPad's SSH and
   NewTerm sessions. The owner's own `~/.zshrc` stays untouched.
   **Decided (owner, 2026-12-11): in the zsh package itself**, and bash and fish likewise if
   they need it. Done: `recipes/zsh.mk` (Procursus's recipe, now ours; zsh.org moved 5.9 to
   `pub/old`, so it downloads from SourceForge with a SHA-256 check), port patch
   `x11/ports/zsh/patches/0001` adds `xios/zshrc`, installed as `/var/jb/etc/zshrc` (a
   conffile, through PACK). Installed; tested in a niri test slot with the owner's own
   `~/.zshrc` loaded: Delete, Home, End and Ctrl+Left all work (`CAxzB` from xyz, Left x2,
   Delete, Home A, End B, Ctrl+Left C). **bash needs nothing**: readline binds Delete, Home,
   End, Insert and Page Up/Down from terminfo by itself; tested the same way with no
   `~/.inputrc` or `/var/jb/etc/inputrc` (`AxzB`), so bash was not rebuilt. **fish** is not
   installed (Procursus has a stock 3.7.1 recipe); fish binds these keys itself, so it would
   need no file. Not tested: Konsole (same zsh), NewTerm, SSH.
   **Shell upgrades (owner, 2026-12-11), all installed on the iPad:**
   - zsh 5.9.2+ios1: NEWS since 5.9 lists only additions. Configure is told mmap works
     (`ac_cv_func_mmap_fixed_mapped=yes`): the cross build said no, and zsh/mapfile's non-mmap
     fallback no longer compiles in 5.9.2. SSH as mobile (zsh login shell), the owner's
     `~/.zshrc` with no errors, the system zshrc loaded.
   - bash 5.2.37+ios1 (recipe now ours): GNU patches 22-37, all bug fixes. Host tools built
     as C17 (`CFLAGS_FOR_BUILD`), since GCC 16 defaults to C23; drop at bash 5.3. A niri
     slot started and stopped on it (the session scripts are bash).
   - fish 4.9.3+ios2 (new recipe `fish.mk`, Rust, cargo only; replaces Procursus's 3.7.1):
     port patch 0001 makes fish exec through libiosexec (in +ios1 no `#!/bin/sh` script ran
     from fish) and use /var/jb/bin/sh. Tested: scripts with and without `#!`, `firefox
     --version`, regex (bundled PCRE2, no JIT), fish_indent/fish_key_reader (links to fish),
     Delete/Home/End in foot. The recipe links libiosexec by path, because a `-L` into
     build_base made ld take Procursus's libpcre2-32.a (its JIT calls the macOS-only
     `pthread_jit_write_protect_np`).
9. **Done (2026-12-11, fish 4.9.3+ios3): Sphinx installed by the owner; the man pages are embedded, and the build now fails without Sphinx (`FISH_BUILD_DOCS=1`).** **fish's manual needs Sphinx on the build host.** fish embeds its man pages at build time
   with `sphinx-build`; without it the build skips them (a warning), so `abbr --help`, `man
   abbr` and `help` for builtins don't work. **Question:** please install Sphinx on the host
   (`python-sphinx` on CachyOS), then I rebuild fish (+ios3). The alternative is building
   without the manual, a feature cut.
10. **Done (2026-12-11, xios-session 1.0.86-54; owner: "patch the launcher"): `xios-user-shell` sets `PWD` to the home it enters. Tested in a niri test slot: fish's prompt shows `~`, `pwd` = `/var/jb/var/mobile`. Running desktops get it at their next start. -54 shipped nothing else: every other shipped file matched the installed -53.** **Shells in niri show the physical home path** (`/p/p/5/d/p/v/mobile` in fish's prompt,
   `pwd` = `/private/preboot/.../procursus/var/mobile`). Cause: niri runs with that physical
   directory as its cwd and no `PWD` in its environment, so foot and the shell inherit it and
   cannot shorten it to `~`. zsh's `%~` would show the same. Proposed fix: the session
   launcher does `cd "$HOME"` and exports `PWD="$HOME"` before starting the desktop (all
   presets, in `xios-session-lib.sh`). **Question:** go ahead? That file has uncommitted work
   from another session, which the xios-session rebuild would ship too.
   Owner asked how other shells cope. Measured on the iPad (mobile, cwd = the physical home,
   started once with no PWD and once with PWD=$HOME): zsh prints `/var/jb/var/mobile` either
   way (it falls back to $HOME when that names the current directory); bash and fish print
   the physical path without PWD and `/var/jb/var/mobile` with it (they trust only PWD, as
   POSIX's logical path rules expect). So the launcher fix covers all three; patching bash
   and fish to copy zsh would be two patches at the wrong layer.
11. **Done (2026-12-11, man-db 2.9.4-4+ios1): man-db `Depends: text-cmds` (owner: man should depend on it; text-cmds itself comes from Procursus, not built here).** Procursus's recipe rebuilt unchanged apart from that line (same file list as the installed -4). libpipeline (link-time only, not shipped) now downloads from Savannah: its old mirror serves an error page; tarball checked against Colin Watson's signature. Tested: apt pulled text-cmds 1:165.100.8 from Procursus; piped `abbr --help` and `man ls | grep` work. 11. **`abbr --help` in fish fails: `man: can't execute col`.** fish's builtin help runs man
   (man-db), which pipes through `col`; Procursus ships `col` in `text-cmds`, which man-db does
   not depend on, and it is not installed. Update: man-db runs `col -b -p -x` only when its
   output is not a terminal (to strip bold/underline), so `abbr --help` works in a terminal
   (checked in a pseudo-terminal); only `man x | ...` and `man x > file` fail. Proposal: build `text-cmds` here (stock Procursus
   recipe, +ios1) and add it to fish's Recommends next to man-db. Alternative: install
   Procursus's prebuilt text-cmds on the iPad. **Question:** which? Recommended: build it.
8. **Layout switch shortcut (owner asked, 2026-12-11).** Today there is none, in any desktop:
   each desktop gets exactly one layout (`~/.config/xios/keyboard`), so there is nothing to
   switch to until item 1 lands. CachyOS's niri + Noctalia defaults have none either (their
   `xkb` block is commented out; Noctalia offers `noctalia msg keyboard-layout-cycle`, unbound).
   Upstream niri suggests `Mod+Space { switch-layout "next"; }` (commented out); since niri
   26.04+ios8 (CachyOS's binds) Mod+Space is free in niri, but iPadOS keeps Cmd+Space unless
   Settings > Xios sends it to the desktop.
   **Question, for item 1:** which shortcut? Options: (a) Ctrl+Space, what iOS uses (needs a
   check that the app receives it; in terminals and Emacs it is otherwise NUL / set-mark);
   (b) Alt+Shift (xkb `grp:alt_shift_toggle`), the common Linux choice, the same in niri, KDE
   and GNOME through xkb; (c) Cmd+Space in niri only (needs the Settings > Xios switch).
   Recommended: (b), one xkb option for every desktop and no clash with any app bind.

12. **Works again, cause unknown (owner, 2026-12-13: remaps and the Fn layer both work; no
    change made). KeyRemap stopped working (owner, 2026-12-13): a remap made in the app did not
    remap, and the Fn layer did nothing.** Checked on the iPad (0.5.1, up since the
    reboot of 2026-12-11 14:56): the app's settings and iOS's `ModifierKeysRemapping` hold
    what the app wrote; the keyboard service is the same one as on 12-11 (Logitech 1133/53521,
    AID, "Apple AM003", the only keyboard service); both lists set and read back on it; the
    keyboard filter is attached (it answers `HIDCapsLockState`); keyremapd sees Globe and
    switches the layer 4 ms later (`layer on (12 pairs) on 1/1 service(s)` in its log). No
    keyboard-related package changed since 12-11, and no tweak injects into backboardd. Not
    known yet: whether a real key comes out remapped. The owner confirmed F-keys with 0.4.0,
    before that reboot; nothing since the reboot shows the remaps working.
    **Test asked of the owner:** with `hid-keys watch` running and `UserKeyMapping` Mute -> Esc
    set by hand, press Globe 3 times, then Mute 3 times, in Notes; say whether Mute muted.
    **Result (2026-12-13 01:57-02:02):** remapping worked again: Esc arrived from the keyboard
    11 times, and the owner says the Mute -> Esc mapping worked, then a `u` -> Esc remap made in
    the app worked too. The manual Mute mapping disappeared when the owner recorded `u`. That is
    by design: recording clears `UserKeyMapping` so it sees the real key, and only keyremapd puts
    a layer back afterwards (it was not running, and the manual pair was not the app's). Why
    nothing remapped earlier is not explained; nothing was changed on the iPad except the test
    pair. At 02:02 the saved list held only Globe -> Esc (the owner removed `u`). Owner: "kinda"
    meant only the vanished test pair; the Fn layer works. If it comes back: run `hid-keys
    watch` first (remapped codes arrive already changed), then compare the live
    `HIDKeyboardModifierMappingPairs` with `ModifierKeysRemapping`; the suspect is item 6's
    unreproduced reset of the live list to iOS's saved pairs right after a settings change.
13. **Remaps not applied after a reconnect, fixed in KeyRemap 0.5.2-0.5.4 (2026-12-15); owner:
    everything works (a reattach was not reported separately).** Owner: Left Control as Fn and Globe ->
    Left Control set in the app, not applied, while Home -> Esc and Lock -> Canc worked. Measured:
    the saved list had all three pairs, the live one only Home and Lock (iOS had applied those at
    the 17:52 reconnect; Globe was added after it). Cause, inferred from `keyremapd.log`: an HID
    admin client made before the keyboard reconnected can no longer set properties on it (`on 0/1
    service(s)`, starting after reconnects in two separate runs on 2026-12-13), and a restarted
    process can. The app had been running since 2026-12-13 and ignored the failure. 0.5.2: app
    and helper make new clients, and the app re-applies the saved list when it comes to the
    front. This may also explain item 12 (not shown).
    Second problem: the helper sees codes after iOS's pairs, so with Globe -> Left Control both
    keys would have been Fn. An Fn key other than Globe now gets the pair Fn key -> Globe while
    its layer is on, and the helper matches Globe. Checked on the iPad after the install: all
    four pairs live, helper log `Fn arrives as 0xc0000029d`. `hidutil property --get` prints
    `(null)` for the live pairs even when they are set: use `hid-keys list`.
    **Owner test of 0.5.2 (2026-12-15):** Globe acts as Ctrl; Left Control as Fn did nothing, and as
    Globe it only switches the layout (no Globe shortcuts). Cause (helper log, and
    `IOHIDKeyboardFilter.mm` `resetModifiedKeyState`): setting `UserKeyMapping`, i.e. switching the
    layer, makes the filter send a key-up for every held key that was remapped, so the Fn key looked
    released 0-7 ms after the layer went on. No live-settable list avoids it. 0.5.3 (installed, not
    yet tested with key presses): the helper ignores that key-up (it has no original event as a
    child) and waits for the real one. The rest of iOS still sees the early key-up, so Left Control
    looks like a tapped Globe: it can switch the layout on each Fn use, and cannot do Globe shortcuts.
    **Owner test of 0.5.3:** F1-F12 work from Left Control. The keyboard switcher appearing is fine,
    but it selects the emoji keyboard at once, and Globe shortcuts do not work: both because iOS
    sees Globe released at once. **0.5.4 (2026-12-15, owner: everything works):** the app
    remaps the Fn key to a private code (`KR_FN_CODE`, page 0xFF4B) and keyremapd sends iOS its own
    Globe down/up (`IOHIDEventSystemClientDispatchEvent`, the keyboard's sender ID) for as long as
    the key is held. The app must be opened once after the upgrade to change the pair. If iOS
    had ignored the sent Globe, the fallback was a key that is only Fn.
