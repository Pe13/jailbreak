# vim 9.2.1559 -> 9.2.1563

Status: committed
Date: 2026-12-21  Commit: the commit that adds this report

## Why
A routine fix release. Upstream tags no security fix in 9.2.1560 to 9.2.1563, and the advisory page
lists none for these patches (the newest is for 9.2.1545, which we already had).

Documented changes, none of them regressions:
- 9.2.1560: XIM in the GTK4 GUI, which this package does not build.
- 9.2.1561: some List functions and `+=` report out-of-memory failures.
- 9.2.1562: an out-of-memory failure no longer makes a shared Vim9 type const.
- 9.2.1563: `*.FCMacro` (FreeCAD macro) files are detected as `python`.

Sources: https://github.com/vim/vim/compare/v9.2.1559...v9.2.1563 , https://github.com/vim/vim/security/advisories

## What changed here
- `recipes/vim.mk`: `VIM_VERSION` 9.2.1559 -> 9.2.1563, deb revision `+ios1`.
- `build_info/vim.changelog` and `xxd.changelog`: new top entries.
- The port patch still applies. None dropped or rebased.
- Built `vim_9.2.1563+ios1` and `xxd_9.2.1563+ios1`. Same files, `Depends:` and linked libraries as
  9.2.1559.
- Dependents: nothing links vim. None rebuilt. No features lost or gained.

## Tests on the iPad
iPad at 192.168.1.8 (the Tailscale address timed out). Run before on 9.2.1559+ios1 and after on
9.2.1563+ios1.

The night's agent built the package and ran the baseline tests. It then waited for the dpkg lock,
held by a clang/Swift toolchain install from another session, and at 02:12 the host lost its
connection to the API, which ended the agent without a report. A daytime session installed vim and
xxd on 2026-12-21 together with that toolchain install and ran the after tests with the same scripts.

- **Shell smoke test:** 66 of 66 before, 66 of 66 after.
- **vim, `$SHELL` set and unset:** the same checks as the 9.2.1559 report (`system()`,
  `systemlist()`, `:r !`, filters, `:w !`, `:!`, jobs, `:terminal`, `:grep`, `:make`, `:python3`
  with `shell=True`, `:lua` with `os.execute`, tar/zip plugins, spell, `vimdiff`, xxd, filetype
  detection, List and Vim9 checks).
- **Result:** the only differences are the version lines and `.FCMacro` now detected as `python`
  (9.2.1563).
- No vim or xxd crash reports.
- Not tested: the out-of-memory paths.

The Lua `io.popen` fault from the earlier reports (`liblua5.4-0` uses the system `popen()`, which
needs `/bin/sh`) is unchanged: it is not in this package.

## For the owner
1. Still open from the 9.2.1547 report: should `liblua5.4-0` be rebuilt with `xios-popen.h` so that
   Lua's `io.popen` works? I recommend yes.
