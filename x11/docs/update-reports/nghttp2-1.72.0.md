# nghttp2 1.71.0 -> 1.72.0

Status: committed
Date: 2026-12-23  Commit: the one that adds this report ("nghttp2 1.72.0+ios1")

## Why
No CVE or security advisory is listed for this release. It is a hardening and bug-fix release.
- Release notes: https://github.com/nghttp2/nghttp2/releases/tag/v1.72.0
- Advisories (none published since March 2026; that one was already fixed in what we shipped): https://github.com/nghttp2/nghttp2/security/advisories

Changes in the HTTP/2 library, going by the release's change titles and header diff (upstream writes no prose notes):
- Harder against abusive peers: more kinds of junk frames and headers are counted against the abuse limit, and our own header-list size limit is now enforced.
- Fixes for flow control (window overflow, lost credit, stalled incoming data).
- Behaviour changes: settings sent with an h2c upgrade apply as soon as the 101 response arrives; cancelling a queued HEADERS frame resets the header compression table; `nghttp2_extpri_parse_priority` is deprecated in favour of the new `..._priority2`.

## What changed here
- `x11/linux-build/recipes/nghttp2.mk`: version 1.72.0, deb `1.72.0+ios1`. New changelog entry. No patches to carry. Tarball sha256 `19c0d906518f5bdd83d15a682380c5feada51af719ba80060d0d8b770ee7ef6e`, matching upstream's checksums.txt.
- Debs: `libnghttp2-14` and `libnghttp2-dev` 1.72.0+ios1. Same files as 1.71.0; same library name (`libnghttp2.14`); one new function, none removed.
- Dependents (curl/libcurl4, libsoup-3.0): nothing rebuilt, the change only adds to the library.
- Features: none lost. New: the one function above. The nghttp2 command-line tools are still not built (`--enable-lib-only`, as before).

## Tests on the iPad
Reached on 192.168.1.8 (the Tailscale address in `device.env` timed out). Same script on 1.71.0 and 1.72.0, same results (page sizes of live sites vary slightly):
- curl over HTTP/2: five sites; 40 requests on one connection; 50 MB download (same checksum); rate-limited 8 MB download; four parallel 8 MB downloads; 5 MB upload. HTTP/1.1 control.
- git `ls-remote` over HTTP/2 and a shallow clone; cmake `file(DOWNLOAD)` over HTTP/2.
- libsoup through gjs: three HTTP/2 GETs (one of 14 MB) and a 3 MB POST. This needs a TLS backend, so I installed `glib-networking` for the test and removed it afterwards.
- Shell smoke test: before 66 checks, 0 failed; after 66 checks, 0 failed.

Also upstream's unit tests, cross-built from 1.72.0 and run on the iPad: 205 of 205 passed (they link the library statically, so they test the source build, not the installed dylib).

Not tested: a desktop app using libsoup on screen (calculator, weather), nghttp2 as an HTTP/2 server (nothing installed uses it that way), and the new hardening against a hostile server. The running niri session was not restarted, so programs already open there keep the old library until they restart.

The iPad is now on 1.72.0+ios1. The 1.71.0+ios1 debs are kept in `build_dist` for rollback.

## For the owner
Nothing.
