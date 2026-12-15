# firefox 161.0 -> 162.0

Status: committed
Date: 2026-12-14, retested 2026-12-15  Commit: none

**Update 2026-12-15:** committed with the rest of the port, at the owner's request. The owner used 162.0+ios2 on the iPad and reports it working. The text below is from before that.

**Read this first:** the device tests ran and passed twice (2026-12-14, and again in the
2026-12-15 retest), and 162.0+ios2 is installed on the iPad.
I did not commit, because every file I changed is part of your untracked Firefox port
(`recipes/firefox.mk`, `build_info/firefox.changelog`, `ports/firefox/`). This is the same
situation as tonight's webkitgtk report, and I chose the same status for the same reason:
the bump is built and left uncommitted. Running it again will not help, because the next
run hits the same block. The 2026-12-15 retest proved it: same results, same block. Please
take this report out of the retest queue, or commit the port (see "For the owner").

## Why
Security fixes: **MFSA 2026-136**,
https://www.mozilla.org/en-US/security/advisories/mfsa2026-136/ (8 Dec 2026, impact high).
It lists 114 CVEs, CVE-2026-147025 to CVE-2026-147138: 61 high, 33 moderate, 20 low. Among
the high ones are sandbox escapes in IPC, IndexedDB, WebRender, XPCOM, Places and the network
cache. The rest are mostly use-after-free bugs in layout, SVG, CSS, the JS GC and JIT, and
WebGL. The full list is on the advisory page.
We shipped 161.0 and skipped 161.0.1 (MFSA 2026-139,
https://www.mozilla.org/en-US/security/advisories/mfsa2026-139/, CVE-2026-147141, Toolkit
information disclosure). 162 came out after it. I assume it carries that fix, but the
advisory page does not say so.

Release notes: https://www.firefox.com/en-US/firefox/162.0/releasenotes/. Documented
behaviour changes:
- "Copy clean link" strips tracking parameters. It has no default shortcut.
- New option `--start-maximized`.
- Import from Arc.
- Web platform: Fetch request bodies can be streamed; push notifications can be declared
  without a service worker; a page can have several import maps; new `background-clip:
  border-area`; mouse back/forward buttons fire events; regex `\A`, `\z` and `\Z`.
- No new build requirements are listed. None turned up in the build either.

## What changed here
- `recipes/firefox.mk`: `FIREFOX_VERSION` 162.0, `DEB_FIREFOX_V` `+ios2` (see below). The
  recipe pins no checksum. The tarball matches Mozilla's `SHA256SUMS`
  (`a153aa09...d635`).
- Rebased patches. What each one does is unchanged:
  - **0016** (VideoToolbox IOSurfaces): 162 sizes the texture handles by `kMaxPlanes` and
    added a `MOZ_RELEASE_ASSERT` on the plane count. Two hunks were redone for that. Our
    per-IOSurface texture cache now has the same assert, with `<iterator>` for `std::size`.
    One other hunk only had its context refreshed.
  - **0017** (variable system fonts): 162 passes fontconfig's named-instance index to
    HarfBuzz. On iOS our shared-mapping path now masks the index and calls
    `hb_face_set_index`. Upstream does the same for older HarfBuzz, and it is right for
    every version.
  - **0002**: context only (`gfx/thebes/moz.build`, which applied with fuzz 2).
  - The whole series now applies to pristine 162 sources with no fuzz.
- New **0019**: `widget/gtk/BufferSurface.cpp` includes `WidgetUtilsGtk.h`. 162's new
  `SupportsDirectComposition` calls `GdkIsWaylandDisplay` without that include. Linux gets
  the declaration by luck from the unified build. Without the include our build stopped at
  minute 60.
- New **0020**: builds the uniffi desktop components on GTK/iOS. 162 stopped building the
  app-services components (search, suggest, logins, autofill, tabs, ...) on Android and iOS,
  but each side of the code checks a different condition:
  - the JS side checks the toolkit, so GTK still loads them;
  - the C++ scaffolding checks `XP_IOS`;
  - the Rust side checks `target_os = "ios"`.

  On the iPad, `+ios1` logged "UniFFIScaffolding.callSync: Unknown function id" and
  "SearchService failed while it was initializing", which means address-bar search was
  broken. 0020 changes the C++ check (the generated file and its generator) to
  `MOZ_WIDGET_UIKIT`, and the Rust/Cargo check to `ios` without our `xios_gtk` cfg (the
  mechanism patch 0006 already uses). With it, the components are built as on 161.
- `build_info/firefox.changelog`: entries for `+ios1` and `+ios2`.
- Deb: `firefox_162.0+ios2_iphoneos-arm64.deb` (100.9 MB; 161.0+ios11 was 100.1 MB). It has
  the same file list, linked libraries, rpaths and entitlements as 161.0+ios11. The final
  deb came from a clean `make rebuild-firefox-package` with all 20 patches, about 75 min,
  then a repack for `+ios2`.
- I deleted my own broken `firefox_162.0+ios1` deb from `build_dist`. `161.0+ios11` is still
  there for rollback.
- Full diff: `firefox-162.0.diff` next to this report.
- I added `/usr/bin/vendor_perl`, `~/cctools/bin` and `~/.cargo/bin` to PATH for the build,
  as the webkitgtk run had to.

## Tests on the iPad
iPad on the LAN (192.168.1.8). Firefox has no reverse dependencies there. I started an
`iosc` desktop and ran Firefox as `mobile` with fresh profiles. The iPad screen was off,
so iosc had no display clock and windowed Firefox did not paint (black content in `grim`,
for 161 and 162 alike). The windowed tests therefore check the page title, the process
count and a clean exit. Rendering is checked through `--headless --screenshot`.

| Test | 161.0+ios11 | 162.0+ios1 | 162.0+ios2 |
|---|---|---|---|
| Headless render of a local test page: JS (fib, a 200k-item sort, JSON with UTF-8, regex, BigInt, Map), wasm, WebGL2 renderer, `crypto.subtle` SHA-256 | all correct; WebGL2 "ANGLE Metal Renderer: Apple M1" | identical output | identical output |
| Headless render of Wikipedia "Firefox" over HTTPS | full page | pixel-identical | full page; 0.13% of pixels differ where Wikipedia's own scripts got further (Appearance panel, contents expanders) |
| Windowed (Wayland, iosc): test page, then Wikipedia | title shows the page loaded; 9 processes; 0 left after quit | same | same |
| uniffi / SearchService errors in the logs | none | **27 per run** | none |
| New crash reports | none | none | none |

**Retest 2026-12-15** (iPad over Tailscale, 100.94.183.71; `162.0+ios2` still installed;
no session running, so I started an `iosc` desktop and stopped it afterwards). I ran the
same scripts as on 2026-12-14:
- Headless test page: same output as before (fib, sort, JSON, regex, BigInt, Map, wasm 42,
  WebGL2 "ANGLE Metal Renderer: Apple M1", SHA-256 `f1b882b121e6`). Wikipedia over HTTPS
  renders the full page.
- Windowed test page and Wikipedia: 9 processes each, 0 left after quit.
- uniffi / SearchService errors: 0 in all four logs. No new crash reports (the newest
  Firefox ones are from 2026-12-03). The other log lines match 2026-12-14.
- The screen was off again, so the same things are still untested (listed below).

Result: no regression with `+ios2`. The other differences in the logs are pointer values and
Wikipedia's own script warnings.

Not tested: on-screen drawing (the screen was off), GPU WebRender with frames, video and
VideoToolbox (patches 0015/0016), audio, typing, real search queries from the address bar
(only that the search service now starts without errors), KDE and GNOME sessions, and long
sessions.

Cleanup (both nights): `firefox 162.0+ios2` stays installed. I deleted the test page, profiles and
screenshots on both sides, and stopped the `iosc` desktop I had started (no session was
running before).

## For the owner
1. **Commit.** The changes are in `x11/linux-build/recipes/firefox.mk`,
   `x11/linux-build/build_info/firefox.changelog` and `x11/ports/firefox/patches/` (0002,
   0016 and 0017 edited, 0019 and 0020 new, `series`). All of them are untracked, part of
   your uncommitted Firefox port, so I committed nothing. Commit them with the port, then
   change this report's status to `Status: committed`.
2. **Patch 0020 is a real behaviour fix**, not just a rebase. Without it, 162 on the iPad
   has no working search, suggest, logins or autofill backend. It is worth a look on screen
   with the keyboard: type a search in the address bar.
3. `x11/docs/handoff/firefox.md` still says 161.0, and its patch table lacks 0019 and 0020.
   I left it alone, as these instructions ask.
