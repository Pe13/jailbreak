# woff2 1.0.2 -> 1.0.3

Status: committed
Date: 2026-12-16  Commit: c2bf48e (woff2), 365dee6 (ladybird)

## Why
Hardening release, no CVE id assigned (checked the GitHub tags and commit log, https://github.com/google/woff2/compare/v1.0.2...v1.0.3):
- Buffer bounds checks no longer wrap around on 32-bit `size_t`; `set_offset()` rejects offsets past the end (TTC collection offsets). Not reachable on arm64, where `size_t` is 64-bit.
- `endPtsOfContours` must be monotonic, with an overflow check on the `+1` (upstream issue #191). This is the one that matters for hostile fonts.
- Documented behaviour changes: default maximum output size 30 MB -> 128 MB (`kDefaultMaxSize`); `<stdint.h>` included in `output.h`; CMake 4 builds; overlap-simple-glyph bitmap kept in encoder/decoder; brotli submodule moved to 1.2.1.
- Upstream sets SOVERSION to the full version, so the dylib names changed (`libwoff2*.1.0.2.dylib` -> `.1.0.3.dylib`).

## What changed here
- `recipes/woff2.mk`: 1.0.3, `+ios1`; `build_info/libwoff2-1.changelog` entry. Debs: `libwoff2-1`, `libwoff2-dev`, `woff2` 1.0.3+ios1. Dylibs checked with otool: install names `@rpath/libwoff2*.1.0.3.dylib`, LC_RPATH `/var/jb/usr/lib`. No patches needed (the recipe has none).
- **Dependent rebuilt: ladybird** (the only package that links woff2; found with `scan-deb-links.py`, its seven helpers and `Ladybird.real` linked `libwoff2dec.1.0.2.dylib`). Bumped to `+ios9`, `Depends: libwoff2-1 (>= 1.0.3)`, changelog entry. Built with `make ladybird-package` after removing only the `.build_complete` marker, so ninja relinked incrementally in the existing tree (no full `rebuild-`). That build also picked up whatever changed in `build_base` since 2026-12-01 (harfbuzz 14.6.0, sqlite3 3.55.0 and others). The file list of the deb is identical to `+ios8`.
- webkitgtk builds with `-DUSE_WOFF2=OFF`, so it is unaffected. Nothing else links or depends on woff2.
- Features: none lost, none gained. Pre-existing, not changed: the `woff2` deb has no programs, because upstream's CMake installs `woff2_compress`/`woff2_decompress`/`woff2_info` only for static builds.

## Tests on the iPad
Neither woff2 nor ladybird was installed before, so the baseline is 1.0.2 installed for the test.
- Small C++ program (built with the cross toolchain against the libraries) that compresses `SourceCodePro-Regular.ttf` (210312 bytes), decodes it again, then feeds a truncated and a corrupted file. 1.0.2: 73816 bytes, decodes to 210288, truncated rejected, corrupted no crash, max size 31457280. 1.0.3: identical numbers, max size 134217728 (documented change). The decode is not byte-identical to the input in either version (WOFF2 normalises the font).
- The binary linked against 1.0.2 fails on the 1.0.3 install with `Library not loaded: libwoff2enc.1.0.2.dylib`, which confirms the dependent has to be rebuilt.
- ladybird 0.1.0~git20261125.492ad9f1+ios9 installed from the LAN repo (apt pulled libmimalloc, libsdl3-0, libsimdutf; nothing removed): every helper starts and prints its usage; `Ladybird.real --headless=screenshot` rendered a page whose `@font-face` loads a WOFF2 file, and the screenshot shows the WOFF2 font (Source Code Pro) against the serif fallback.
- Not tested: ladybird on the previous woff2 (it was not installed, no baseline), a ladybird session inside a running desktop, a fuzzed font for the `endPtsOfContours` check.
- Afterwards ladybird, woff2, libwoff2-1, libmimalloc, libsimdutf and libsdl3-0 were removed again and the test files deleted. The 1.0.2 debs are still in `build_dist`.

## For the owner
Nothing. The commits touch only the five files above; the worktree's other changes were left alone.
