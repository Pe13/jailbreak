# harfbuzz 14.5.1 -> 14.6.0

Status: committed
Date: 2026-12-16  Commit: 7e300d5

## Why
Release notes: https://github.com/harfbuzz/harfbuzz/releases/tag/14.6.0. No CVE or advisory is listed.
It is a bug-fix release: shaping failures from out-of-range glyph IDs (regression from 11.4.0), various
fixes for malformed fonts, subsetting fixes, FeatureVariations 1.1 support, `DMAP` table support, `VARC`
format update, experimental-library fixes (raster, HarfRust). Documented behaviour changes: the new
`VARC` variation-store format is incompatible with the previous one (experimental, not a regression);
beyond-64k support stays disabled by default.

## What changed here
- `recipes/harfbuzz.mk`: version 14.6.0, deb `14.6.0+ios1`. New `build_info/libharfbuzz0b.changelog`
  (none existed before).
- No patch applied: the recipe never called `DO_PATCH`. The worktree shows `ports/harfbuzz/patches/` deleted
  by someone else; I left it alone.
- Six debs built (libharfbuzz0b, -icu0, -subset0, -gobject0, -bin, -dev), all `14.6.0+ios1`.
- Compared with 14.5.1+ios2: same file list in every deb, identical exported symbols in all four
  dylibs, same install name `@rpath/libharfbuzz.0.dylib`. All backends (freetype, ICU, glib,
  gobject, graphite2, CoreText) still on; no feature lost, none gained.
- Dependents (qt6-base, gtk3/4, pango, librsvg, fcft/foot, sfml, niri, iosc-shell, firefox, ladybird...): none rebuilt.
  Soname and symbols are unchanged, nothing links it statically, and no control pins a version.
  I did not run `scan-deb-links.py`; the conclusion rests on the symbol and install-name comparison.

## Tests on the iPad
Before (14.5.1+ios2) and after (14.6.0+ios1), same commands:
- `hb-shape` default, `--shapers=coretext`, `--shapers=ot,graphite2`, JSON output; `hb-subset --text=Hello`;
  `hb-info`; `--list-shapers` (graphite2, ot, coretext, fallback): output identical (only a file timestamp differs).
- `foot --version`, `footclient --version`, `gnome-text-editor --version` (load libharfbuzz) run fine.
- GTK4 `gnome-text-editor` in the iosc session showing Latin, accented and Devanagari text, `grim`
  screenshot: same rendering before and after, no errors in its log.
- Not tested: Qt apps, WebKit/Firefox, ICU shaper, gobject library by itself, Arabic/Hebrew (the monospace font
  has no such glyphs; looked the same before and after).
- Cleanup: libharfbuzz-bin and -subset0 (installed only for the test) removed; test files and screenshots deleted;
  the iosc session I started was stopped. Installed now: libharfbuzz0b and libharfbuzz-gobject0 14.6.0+ios1.

## For the owner
Nothing. Old 14.5.1+ios2 debs remain in `build_dist` for rollback.
