# webkitgtk 2.54.5 -> 2.54.6

Status: committed
Date: 2026-12-24  Commit: the one that adds this report

## Why
No security fixes are named for this release. The newest advisory, WSA-2026-0008
(https://webkitgtk.org/security/WSA-2026-0008.html, 18 Dec 2026), lists seven CVEs, all fixed in
2.54.3 or 2.54.4, which we already had.

Release notes (https://webkitgtk.org/2026/12/23/webkitgtk2.54.6-released.html, 23 Dec 2026, "a bug
fix release"):
- Touch-drag now produces change events.
- `webkit_authentication_request_get_port()` returns the default port (80 or 443) when the URL
  names none. This is the one documented API behaviour change.
- User-agent quirk for Amazon Prime Video.
- Hyphenation dictionaries are also looked up in the XDG data directories (we build without
  hyphenation).
- Reproducible JavaScriptCore build, build fixes for newer libc++ and for some GStreamer options,
  several crashes and rendering issues.

## What changed here
- `recipes/webkitgtk.mk`: version 2.54.6, and `WEBKITGTK_COMMIT` is
  `57bd049a46a7b7259b5c6af5acc9d4ac8322b752` (the peeled tag `webkitgtk-2.54.6`). The tarball
  matches upstream's published sha256.
- Patches: all applied, none dropped or rebased.
- `libwebkit2gtk-4.1-0.control`: `Depends` now also names six libraries the package links directly
  but got only through other packages: `libcairo-gobject2`, `libgpg-error0`, `libgtkintl`,
  `libicu78`, `libsqlite3-1`, `libz1`. I found no symbol used from `libcairo-gobject` or
  `libgpg-error`; they are linked anyway, so the package can't load without them.
- Debs, all `2.54.6+ios1`: `libjavascriptcoregtk-4.1-0`, `libjavascriptcoregtk-4.1-dev`,
  `libwebkit2gtk-4.1-0`, `libwebkit2gtk-4.1-dev`. The build took about half an hour.
- Features: none lost or gained. The files in the debs are the same as in 2.54.5 apart from the
  library version numbers, and the exported `webkit_*`/`jsc_*` functions are identical.
- Dependents: `epiphany` and `geary` need no rebuild. The install names are unchanged, and all 430
  WebKit/JSC functions they use are still there.

## Tests on the iPad
At 192.168.1.8. WebKit was not installed, so I installed `epiphany` 43.1+ios8 with 2.54.5 as the
baseline (11 packages), then upgraded the two WebKit libraries. After the `Depends` change I
reinstalled the repacked debs and ran the WebKit tests again.

| Test | 2.54.5+ios1 | 2.54.6+ios1 |
|---|---|---|
| `jsc` script (recursion, JSON, regex, sort, Map, BigInt, promises) | correct | identical output |
| `jsc` speed, versions swapped back to back, 16 runs each | 118-120 ms | 118-120 ms |
| Epiphany on an `iosc` desktop, Wikipedia over HTTPS, screenshot | rendered | same rendering |
| Local test page: localStorage, IndexedDB, 2D canvas, SVG, XML, worker, form controls | all work | all work |
| Same page: WebGL | **no context** | **no context** |
| WebKit helpers gone 15 s after closing Epiphany | yes | yes |
| New WebKit, Epiphany, jsc or iosc crash reports | none | none |
| `shell-smoke.sh` | 70 checks, 0 failed | 70 checks, 0 failed |

Result: no regression.

**WebGL does not work, and didn't before this update.** It is compiled in but had never been tested
on the iPad. On 2.54.5 I checked that the web process loads our ANGLE and Metal, so the libraries and
the GPU driver are found; creating the WebGL context then fails. I did not find which step fails:
WebKit's messages for it are not in a release build. The setup runs WebKit's own ANGLE on top of
ours (patches 0012, 0028, 0029).

Not tested: the fixes themselves (touch-drag, Prime Video, authentication port), Geary (not
installed; only its symbols were checked), typing, scrolling and long sessions.

Cleanup: I removed the 11 packages, the test files and the screenshots, and stopped the `iosc`
desktop I had started. That also closed the Xios app, which was open before I began.

Another session was using the iPad at the same time: `gl4es` went to +ios8 and `metalgl` to +ios2,
and `glxinfo`/`glthreads` crash reports appeared between 02:09 and 02:32. None of that is from this
update. If that session was using my desktop, it lost it at 02:40.

## For the owner
WebGL, no hurry: do you want it fixed? The next step is a build with WebKit's WebGL logging on, to
see which step fails. The alternative is `port-review/O2.md` question 5(b), building the bundled
ANGLE directly on Metal.
