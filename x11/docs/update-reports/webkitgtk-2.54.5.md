# webkitgtk 2.54.4 -> 2.54.5

Status: committed
Date: 2026-12-15  Commit: none

**Update 2026-12-15:** committed together with the webkitgtk-modern -> webkitgtk rename, at the owner's request. The 2.54.5 debs' own changelog has only the newest entry: this update replaced the file instead of adding to it. The older entries are back in the repository and return to the deb at the next repack. The text below is from before that.

**Read this first:** the build worked and the device tests passed. The status is
`awaiting-device-test` only because I could not commit. This is the same block as the
2.54.4 report: the recipe and the patch folder are untracked files from your uncommitted
webkitgtk-modern -> webkitgtk rename, and the changelog was already modified before I started.
A retest will not change that. The fix is in "For the owner", point 1.

## Why
No security fixes. No WebKitGTK advisory names 2.54.5. The newest advisory is WSA-2026-0007
(https://webkitgtk.org/security/WSA-2026-0007.html, 18 Nov 2026), and its fixes were already
in 2.54.3 and 2.54.4. https://webkitgtk.org/security.html lists nothing newer.

Release notes (https://webkitgtk.org/2026/12/14/webkitgtk2.54.5-released.html, 14 Dec 2026,
"a bug fix release in the stable 2.54 series"):
- PGO instrumentation added for Skia (only matters for PGO builds, which we don't do).
- Font optical sizing is applied again.
- WebXR jitter fixed (we build without WebXR).
- Collapsed table borders are painted when CSS zoom makes them thinner than half a pixel.
- Media over custom URI schemes loads again (we build without GStreamer).
- Video playback on rts.ch.
- The AT-SPI PropertyChanged signal is emitted again.
- BSD build fix, plus crashes and rendering issues.

Upstream documents no behaviour changes beyond these fixes.

## What changed here
- `recipes/webkitgtk.mk`: `WEBKITGTK_VERSION` 2.54.4 -> 2.54.5. `WEBKITGTK_COMMIT` is
  `0916716e063b4a878ca5fc898e97929308156899`, the peeled tag `webkitgtk-2.54.5` (tag object
  `a84d68cc…`), used by the hydration script. The revision stays `+ios1`. The recipe pins no
  checksum. The downloaded tarball matches upstream's `.sums` sha256,
  `006a84c92c71a7f168d4dce7db8b3cbe7bd92fe6cb5c87565cdbfd56aedbd7b1`.
- Patches: none changed. All 31 in `ports/webkitgtk/patches` applied with no rejects. None
  were dropped, since none of the release notes touch what they patch.
- `build_info/libwebkit2gtk-4.1-0.changelog`: new `2.54.5+ios1` entry at the top.
- Debs in `build_dist/.../webkitgtk/`: `libjavascriptcoregtk-4.1-0`, `-4.1-dev`,
  `libwebkit2gtk-4.1-0` and `-4.1-dev`, all `2.54.5+ios1`. `JSCVersion.h` says 2.54.5.
  The library is now `libwebkit2gtk-4.1.0.24.8.dylib` (was `.24.7`). The install name,
  rpaths and Depends are the same as in 2.54.4.
- Build: `make rebuild-webkitgtk-package WEBKIT_NINJA_JOBS=8`, about 22 minutes with ccache.
  As in the 2.54.4 report, I had to add `/usr/bin/vendor_perl`, `~/cctools/bin` and
  `~/.cargo/bin` to `PATH` myself.

The full change, apart from the changelog entry:
```
-WEBKITGTK_VERSION := 2.54.4
-# Immutable commit of tag webkitgtk-2.54.4 (peeled), ...
-WEBKITGTK_COMMIT  := 9b6e0c31940db29942cba5889f6ec84a1b3360cc
+WEBKITGTK_VERSION := 2.54.5
+# Immutable commit of tag webkitgtk-2.54.5 (peeled), ...
+WEBKITGTK_COMMIT  := 0916716e063b4a878ca5fc898e97929308156899
```

## Tests on the iPad
iPad at 192.168.1.8. No WebKit was installed, and nothing on it depends on WebKit. For the
baseline I installed `epiphany` from the LAN repo, which brought in WebKit 2.54.4+ios1 (the
version currently built) and 10 other packages. I then upgraded only the two WebKit libraries
to 2.54.5+ios1 and reran the same tests, using the same scripts as the 2.54.4 report:

| Test | 2.54.4+ios1 | 2.54.5+ios1 |
|---|---|---|
| `jsc` shell script: recursion, JSON with UTF-8, regex, sorting 200k items, Map, private fields, BigInt, typed arrays, promises (run twice) | correct, 114-116 ms | identical output, 115-116 ms |
| Epiphany `--private-instance` on a fresh `iosc` desktop, Wikipedia "WebKit" over HTTPS, `grim` screenshot | rendered: text, web fonts, images, infobox, HTTPS lock | identical rendering |
| WebKit helpers gone 15 s after closing Epiphany | yes | yes |
| New crash reports (any process) | none | none |

Result: no regression.

Not tested: the fixes themselves (optical sizing, zoomed table borders, AT-SPI), Geary (not
installed), WebGL, scrolling, typing into forms, and long sessions.

Cleanup: I stopped the `iosc` desktop I had started, which also closed the Xios app. I purged
the 11 packages I had installed, and the iPad's package list matches the one from before the
test. I deleted the test files and screenshots on both sides.

## For the owner
1. **Commit.** The changes are in `recipes/webkitgtk.mk` (version and commit, above) and
   `build_info/libwebkit2gtk-4.1-0.changelog` (new top entry). The recipe also still holds the
   uncommitted 2.54.4 bump (see `webkitgtk-2.54.4.md`). Both can go in together with your
   rename, which takes the recipe straight to 2.54.5. Then set this report's and the 2.54.4
   report's status lines to `Status: committed`, so later runs stop retesting them.
2. **Runner PATH.** The runner still lacks `/usr/bin/vendor_perl` and `~/cctools/bin` (and
   `~/.cargo/bin`). I added them by hand again.
