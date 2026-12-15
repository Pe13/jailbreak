# KeyRemap

A jailbreak app (rootless deb) that remaps hardware keyboard keys system-wide on iOS 16 (tested
on an iPad Air 5, iOS 16.6, Dopamine, with a Logitech Combo Touch). Theos project, scaffolded
with `$THEOS/bin/nic.pl` (`iphone/application_modern`). Versions up to 0.3.0 were TrollStore
`.tipa` builds; from 0.4.0 it is a deb, because the Fn layer's helper needs the jailbreak anyway.

## How it works

iOS keeps the remaps of Settings > General > Keyboard > Hardware Keyboard > Modifier Keys in
`com.apple.keyboard.preferences`, key `ModifierKeysRemapping`: a dictionary from
`"<product>-<vendor>"` to pairs `{HIDKeyboardModifierMappingSrc, HIDKeyboardModifierMappingDst}`
(code = usage page << 32 | usage). Each time the keyboard connects, iOS applies that list to it as
the service property `HIDKeyboardModifierMappingPairs`, and the keyboard filter applies any pair,
not only modifier keys (tested 2026-12-11: Home key -> Esc, Lock key -> Delete Forward).

So the app only edits that list; iOS makes it permanent, with nothing of ours running at boot. It
also sets the same property on the connected keyboard so a change takes effect at once. The
switch per keyboard removes its list from iOS's setting (and from the live keyboard) and keeps a
copy in the app's own defaults, to put back when switched on. Settings > Modifier Keys edits the
same list and can replace what the app wrote.

## Fn layer (keyremapd)

iOS's keyboard filter reads Fn layers only when a keyboard opens and has no Fn lock, so the Fn
layer needs a helper. Per keyboard the app stores (its defaults, `FnLayers`, see `KRConfig.h`)
an on/off switch, the Fn key (default Globe), the Fn lock key (default Esc: Fn + Esc toggles the
lock) and the Fn pairs (default: the Combo Touch top row as F1-F12). `keyremapd` (`helper/`,
shipped inside the app) watches those keyboards with an HID monitor client and, while the Fn key
is held or Fn lock is on, puts the pairs on the keyboard as `UserKeyMapping`, the list applied
after iOS's own remaps. It switches only when no key of the layer is held, so a key always comes
up under the mapping it went down with. It re-reads the settings on the Darwin notification
`com.pe13.keyremap.changed` and re-applies the layer when a keyboard reconnects.

The package installs `keyremapd` in `/var/jb/usr/libexec`. Switching the first Fn layer on runs
`keyremapd install` as root (persona override): it writes and loads the LaunchDaemon
`/var/jb/Library/LaunchDaemons/com.pe13.keyremapd.plist` (runs as `mobile`, started at boot by
the jailbreak). Switching the last one off runs `keyremapd uninstall`, which removes it; the
remaps the layer had removed for its Fn key are then put back. An Fn key other than Globe gets the
pair Fn key -> `KR_FN_CODE` (a private code) in iOS's list while the layer is on, and the helper
matches that: it sees codes after iOS's pairs, so without this, Left Control as Fn plus Globe ->
Left Control would make both keys Fn. While the key is held the helper sends iOS a held Globe, so
the keyboard switcher and the Globe shortcuts work from it. While a layer is on, a normal
remap of its Fn key is refused. `keyremapd status` prints what the daemon sees; it logs its
transitions (never other keys) to `/var/mobile/Library/Logs/keyremapd.log`. Switching a layer on also
removes any normal remap of its Fn key, which would hide the key from the helper.

"Add Remap" records the next key pressed and released on that keyboard through an HID event
monitor, with the keyboard's remaps lifted meanwhile, so it records the real key. Every code that
goes down and comes up with it gets a pair; codes that only go down are skipped: the Combo Touch
sends bare keyboard Power downs on its own (and one after Lock), and remapping that code to
Delete Forward once turned each of them into a stray Canc. "Add Fn Remap" records the key as it
arrives after iOS's remaps, which is what the Fn layer matches.

The facts come from `x11/linux-build/probes-ios-platform/hid-keys.c` and
`hid-keys-results-2026-12-11.txt`.

## Build and install

The deb comes from the Procursus recipe `x11/linux-build/recipes/com.pe13.keyremap.mk` (control,
maintainer scripts and changelog in `x11/linux-build/build_info/com.pe13.keyremap.*`), which runs
this project's `make stage` with a clean environment and packages the stage under `/var/jb`:

```bash
cd /home/pi/repos/jailbreak && python3 bin/sync-procursus.py /home/pi/repos/Procursus-roothide --only com.pe13.keyremap
cd /home/pi/repos/Procursus-roothide && make rebuild-com.pe13.keyremap-package
```

Then install `com.pe13.keyremap` from the LAN repo. Bump `DEB_COM_PE13_KEYREMAP_V` and add a
changelog entry for every rebuild (and keep `control`'s Version, used only by Theos, the same).
postinst registers the app and restarts `keyremapd` if a layer has it enabled; on a fresh
install it first saves iOS's Modifier Keys list (`keyremapd snapshot`). prerm stops the helper;
on removal it puts that list back, live too (`keyremapd restore`), and drops the LaunchDaemon.

The icon is `icon/icon.svg`; `icon/render.sh` renders the `Resources/AppIcon*.png` sizes.

Entitlements: the app (`entitlements.plist`) has HID admin and event-monitor clients, no
sandbox, write access to `com.apple.keyboard.preferences` and persona override (to run the
helper as root); the helper (`helper/entitlements.plist`) has the HID clients and read access
to the app's settings.
