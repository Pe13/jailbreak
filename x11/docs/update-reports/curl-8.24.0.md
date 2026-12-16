# curl 8.22.0 -> 8.24.0

Status: committed
Date: 2026-12-16  Commit: see git log for curl 8.24.0

## Why
8.23.0 (2026-12-09) fixes many CVEs: CVE-2026-111480 to -111484, -111878, -111950 to -111954, -115528, -115529, -124332 to -124335, -125700 and -125701 (https://curl.se/docs/security.html). 8.24.0 (same day) is a bug-fix release on top (https://curl.se/changes.html).
Documented behaviour changes in 8.24.0, so not regressions: NTLM support dropped, OpenSSL common-name certificate fallback removed, truncated gzip/deflate/brotli/zstd bodies are now errors, idle connections are health-checked on every reuse.

## What changed here
- `recipes/curl.mk`: `CURL_VERSION` 8.24.0, debs `8.24.0+ios1` (curl, libcurl4, libcurl4-openssl-dev). New changelogs `build_info/curl.changelog` and `libcurl4.changelog`.
- `libcurl4.control`: `Depends: libnghttp2-14 (>= 1.71.0)`. The new libcurl records nghttp2 compat version 45 (8.22.0 recorded 43), so it cannot load against the older nghttp2.
- The retired configure patch (`ports/curl/patches`, deleted in the worktree by someone else) is not needed: configure ran and the build finished without it.
- Features: configure summary matches 8.22.0 (OpenSSL, HTTP/2, brotli, zstd, libidn2, libpsl, WebSockets, IPFS). Nothing lost, nothing switched off. The only dependency compat bump is nghttp2 (above).
- Dependents: soname unchanged (`libcurl.4.dylib`, compat 13.0.0), so git, cmake, ffmpeg, noctalia, luciole, libqalculate, libappstream and libsixel need no rebuild.
- The earlier failed attempt (po4a missing) is superseded; `curl-8.24.0.diff` beside this report is that old attempt and no longer applies as is.

## Tests on the iPad
Same script before (8.22.0+ios1) and after (8.24.0+ios1), over Tailscale. Results identical: HTTPS to curl.se (HTTP/2, 200), HTTP/2 to google.com, plain HTTP (the baseline's neverssl.com was unreachable from the iPad, so I used example.com for both of the after run only; 8.22.0 was not rerun against it), brotli, zstd, gzip, POST, HEAD, expired certificate rejected (rc 60), `git ls-remote` over HTTPS. Hostname mismatch was rejected (rc 60) except for one connection reset by badssl.com (rc 35) that did not repeat in three retries; the earlier report saw the same on 8.22.0. Self-signed and untrusted-root rejected, TLS 1.2 endpoint 200. After install, `cmake --version`, `ffmpeg` fetching an ico over HTTPS with ffprobe, and `apt-get update` still work. Not tested: WebSockets, Ladybird, and a desktop session. Test files removed from the iPad; rollback debs are `build_dist/.../curl/*8.22.0+ios1*`.

## For the owner
Nothing.
