# glib2.0 2.90.2 -> 2.90.3

Status: committed
Date: 2026-12-19 (built), 2026-12-20 (tested)  Commit: f38ed76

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
- Debs: libglib2.0-0, -bin, -dev, -dev-bin, libgirepository-2.0-0, -dev and girepository-tools, all `2.90.3+ios1`.
- Compared with the 2.90.2 debs: same file lists (only sizes, NEWS and the gdb helper names differ), same install names and `Depends:`. No soname change.
- Dependents: none rebuilt. No features lost or gained.
- Build warnings (not new): girepository-tools' `gi-*` binaries carry a build-tree LC_RPATH.
- `x11/tools/nightly-updates/shell-smoke.sh`: new check for GLib running a command and a `#!/bin/sh` script (through `gjs`).
- The bump was already in git as `f38ed76` (2026-12-19 14:41), before these tests ran.

## Tests on the iPad
All passed, no regression.
- **Shell smoke:** 2.90.2: 62 checks, 0 failed. 2.90.3: 62 checks, 0 failed. With the new GLib check, on 2.90.3 only: 64 checks, 0 failed.
- **Commands** (same output before and after, apart from the version): `gio` copy/move/list/info; `gio save`, `-b` and `-u` (replace destination, the path of CVE-2026-86469: the symlink was replaced and its target left alone, no temp file left); `gsettings`; `glib-compile-schemas`; `glib-compile-resources` and `gresource`; `gdbus-codegen`; `glib-genmarshal`; `gdbus` call/introspect/wait; a `gjs` script (file replace, GVariant, Europe/Dublin, spawn, subprocess pipe, D-Bus); `pkg-config`. The CVE attacks themselves were not reproduced.
- **iosc desktop:** gnome-text-editor, gnome-calculator and nautilus ran; `grim` screenshots before and after showed the same desktop.
- **GNOME session:** shell started, the three apps ran, the editor and nautilus answered over D-Bus the same way. `grim` doesn't work under mutter and the screen was off, so there is no picture of GNOME.
- **girepository-tools** (not installed on the iPad before): compile and decompile of a small typelib works on both versions. Decompiling the system's GLib, GObject and Gio typelibs fails the same way on 2.90.2 and 2.90.3 (assertion, assertion, segfault). The GLib one stops because the decompiler meets an entry type that has no registered class (`gibaseinfo.c:346`). Those typelibs come from gobject-introspection 1.78; why they trigger it is not established. Nothing to do with running shell commands.
- **Seen on both versions:** `gnome-shell-calendar-server` logs `e_cal_client_set_default_timezone: assertion 'zone != NULL' failed` (libecal). Cause not looked into.

The iPad now has the four glib2.0 debs at `2.90.3+ios1`. The three girepository debs were installed for the test and removed.

## For the owner
Nothing to decide. What changed on the iPad besides the update:
- The LAN repo source pointed at the Tailscale address, which did not work tonight; it is now `http://192.168.1.22:8080/`.
- The Xios app was open when testing started. Stopping the desktop sessions closed it; I did not reopen it.
