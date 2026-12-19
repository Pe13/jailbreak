# glib2.0 2.90.2 -> 2.90.3

Status: awaiting-device-test
Date: 2026-12-19  Commit: none

## Why
Fix release of the 2.90 series. NEWS: https://gitlab.gnome.org/GNOME/glib/-/raw/2.90.3/NEWS
- CVE-2026-86469 (#4044): TOCTOU in `g_file_replace()` with `G_FILE_CREATE_REPLACE_DESTINATION`, arbitrary file overwrite.
- CVE-2026-140063 (#4109): GDBusWorker allocated up to 128 MiB from an authenticated peer's message header; the peer is now disconnected when the allocation fails.
- Also: GVariant data race (#4140), Europe/Dublin with slim tzdata (#4114), NULL unref in GMemoryMonitorDBus.
- No documented behaviour change.

## What changed here
- `recipes/glib2.0.mk`: `GLIB2.0_VERSION` is now 2.90.3 (debs `2.90.3+ios1`). The host gdbus-codegen follows the version by itself.
- `build_info/libglib2.0-0.changelog`: new entry on top.
- Patches (`paths.diff`, 0002, 0003) apply unchanged.
- Built with `make rebuild-glib2.0-package`: libglib2.0-0, -bin, -dev, -dev-bin, libgirepository-2.0-0, -dev and girepository-tools, all `2.90.3+ios1`.
- Compared with the 2.90.2 debs: same file lists (only sizes, NEWS and the gdb helper names differ); install names and `Depends:` are the same. libglib-2.0.0.dylib is `@rpath/libglib-2.0.0.dylib`, so no soname change.
- Dependents: none rebuilt, since no soname, symbol or control change. No features lost or gained.
- Build warnings (not new): girepository-tools' `gi-*` binaries carry a build-tree LC_RPATH. I did not touch it.

## Tests on the iPad
Not run. The iPad did not answer on 192.168.1.8 or 100.94.183.71 (ssh connection timed out). No baseline, no shell-smoke, no install test. Build-time checks only.

## For the owner
Nothing to decide. The retest step needs: baseline on 2.90.2 (shell-smoke.sh, a gio/gdbus command, a GTK app), install the 7 debs from the LAN repo, rerun, then commit `recipes/glib2.0.mk`, `build_info/libglib2.0-0.changelog` and this report.
