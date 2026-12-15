# webkitgtk 2.54.0 -> 2.54.4

Status: committed
Date: 2026-12-14, retested 2026-12-15  Commit: none

**Update 2026-12-15:** committed together with 2.54.5 and the webkitgtk-modern -> webkitgtk rename, at the owner's request. The owner doesn't want WebKit kept on the iPad. The text below is from before that.

**Retest 2026-12-15:** the device tests ran again and passed again (see "Retest" below). The
status is still `awaiting-device-test` only because I still cannot commit: nothing about the
block has changed. Retesting a third time will not change it. You need to make the commit
(point 1 under "For the owner").

**Read this first:** the device tests ran and passed. None of the four statuses fits, and I
picked this one because it matches what the repo holds: a bump that is built but not
committed. I could not commit, because the recipe and the patch folder I had to change are
part of your uncommitted 2.44 -> 2.54 rename (see "For the owner"). Running it again will not
help: the next run hits the same block.

## Why
Security fixes: **WSA-2026-0007** (https://webkitgtk.org/security/WSA-2026-0007.html,
18 Nov 2026). It lists 24 CVEs fixed in 2.54.3, among them CVE-2026-113897, a sandbox escape.
Most of the others are use-after-free bugs and crashes reachable from web content. The full
list is on the advisory page. No advisory names 2.54.1, 2.54.2 or 2.54.4. WSA-2026-0006 covers
fixes up to 2.54.0, which we already had.

Release notes (bug fixes only; no Darwin, IPC, C-loop or JIT items, and no new dependencies):
- 2.54.1 https://webkitgtk.org/2026/10/02/webkitgtk2.54.1-released.html: Skia
  filter/compositing fixes, clipboard image paste, input-method fixes, crashes.
- 2.54.2 https://webkitgtk.org/2026/10/23/webkitgtk2.54.2-released.html: suspended pages and
  idle processes are released on memory pressure; bubblewrap fixes (our build has bubblewrap
  off).
- 2.54.3 https://webkitgtk.org/2026/11/18/webkitgtk2.54.3-released.html: pre-warmed web
  processes, input methods, gamepad, GStreamer 1.28, GCC 16 build.
- 2.54.4 https://webkitgtk.org/2026/12/02/webkitgtk2.54.4-released.html: memory use for
  WebSocket blobs, critical memory pressure, Nvidia fence leak, build fixes for builds with
  release logging off and with the bundled sysprof.

The only behaviour change upstream documents that could be visible here: under memory
pressure, WebKit now drops suspended pages and idle web processes sooner (2.54.2/2.54.4).

## What changed here
- `recipes/webkitgtk.mk`: `WEBKITGTK_VERSION` 2.54.4. `WEBKITGTK_COMMIT` is
  `9b6e0c31940db29942cba5889f6ec84a1b3360cc`, the peeled tag `webkitgtk-2.54.4`, used by the
  hydration script. The revision is reset to `+ios1`. The recipe pins no tarball checksum.
- Patch **0031** (videoless `JSHTMLMediaElementCustom.cpp`) dropped: 2.54.4 already wraps that
  file in `#if ENABLE(VIDEO)`. Removed from `series` too.
- Patch **0032** rebased: its `WebKitDownload.cpp` hunk (the `CStringView` include) is
  upstream now. The other two hunks are unchanged. All other patches applied as they were.
- `build_info/libwebkit2gtk-4.1-0.changelog`: new 2.54.4+ios1 entry. I reworded the entry after
  packaging, so the `changelog.Debian.gz` inside the debs has a shorter first draft of the same
  entry. It is fixed at the next repack.
- Debs in `build_dist/.../webkitgtk/`: `libjavascriptcoregtk-4.1-0`, `-4.1-dev`,
  `libwebkit2gtk-4.1-0` and `-4.1-dev`, all `2.54.4+ios1`. The headers say 2.54.4. The
  library file is now `libwebkit2gtk-4.1.0.24.7.dylib` (was `.24.3`).
- One thing I noticed: the library's install name is now `@rpath/libwebkit2gtk-4.1.0.dylib`,
  where the 2.54.0+ios6 deb had `/var/jb/usr/lib/...`. The binaries carry a `/var/jb/usr/lib`
  rpath, and Epiphany, which was built against the old name, loaded and ran fine.
- Full diff: `webkitgtk-2.54.4.diff` next to this report.
- Build: `make rebuild-webkitgtk-package` with `WEBKIT_NINJA_JOBS=8`, about 35 minutes
  (WebKit's CMake uses ccache).

The nightly runner's environment is missing two PATH entries that your fish shell adds. Two
builds failed until I added them by hand:
- `/usr/bin/vendor_perl`: the Makefile stops with "Install po4a".
- `~/cctools/bin`: CMake cannot find `aarch64-apple-darwin-clang`.

I also added `~/.cargo/bin`, which your fish shell has too. The runner (`x11/tools/nightly-updates/`)
should export these, or every nightly build will fail the same way.

## Tests on the iPad
The iPad (100.94.183.71) had no WebKitGTK installed and nothing that depends on it. For the
baseline I installed `epiphany` from the LAN repo, which brought in 2.54.0+ios6 and 10 other
packages. I then upgraded to 2.54.4+ios1 and reran the same tests:

| Test | 2.54.0+ios6 | 2.54.4+ios1 |
|---|---|---|
| `jsc` shell script: recursion, JSON with UTF-8, regex, sorting 200k items, Map, private fields, BigInt, typed arrays, promises (run twice) | correct, 108-109 ms | identical output, 108-111 ms |
| Epiphany (`--private-instance`) on the `iosc` desktop, Wikipedia "WebKit" over HTTPS, `grim` screenshot | page rendered: text, fonts, images, infobox, HTTPS lock | same rendering |
| Helpers exit within 15 s of closing the browser (patch 0042) | yes | yes |
| New crash reports for WebKit, Epiphany or jsc | none | none |

Result: no regression.

Not tested: Geary (not installed), WebGL, scrolling, typing into forms, and long sessions.

Cleanup: I stopped the `iosc` desktop I had started. I removed the 11 packages I had installed,
including the new WebKit, so the iPad is as it was before. I deleted the test files and
screenshots on both sides.

### Retest 2026-12-15
Same iPad (192.168.1.8), same procedure. I installed `epiphany` pinned to WebKit 2.54.0+ios6
(the same 11 packages as before, nothing upgraded), then upgraded only the two WebKit libraries
to 2.54.4+ios1. The debs are the ones built on 2026-12-14, unchanged since.

| Test | 2.54.0+ios6 | 2.54.4+ios1 |
|---|---|---|
| `jsc` script (same as above), run twice | correct, 115-116 ms | identical output, 115 ms |
| Epiphany `--private-instance` on a fresh `iosc` desktop, Wikipedia "WebKit", `grim` | rendered: text, images, infobox, HTTPS lock | identical rendering |
| WebKit helpers gone 15 s after closing Epiphany | yes | yes |
| New crash reports (WebKit, Epiphany, jsc, iosc) | none | none |

Result: no regression, the same as on 2026-12-14.

One mistake on my side: my first launch went through `xios-session app epiphany <args>`, which
drops the arguments (the command must be one quoted string). That started Epiphany with your
normal profile, which restored your saved tabs. I closed it with SIGTERM after about a
minute and deleted the screenshot on both sides. Your profile is otherwise untouched.

Cleanup: I stopped the `iosc` desktop I had started (which also closed the Xios app) and
removed the 11 packages. The installed package list matches the one from before the test. I
deleted the test files and screenshots.

## For the owner
1. **Commit.** The changes are in `recipes/webkitgtk.mk`, `ports/webkitgtk/patches/` (0031
   removed, 0032 and `series` edited) and `build_info/libwebkit2gtk-4.1-0.changelog`. The first
   two are untracked: they belong to your pending rename of webkitgtk-modern to webkitgtk (the
   2.44 files are staged as deleted). The changelog was already modified. I committed nothing.
   They can go in with your rename commit, or after it. Then change this report's status
   line to `Status: committed`, so a later run does not retest it.
   Note: tonight's queue also has `webkitgtk 2.54.4 -> 2.54.5`. That update starts from this
   uncommitted 2.54.4 bump, so the two will end up in the same uncommitted tree.
2. **Runner PATH.** Add `/usr/bin/vendor_perl` and `~/cctools/bin` (and `~/.cargo/bin`) to the
   nightly runner's environment. The rest of tonight's list will hit the same two errors.
3. Should WebKit stay installed on the iPad? I removed it to put things back the way they were.
   `apt-get install epiphany` brings in 2.54.4+ios1 now.
