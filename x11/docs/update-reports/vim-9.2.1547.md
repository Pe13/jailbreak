# vim 9.2.1541 -> 9.2.1547

Status: committed
Date: 2026-12-19, tested 2026-12-20  Commit: 7f7ea6a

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
Run on 2026-12-20 (iPad at 192.168.1.8), first on 9.2.1541+ios2, then on 9.2.1547+ios1. apt upgraded `vim` and `xxd` and removed nothing. Both stay installed.

- **Shell smoke test:** 64 of 64 before and after. I then added a check for vim's `:terminal` and `:python3` shell commands; 66 of 66 on the new version.
- **vim, with `$SHELL` set and unset:** `system()`, `:r !`, `:%!sort`, `:!`, `:w !`, `:terminal`, jobs, `:grep`, `:make`, `:python3` (also `shell=True`), `:lua`, the tar and zip plugins, opening a file from netrw, the spell check, `vimdiff`. **xxd:** dump, reverse, `-p`, `-i`.
- The output is the same before and after, apart from the version numbers. No crash reports.
- Gzip files open correctly in an interactive vim. In batch mode (`vim -es`) the buffer stays empty; the Linux vim on the host does the same, so it isn't an iOS fault.
- Not tested: the four security fixes themselves (no crafted spell files or hostile directory names were tried).

**One fault found, not from this update:** in vim, `:lua io.popen(...)` returns nil, on the old and new version alike. `liblua5.4-0` calls the system's `popen()`, which needs `/bin/sh`. `os.execute` works. On the iPad, `vim` and `wireplumber` are what depend on that library.

## For the owner
1. Should `liblua5.4-0` be fixed so that Lua's `io.popen` works? I recommend yes: build it with `xios-popen.h`, as other packages are, and add a check to the shell smoke test. It's a separate package from this update, so I left it unchanged.
