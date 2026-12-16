# libsoup3 3.8.0 -> 3.8.2

Status: committed
Date: 2026-12-16  Commit: the one that adds this file (`git log -- x11/docs/update-reports/libsoup3-3.8.2.md`)

## Why
Fix releases of the 3.8 series. NEWS: https://gitlab.gnome.org/GNOME/libsoup/-/raw/3.8.2/NEWS
- 3.8.1: response bodies of redirects and auth challenges are size-limited; HTTP/2 stall and error-propagation fixes; zstd with several frames; a cookie-jar connection leak with HTTP proxies; logger undefined behaviour.
- 3.8.2: HSTS hardening (headers only honoured per the response URI, ignored on TLS errors, digits-only `max-age`, no policy for IP addresses); Digest auth with SHA-256 and no crash without MD5; gzip decoded whatever the `Content-Type`; a thread-safety fix in the connection manager.
- Upstream gives no CVE ids for these two releases (the CVEs in NEWS are all in 3.8.0 and earlier, which we already had).
- Documented behaviour changes: gzip is now decoded regardless of Content-Type; HSTS headers are ignored after redirects to http or on TLS errors.

## What changed here
- `recipes/libsoup3.mk`: version 3.8.0 -> 3.8.2 (the recipe pins no checksum). No patches. `build_info/libsoup-3.0-0.changelog` is new (earlier versions had none).
- Debs: `libsoup-3.0-0` and `libsoup-3.0-dev` 3.8.2+ios1. File lists identical to 3.8.0 apart from the changelog; configure options identical (brotli on, zstd, ntlm and gssapi off as before, nghttp2 1.71.0 and brotli 1.1.0 found; 3.8.1 needs brotli >= 1.1.0, we have it).
- Dependents (evolution-data-server, gnome-calculator, geocode-glib, gweather, tracker, epiphany, geary, webkitgtk): none rebuilt. The soname `libsoup-3.0.0` and compatibility version 9.0.0 are unchanged (current 9.0.0 -> 9.2.0, additive), and the releases remove no API.
- Features lost: none. Gained: SHA-256 Digest auth.

## Tests on the iPad
Cross-built a small libsoup program (a local `SoupServer` plus `SoupSession` client: plain GET, 302 redirect, gzip response) and ran it as `mobile`.
- Before (3.8.0): 3 of 3 PASS. After (3.8.2): 3 of 3 PASS, runtime reports 3.8.2.
- `gnome-calculator --version`: 46.2 before and after.
- Installed through the LAN repo (`apt-get install libsoup-3.0-0`); nothing else changed. Test binary removed.
- Not tested: HTTPS or HTTP/2 (glib-networking is not installed on the iPad), a running GNOME app, evolution-data-server (no binary to run it).

## For the owner
Nothing. Rollback debs: `build_dist/.../libsoup3/*3.8.0+ios1*` are still there.
