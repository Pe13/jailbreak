# firefox 162.0 -> 162.0.1

Status: committed
Date: 2026-12-16  Commit: see `git log -- x11/docs/update-reports/firefox-162.0.1.md`

## Why
Security: **MFSA 2026-142** (15 Dec 2026, impact high),
https://www.mozilla.org/en-US/security/advisories/mfsa2026-142/. One fix:
**CVE-2026-151049**, an invalid pointer in the layout of generated content, lists and
counters. In the source, a debug-only check in `nsIFrame.cpp` now also runs in release builds:
a page that changes generated text can no longer make Firefox treat another kind of node as
text.

Release notes: https://www.firefox.com/en-US/firefox/162.0.1/releasenotes/. Documented changes:
- The screen sharing prompt no longer lists every open tab.
- Fixes for Windows (freeze after start), Linux (MitID security keys) and macOS (Now Playing
  times).
- Known problem upstream: the Grammarly extension 8.941.0 with very many open tabs can use a
  lot of memory at startup, then freeze or crash.

Not in the release notes, seen in the list of changed source files: the AI window (not read),
when the address bar offers recent searches, and the startup cache (not read).

## What changed here
- `recipes/firefox.mk`: version 162.0.1, revision `+ios1`. `build_info/firefox.changelog`: new
  entry. The tarball matches Mozilla's `SHA256SUMS` (`7fd0dd43...c76f`).
- Patches: all 20 apply unchanged, with no fuzz. Upstream changed none of the files they touch.
- Deb: `firefox_162.0.1+ios1_iphoneos-arm64.deb` (100.9 MB), from a clean
  `make rebuild-firefox-package`. It has the same file list, linked libraries, rpaths and
  entitlements as 162.0+ios2.
- Dependents: none, in our controls or on the iPad. No features lost.

## Tests on the iPad
I started an `iosc` desktop and ran Firefox as `mobile` with fresh profiles, the same scripts
before and after.

| Test | 162.0+ios2 | 162.0.1+ios1 |
|---|---|---|
| Headless test page: JS, wasm, WebGL2, SHA-256 | all correct; WebGL2 on "ANGLE Metal Renderer: Apple M1" | same; only the printed run time differs |
| Headless Wikipedia over HTTPS | page rendered | pixel-identical |
| Headless page with counters, nested and reversed lists, markers, quotes | correct | pixel-identical |
| Headless page that changes generated text 400 times (the code the fix touches) | correct | pixel-identical |
| Windowed test page, then Wikipedia | 9 processes each, 0 left after quit | same |
| uniffi / SearchService errors in the logs | 0 | 0 |
| New crash reports | none | none |

One headless run of the new version logged "Error fetching region" (a network error). It did
not come back in 5 more runs, so I take it as a one-off.

Not tested: drawing in a window. The iPad's screen was off, so the window stayed black before
and after, as on earlier nights. That also leaves out video, audio, typing, screen sharing, and
the KDE and GNOME sessions. I did not try to trigger the vulnerability itself.

Cleanup: 162.0.1+ios1 stays installed. Test files, profiles and screenshots are deleted, and the
desktop I started is stopped (none was running before).

## For the owner
Nothing. To go back: `apt-get install firefox=162.0+ios2`.
