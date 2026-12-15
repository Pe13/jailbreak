# curl 8.22.0 -> 8.24.0

Status: retry
Date: 2026-12-14  Commit: none

**Update 2026-12-15:** `po4a` is installed (`/usr/bin/vendor_perl`); the nightly PATH lacked it and is fixed, so this update is queued again.


## Why
8.23.0 (2026-12-09) fixes many CVEs, among them CVE-2026-111480 to -111484, -111878, -111950 to -111954, -115528, -115529, -124332 to -124335, -125700 and -125701 (https://curl.se/docs/security.html). 8.24.0 (same day) is a bug-fix release on top (https://curl.se/changes.html).
Documented behaviour changes in 8.24.0, so not regressions: NTLM support dropped, OpenSSL common-name certificate fallback removed, truncated gzip/deflate/brotli/zstd bodies are now errors, idle connections are health-checked on every reuse.

## What changed here
Nothing is left in the tree. I bumped `CURL_VERSION` to 8.24.0 and wrote `build_info/curl.changelog` (8.24.0+ios1). The build never started, because `make rebuild-curl-package` stops in the Procursus Makefile (line 1175) with `Install po4a`: the host tool `po4a` is missing. I did not stub it or install it. I restored the recipe and removed the changelog, then resynced Procursus, which is back at 8.22.0.
The attempted change is saved as `x11/docs/update-reports/curl-8.24.0.diff`. The tarball (https://curl.se/download/curl-8.24.0.tar.xz) exists upstream.
Note: `x11/ports/curl/patches/` (the configure-time `CURL_VERIFY_RUNTIMELIBS` skip) is deleted in the worktree by someone else, so the 8.24.0 configure step has never been tried without it.

## Tests on the iPad
Only the baseline on installed 8.22.0+ios1 ran (iPad reachable on 192.168.1.8): HTTPS to curl.se (HTTP/2, 200), HTTP/2 to google.com, brotli (1.36 MB body), zstd, gzip, plain HTTP, POST, HEAD, hostname-mismatch rejected (rc 35), and `git ls-remote` over HTTPS. All passed. Nothing was installed, so there is no after-comparison. The iPad is unchanged and I removed my test script from it. Debs for rollback are in `build_dist/.../curl/` (8.22.0+ios1). Dependents seen: git, cmake, ffmpeg, noctalia, luciole, libqalculate, libappstream, libsixel.

## For the owner
1. Please install `po4a` on the host (I may not). Without it every `make` in Procursus-roothide stops, not just curl. Check whether other nightly updates failed the same way.
2. Then rerun this update with `curl-8.24.0.diff`; expect to check whether configure needs the dropped patch.
