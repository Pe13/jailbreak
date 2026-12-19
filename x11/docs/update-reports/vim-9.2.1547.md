# vim 9.2.1541 -> 9.2.1547

Status: awaiting-device-test
Date: 2026-12-19  Commit: none

## Why
Four security fixes (patch 9.2.1542 to 9.2.1545), each with a GitHub advisory:
- 9.2.1542, CVE-2026-155335: crash in `spell_read_tree()` on a crafted spell file (GHSA-f3v7-jmv2-27hx).
- 9.2.1543, CVE-2026-155336: a crafted spell file with a zero-valued BY_INDEX entry led to an out-of-bounds read and pointer dereference (GHSA-p5j4-cw3q-3rm2).
- 9.2.1544, CVE-2026-155337: netrw put directory names into its Bookmarks, History and Targets menu commands, so a directory name could run Ex commands (GHSA-32ch-fj3c-5m5h).
- 9.2.1545, CVE-2026-155333: the Hare module check passed the directory name to `glob()`, which runs backticks (GHSA-vm8h-xq7x-9f6x).

Other changes, none of them regressions:
- 9.2.1546: tabline no longer hides trailing tabs.
- 9.2.1547: `spellsuggest()` finds suggestions with a shared lead byte.

Source: https://github.com/vim/vim/commits/v9.2.1547 (each patch is the tag `v9.2.<n>`).

## What changed here
- `recipes/vim.mk`: `VIM_VERSION` 9.2.1541 -> 9.2.1547, deb revision reset to `+ios1`.
- `build_info/vim.changelog` and `build_info/xxd.changelog`: new top entries (xxd's was needed too, or packaging stops).
- The one port patch (`0001-darwin-xattr.patch`) still applies. No patch dropped.
- Built with `make rebuild-vim-package`: `vim_9.2.1547+ios1` and `xxd_9.2.1547+ios1`. The files are the same 2602 paths as 9.2.1541+ios2. The `vim.basic` binary has the same linked libraries, and it still names the lazily loaded `liblua5.4.0.dylib` and `libpython3.14.dylib`.
- Dependents: nothing links or depends on vim's libraries. None rebuilt.
- Features: none lost, none gained in this release.
- The older debs are still in `build_dist`.

## Tests on the iPad
**Not run.** Both addresses were unreachable tonight: 192.168.1.8 gave "No route to host" and 100.94.183.71 timed out. The shell smoke test, the baseline on 9.2.1541+ios2 and the install test are all still to do. The only checks so far were on the host, as listed above.

For the retest: run `ssh mobile@<ip> sh < x11/tools/nightly-updates/shell-smoke.sh` before and after. Test `vim` with `$SHELL` set and unset (`:!echo hi`, `:r !echo hi`, `:terminal`). Test `:python3 print(1)` and `:lua print(1)`, and open a file in netrw. Also test `xxd` on a small file.

## For the owner
Nothing. The bump is uncommitted: the files to commit are `x11/linux-build/recipes/vim.mk`, `x11/linux-build/build_info/vim.changelog`, `x11/linux-build/build_info/xxd.changelog` and this report.
