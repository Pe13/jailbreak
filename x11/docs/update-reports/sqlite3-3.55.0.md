# sqlite3 3.53.4 -> 3.55.0

Status: committed
Date: 2026-12-16  Commit: 5701334

## Why
Hardening release (https://sqlite.org/releaselog/3_55_0.html, also 3.54.x notes at https://sqlite.org/changes.html).
No CVE ids are listed; upstream describes "countless fixes for obscure AI-discovered bugs". The ones it calls
impactful: DDL blocked while another statement on the same connection is mid-write or preparing (including
re-entrant calls from a virtual table's xBestIndex); defensive mode blocks CREATE INDEX on shadow tables;
SQLITE_LIMIT_EXPR_DEPTH now counts nested subqueries and generated columns; new SQLITE_LIMIT_CTES against DoS
from hostile SQL; sqlite3_serialize() returns NULL on I/O error; sqlite3_rsync escapes the remote command line;
3.54.1 fixed a heap overflow on 32-bit builds only (we are 64-bit).

Documented behaviour changes (not regressions): R-Tree evaluates constraints more precisely; printf `#` flag counts
the 0/0x prefix in the width; SQLITE_DBCONFIG_FP_DIGITS is a no-op; FTS5 secure-delete on a contentless-delete
table is now an error; default SQLITE_MAX_MMAP_SIZE is 64 GiB; the unused dbdump.c and vtshim.c extensions left the tree.

## What changed here
- `recipes/sqlite3.mk`: version 3.55.0, autoconf 3550000, deb `3.55.0+ios1`. Compile options unchanged.
- `build_info/libsqlite3-1.changelog`: new entry.
- Debs: `libsqlite3-1`, `libsqlite3-dev`, `sqlite3` 3.55.0+ios1 in `build_dist`; older debs kept.
- Compared with 3.53.4+ios4: same install name `@rpath/libsqlite3.1.dylib`, same compatibility version, same file
  list, no exported symbol removed, two added (`sqlite3_incomplete`, `sqlite3_result_str`). No feature lost.
- Dependents (evolution-data-server, libdjinterop0, libpython3.14, libsoup-3.0-0, libtracker-sparql-3.0-0, mixxx,
  qt6-base, epiphany, geary, ladybird, zathura): none rebuilt. Soname, symbols and public structs are unchanged
  and none links it statically or pins its version, so none needed it.
- Policy: the project has one trunk (3.x), no per-minor stable branches; the task named 3.55.0.

## Tests on the iPad
Before (3.53.4+ios4) and after (3.55.0+ios1), over Tailscale:
- python3.14 `_sqlite3`: tables, FTS5, R-Tree, JSON, recursive CTE, integrity_check, compile options: identical
  output except the version. (Plain `python3` is the system 3.9 with Apple's own SQLite, so it does not test this.)
- `sqlite3` CLI (not installed before; installed for the test, then removed): version, JSON, compile-option
  checks, integrity_check all fine.
- Dependents: `camel-index-control`, `addressbook-export` (evolution-data-server) and `mixxx.real --version` load
  and run the same as before.
Not tested: a running GNOME/KDE session, the Qt `libqsqlite` plugin and Epiphany/Geary against the new library.

## For the owner
Nothing. libsqlite3-1 and libsqlite3-dev 3.55.0+ios1 are left installed on the iPad.
