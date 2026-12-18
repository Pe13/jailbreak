# zstd 1.5.5 -> 1.6.0

Status: committed
Date: 2026-12-18  Commit: the commit "zstd 1.6.0" on xios-work

## Why
- CVE-2026-124851 (Low, CVSS 3.7, CISA-ADP): in 1.5.1-1.5.7, crafted compressed data makes the
  decompressor return an internal 64 KiB buffer (uninitialised memory or earlier literals).
  https://www.facebook.com/security/advisories/cve-2026-124851
- Many memory-safety fixes in the 1.6.0 notes (out-of-bounds reads/writes with
  `ZSTD_c_stableInBuffer`, `ZSTD_c_targetCBlockSize`, `refMultipleDDicts`, use-after-free in
  multithreaded compression and prefix reset, legacy decoder reads).
  https://github.com/facebook/zstd/releases/tag/v1.6.0 and the CHANGELOG on `dev`.
- Documented changes, not regressions: `ZSTD_copyCCtx` and `ZSTD_copyDCtx` removed; `refMultipleDDicts`
  needs an exact dictionary id; benchmark mode is single-threaded by default; `-B`/`--blocksize`
  renamed `--jobsize`/`--split` (old names still accepted); `ZSTD_LEGACY_SUPPORT` now defaults to 0
  upstream (our recipe sets it explicitly, so legacy v0.5-v0.7 decoding stays).
- The tarball's sha256 matches upstream's `.sha256`. The PGP signature is by upstream's
  signing key 4EF4AC63455FC9F4545D9B7DEF8FE99528B52FFD (not in this host's keyring; the recipe's
  `PGP_VERIFY` fetches the key and it passed during the build).

## What changed here
- `recipes/zstd.mk`: version 1.6.0; `zstd` now builds after `lz4 xz zlib` and enables
  `ZSTD_ZLIB_SUPPORT`, `ZSTD_LZMA_SUPPORT` and `ZSTD_LZ4_SUPPORT`. The old CLI read and wrote only
  .zst even though its control already depended on liblz4 and liblzma; now it also handles
  gzip, xz/lzma and lz4 files.
- `build_info/zstd.control` (new copy of Procursus's, in jailbreak so it syncs): added `libz1`,
  since the CLI now links `@rpath/libz.1.dylib`. Changelogs `zstd.changelog` and `libzstd1.changelog`.
- Debs: `zstd`, `libzstd1`, `libzstd-dev` 1.6.0+ios1. Soname unchanged (`libzstd.1.dylib`).
  No patches (the recipe had none). New 1.6.0 option work is automatic (`--patch-apply`, size suffixes).
- Dependents: soname and install name unchanged, so none needs a rebuild. I checked the
  symbol diff (only `ZSTD_copyCCtx`/`ZSTD_copyDCtx` and some internal, non-API symbols disappeared)
  and scanned all 932 newest debs in `build_dist`: nothing imports the two removed functions, and
  nothing links `libzstd.a` statically. Only Firefox's `libxul.dylib` carries its own zstd (vendored, not ours).
- No feature lost; ZSTD_BUILD_DEPRECATED was off before and still is.

## Tests on the iPad
Baseline on 1.5.5, then the same script on 1.6.0 (`apt-get install` from the LAN repo, 192.168.1.8):
round trip, `-19 --long`, `--ultra -22`, `zstdmt -T4`, `-t`/`-lv`, dictionary training and use,
`--patch-from`, `-b` benchmark, `zstdgrep`, `dpkg-deb -Zzstd` build and extract, dpkg reading
existing debs, `apt-cache`/`apt-get update`, `rsync --zc=zstd`, curl fetching an HTTPS page
with `Content-Encoding: zstd`, `man` reading `.zst` man pages, Python 3.14 `compression.zstd`,
clang compile and `-gz=zstd`. All passed before and after, with the same results. New after the
update: zstd reads and writes gzip, xz and lz4 files (failed before, as expected).
Not tested: `tar --zstd` / `tar -I zstd`: it fails the same way before and after
(`tar (child): ... Cannot exec`), a tar problem unrelated to this update; `zstdless` (its `less` waits for a terminal over ssh);
bsdtar, Sileo, the desktop apps, swift. Temporary test files were removed; nothing else was installed.

## For the owner
- `tar --zstd` cannot start zstd on the iPad (before and after). Worth a look at the tar package.
- The new gzip/xz/lz4 support was my call from "new features are wanted"; it adds a `libz1` dependency.
