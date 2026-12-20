# vim 9.2.1547 -> 9.2.1559

Status: committed
Date: 2026-12-20  Commit: the commit that adds this report

## Why
A routine fix release. Upstream tags no security fix in 9.2.1548 to 9.2.1559, and the advisory page
lists none for these patches (the newest is for 9.2.1545, which we already had).

Documented changes, none of them regressions:
- 9.2.1548: formatting no longer joins a non-comment line into a `//` comment.
- 9.2.1549: `*.sarif` files are detected as `json`.
- 9.2.1550: virtual text with `'rightleft'` and `'nowrap'`; 9.2.1553: multi-line completion preinsert.
- 9.2.1551, 1552, 1554 to 1559: handling of out-of-memory failures.
- JavaScript highlighting of regex literals inside template strings.

Sources: https://github.com/vim/vim/compare/v9.2.1547...v9.2.1559 , https://github.com/vim/vim/security/advisories

## What changed here
- `recipes/vim.mk`: `VIM_VERSION` 9.2.1547 -> 9.2.1559, deb revision `+ios1`.
- `build_info/vim.changelog` and `xxd.changelog`: new top entries.
- The port patch still applies. None dropped or rebased.
- Built `vim_9.2.1559+ios1` and `xxd_9.2.1559+ios1`. Same files, `Depends:` and linked libraries as
  9.2.1547, and the same lazily loaded Lua and Python libraries. Upstream changed no build or configure files.
- Dependents: nothing links vim. None rebuilt. No features lost or gained.
- The older debs are still in `build_dist`.

## Tests on the iPad
iPad at 192.168.1.8 (the Tailscale address in `device.env` timed out). Run before on 9.2.1547+ios1 and
after on 9.2.1559+ios1. apt upgraded `vim` and `xxd` only.

- **Shell smoke test:** 66 of 66 before, 66 of 66 after.
- **vim, `$SHELL` set and unset:** `system()`, `systemlist()`, `:r !`, filters, `:w !`, `:!`, jobs,
  `:terminal`, `:grep`, `:make`, `:python3` with `shell=True`, `:lua` with `os.execute`.
- **Also:** tar and zip plugins, spell check, `vimdiff`, xxd (dump, `-p`, `-i`, `-r`), and checks for the
  changed code (comment formatting, Blob, dict, lambda, Vim9 classes, completion preinsert, sarif).
- **Result:** the only differences are the version lines and `.sarif` now detected as `json`.
- Lua funcrefs (changed in 9.2.1556/1559) give identical results with the old and new binary.
- No vim or xxd crash reports.
- Not tested: the out-of-memory paths, the `'rightleft'` display fix, and netrw opening a file (my batch
  check didn't open one, before or after).

**A fault that is not from this update**, reported last night and still there: in vim, Lua's `io.popen`
runs nothing (exit status 127, empty output) with `$SHELL` set or unset. `liblua5.4-0` 5.4.2-2 calls the
system's `popen()`, which needs `/bin/sh`. `os.execute` works.

## For the owner
1. Still open from the 9.2.1547 report: should `liblua5.4-0` be rebuilt with `xios-popen.h` so that Lua's
   `io.popen` works? I recommend yes. It is a separate package, so I left it unchanged.
