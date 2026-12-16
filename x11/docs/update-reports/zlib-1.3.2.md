# zlib 1.3.1 -> 1.3.2

Status: committed
Date: 2026-12-16  Commit: see `git log -- x11/linux-build/recipes/zlib.mk`

## Why
Security fixes in 1.3.2 (17 Feb 2026, [ChangeLog](https://github.com/madler/zlib/blob/v1.3.2/ChangeLog)):
- CVE-2026-27171: `crc32_combine` / `crc32_combine_gen` looped forever on negative lengths (denial of service, moderate). [NVD](https://nvd.nist.gov/vuln/detail/cve-2026-27171)
- CVE-2026-22184: buffer overflow in the `untgz` tool of `contrib` (rated critical by NVD). 1.3.2 removes `untgz`. We never built it. [Debian tracker](https://security-tracker.debian.org/tracker/CVE-2026-22184)
- Hardening from the 7ASecurity audit: NULL input checks, `inflateCopy` / `deflateCopy` copy only the initialised state, inflate state is zeroed on allocation, `deflateBound` more conservative.

Documented behaviour changes: `ZLIB_INSECURE` gates the insecure functions; new CMake build; new `_z` API (`compress_z`, `uncompress_z`, `compressBound_z`, `deflateBound_z`) and `deflateUsed`.

## What changed here
- `recipes/zlib.mk`: version 1.3.2; the CMake option `ZLIB_BUILD_EXAMPLES` is now `ZLIB_BUILD_TESTING` (the default turns on `infcover`, which needs a coverage runtime we do not have); `zlib.pc` is now installed directly in `lib/pkgconfig`, so the copy from `share/pkgconfig` is gone.
- `build_info/libz1.control`, `zlib-dev.control`: description says 1.3.2. New `build_info/libz1.changelog`.
- Debs: `libz1_1.3.2+ios1`, `zlib-dev_1.3.2+ios1`. Same file lists as 1.3.1 (apart from the changelog), same soname `libz.1.dylib`, same dependencies. No feature lost: only test programs, never shipped, are off.
- The new library exports fewer internal symbols (`zcalloc`, `zcfree`, `inflate_fast`, `inflate_table`, `_tr_*`, `gz_error`, ...: not in `zlib.h`) and more public ones (`deflateUsed`, `*_z`).
- Dependents: 82 packages link libz. None needs a rebuild. Checked: soname unchanged; `nm -u` over every Mach-O of those 82 debs shows none imports a dropped symbol; no deb in `build_dist` embeds a static zlib 1.3.1 (string search); no control pins `libz1 (= ...)`. Nothing was rebuilt.

## Tests on the iPad
Installed over `libz1 1.3.1+ios1` from the LAN repo (`apt-get install -s` first: only libz1 changed, nothing removed). Same tests before and after, same results:
- ctypes against `libz.1.dylib`: compress2 levels 0/1/6/9 round trip, interop with the system zlib, crc32/adler32 match, `crc32_combine` correct (1.3.1 reported `1.3.1`, now `1.3.2`).
- gzip -9 / zip / unzip round trip of 4 MB, checksums identical.
- curl 8.24.0: HTTPS gzip page (200, HTTP/2) and nghttp2.org (200, HTTP/2); `curl -V` now prints `zlib/1.3.2`.
- After install only: poppler `pdftoppm` and `pdftotext` on a Flate-compressed PDF (rendered, text found); git init/commit/gc/fsck; `cmake -E tar` gz round trip; `ssh -C` into the iPad (a new sshd connection loads the new libz).
- Not tested: desktop apps (Qt, Firefox, KDE) in a running session; they use the same soname and no dropped symbols. The device's `tar czf` cannot find `gzip` (unrelated to libz, a PATH quirk of `tar`).
- Test files removed from the iPad.

## For the owner
Nothing. The old `1.3.1+ios1` debs stay in `build_dist/.../zlib/` for rollback.
