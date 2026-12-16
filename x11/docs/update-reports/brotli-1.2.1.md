# brotli 1.1.0 -> 1.2.1

Status: committed
Date: 2026-12-16  Commit: "brotli 1.2.1: security update from 1.1.0" (see git log)

## Why
- CVE-2026-111497: out-of-bounds write that permits remote code execution. Fixed in 1.2.1, 1.1.1 and 1.0.10 (all released 2026-10-21). Upstream rates it as the only SECURITY entry of the release; [release notes](https://github.com/google/brotli/releases/tag/v1.2.1), [CHANGELOG](https://github.com/google/brotli/blob/v1.2.1/CHANGELOG.md).
- 1.2.0 (2025-10-27, [notes](https://github.com/google/brotli/releases/tag/v1.2.0)) is part of this jump. Documented changes: static initialisation of the tables, "small" static table model, faster encoding, CLI `brcat` alias and decoding of concatenated streams, man pages installed by the build, Python `output_buffer_limit`. Output sizes differ slightly from 1.1.0 (encoder changes); that is expected.

## What changed here
- `recipes/brotli.mk`: `BROTLI_VERSION` 1.1.0 -> 1.2.1. Nothing else needed; no patches.
- New `build_info/brotli.changelog` and `build_info/libbrotli1.changelog`.
- Debs: `brotli`, `libbrotli1`, `libbrotli-dev` at `1.2.1+ios1`. File lists identical to 1.1.0 except the changelogs and the dylib file names (`libbrotli*.1.2.1.dylib`).
- Install names and compatibility version unchanged (`@rpath/libbrotli*.1.dylib`, compat 1.0.0). The exported symbols are exactly the same as in 1.1.0 (checked with `nm`: none removed, none added). No feature lost.
- Dependents: found by scanning the newest deb of every package in `build_dist` (strings and `otool -L`, `nm` for embedded copies). Linking brotli dynamically: curl/libcurl4, libfreetype6, libgnutls30 and gnutls-bin, libjxl0.13, libsoup-3.0-0, libexiv2-28, libwoff2-1, ladybird. None embeds a static copy. All use sonames that did not change, symbols that still exist, and `Depends: libbrotli1` without a version pin. **None needed a rebuild; nothing was rebuilt.** Qt only ships `FindWrapBrotli.cmake`; no Qt library links brotli.
- Old 1.1.0 debs stay in `build_dist/.../brotli/` for rollback.

## Tests on the iPad
Reached over Tailscale (100.94.183.71). `libbrotli1` and `libbrotli-dev` were installed (1.1.0); `brotli` (the CLI) was not. Baseline taken on 1.1.0 with the old CLI extracted into a scratch dir, then `apt-get install -s` (only the two libs upgraded, nothing removed), install, same tests again:
- `curl -V`: `brotli/1.1.0` -> `brotli/1.2.1`.
- curl to https://www.cloudflare.com/ with `Accept-Encoding: br`: HTTP/2 200, `content-encoding: br`; `--compressed` fetch decoded OK (HTTP/2 200). Same before and after.
- CLI round trip of a 2.7 MB file at quality 0, 5, 9, 11: sha256 identical after decompress, before and after.
- libbrotlienc/libbrotlidec through ctypes at quality 1, 6, 11: round trip matches; random garbage is rejected cleanly (returns error).
- libfreetype, libjxl, libexiv2 and libgnutls still load against the new libs. Not tested: they were only loaded, not exercised (no program installed uses them with brotli data); gnutls-bin, woff2 and ladybird are not installed. `dlopen` of libsoup-3.0 alone fails with a missing `SLJIT_UPDATE_WX_FLAGS` (a PCRE symbol, flat namespace without glib loaded), unrelated to brotli; I did not run a baseline for that one.
- Not available: the CLI is not given a `brcat` link by our packaging (upstream's `brcat` is an argv[0] alias); 1.1.0 had none either.
- Afterwards: `brotli` CLI removed again, test files and the old CLI copy deleted. `libbrotli1` and `libbrotli-dev` stay at 1.2.1+ios1.

## For the owner
Nothing. Optional: add a `brcat` symlink to the `brotli` package if you want the new alias.
