# IMPORTANT: poppler 25.11.0 -> 26.12.0

Status: retry
Date: 2026-12-16  Commit: none

**Not taken, and a severe fix is held back.** poppler 26.12.0 needs cairo 1.18 and glib 2.80; we ship cairo 1.16.0 and glib 2.78.0. Both would be a new series, which the nightly updater may not do, so I stopped before building. It waits for your decision below, not for an upstream. No recipe was changed, nothing was built, and the iPad still has 25.11.0.

## Why
Release notes: https://gitlab.freedesktop.org/poppler/poppler/-/blob/poppler-26.12.0/NEWS (I read the copy in the tarball). Nearly every release from 25.12 on also lists "Fix crashes in malformed documents".

| CVE | What | Severity (CVE record) | Fixed in |
|---|---|---|---|
| [CVE-2026-10118](https://security-tracker.debian.org/tracker/CVE-2026-10118) | out-of-bounds heap write from a crafted PDF, possible code execution (Splash renderer, `tilingPatternFill`) | **high** (CVSS 3.1 vector with C:H/I:H/A:H) | 26.06 |
| [CVE-2026-107705](https://security-tracker.debian.org/tracker/CVE-2026-107705) | stack overflow with a password over 127 bytes on an encrypted PDF (0.42 to 26.10) | availability impact high | 26.11 |
| CVE-2026-102621 | integer overflow, `SplashClip::clipToPath` | low impact | 26.09 |
| CVE-2026-102620 | integer overflow, `FoFiTrueType::cvtSfnts` (reported for 26.06 to 26.08) | low impact | after 26.08 |
| CVE-2026-93312, -93313, -93314 | JBIG2 null pointer, JBIG2 overflow, TrueType overflow (reported for 26.07) | low impact | 26.08 (-93313: patch dated 2026-08-07, release not checked) |

- **We have the bug behind CVE-2026-10118:** the unchecked multiplication is in our 25.11.0 source. I did not run an exploit. Splash is what `pdftoppm` (Luciole's PDF thumbnails) uses; Papers draws through cairo instead. I did not check which renderer Okular and kf6-filemetadata use.
- I did not check whether 25.11.0 has the bugs reported only for later versions.
- 26.12.0 may not fix CVE-2026-93311 and CVE-2026-93653: I found no fix recorded for either.

### What blocks it
- 26.05.0 raised the minimums (cairo 1.16 -> 1.18, glib 2.72 -> 2.80) and removed all 11 fallbacks for older cairo. The code now calls functions our cairo doesn't have: `cairo_user_font_face_set_render_color_glyph_func`, `cairo_user_scaled_font_get_foreground_marker`, `CAIRO_TAG_CONTENT`.
- For glib it looks like only the version check: a name search found no glib function that our 2.78 headers lack. Not compiled.
- **No upstream release has the severe fix and still supports cairo 1.16:** 26.04 is the last one for cairo 1.16, and the fix came in 26.06.
- Not obstacles: freetype, fontconfig, harfbuzz and brotli are new enough. C++23 would probably need the private libc++ headers (strategy 8.26); not tried.

## What changed here
Nothing. For whoever does the update:
- The core library goes from `libpoppler.154` to `libpoppler.167`, so `libpoppler154` becomes `libpoppler167`. The glib (8) and Qt 6 (3) library versions stay.
- Rebuild: **okular** and **kf6-filemetadata**, which link `libpoppler.154` directly. `okular.mk`, `okular.control` and `kfilemetadata.mk` hold your uncommitted work.
- Control change only: **xios-kde** (names `libpoppler154`), besides poppler's own controls.
- Probably no rebuild: **papers** and **zathura-pdf-poppler** (they link only `libpoppler-glib.8`).
- Options: `ENABLE_LIBOPENJPEG` is now on/off, and `ENABLE_DCTDECODER` became `ENABLE_LIBJPEG`. New and possible here: font subsetting (harfbuzz) and brotli streams.

## Tests on the iPad
None: there was no new version to install. I only listed the installed packages. Installed users of poppler: papers, kf6-filemetadata (needed by dolphin), and poppler-utils (used by luciole). Okular is not installed.

## For the owner
**Answered (owner, 2026-12-16): option 2.** Move cairo and glib up and take 26.12.0.

The options were:

1. **Recommended now: backport it to 25.11.0** as a port patch (`25.11.0+ios3`). The [upstream commit](https://gitlab.freedesktop.org/poppler/poppler/-/commit/8352264766652b98336e92359a70b3161a9ab97a) changes 5 lines. In a dry run both code hunks fit our source; only the copyright-line hunk failed. The library name stays, so no dependent needs a rebuild. Not compiled. Of the smaller fixes, -93312 and -93313 also fit in a dry run; -93314, -102621 and -102620 need adapting; I did not fetch the patch for -107705.
2. **Later: move cairo to 1.18 and glib to 2.80 or newer,** then take the current poppler. This is the lasting fix, but a large job: in the LAN repo 35 packages depend directly on `libcairo2` and 136 on `libglib2.0-0`.
3. **Not recommended: put the 11 cairo fallbacks back** in a patch on 26.12.0. It avoids option 2, but we would maintain code upstream has dropped, at every monthly release.

Until then, avoid opening PDFs you don't trust, and folders containing them in Luciole (it makes thumbnails with `pdftoppm`).
