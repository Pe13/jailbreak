# vim 9.2.1563 -> 9.2.1584

Status: committed
Date: 2026-12-24  Commit: the commit that adds this report

## Why
A fix release. Upstream has no security advisory patched in 9.2.1564 to 9.2.1584 (the newest one is
for 9.2.1545, which we already had). It does fix crashes:

- 9.2.1566 `v:numbermin % -1` and `/ -1`; 1567 `'a' .. null_string`; 1570 and 1580 deeply nested
  Vim9 code; 1575 empty spell word tree; 1578 location list use-after-free; 1579 null Blob passed to
  Python; 1582 `{}` user command defined outside a script; 1584 Tuple unpacking.

Documented behaviour changes, none of them regressions:
- 9.2.1568: writing with `backupdir=...//` and `verbose` 5 or more no longer fails with E510.
- 9.2.1576: `gx` stops a URL at quotes and angle brackets.
- 9.2.1581: a number is no longer accepted for a bool tuple item.
- 9.2.1583: a saved session restores buffers by number, so names with braces work.
- netrw: files opened from a directory listing get a swap file again.
- editorconfig plugin updated: adds `spelling_language`; its `ftdetect/editorconfig.vim` is gone
  (`.editorconfig` is still detected).

Sources: https://github.com/vim/vim/compare/v9.2.1563...v9.2.1584 ,
https://github.com/vim/vim/security/advisories

## What changed here
- `recipes/vim.mk`: `VIM_VERSION` 9.2.1563 -> 9.2.1584, deb revision `+ios1`.
- `build_info/vim.changelog` and `xxd.changelog`: new top entries.
- The port patch still applies. None dropped or rebased.
- Built `vim_9.2.1584+ios1` and `xxd_9.2.1584+ios1`. Same `Depends:` and linked libraries as
  9.2.1563. The only file that went away is the editorconfig one above.
- Dependents: nothing outside this recipe depends on vim or xxd on the iPad. None rebuilt. No
  features lost.

## Tests on the iPad
iPad at 192.168.1.8 (it dropped once, probably standby, and came back). Before on 9.2.1563+ios1,
after on 9.2.1584+ios1.

- **Shell smoke test:** 70 of 70 before, 70 of 70 after.
- **vim, `$SHELL` set and unset:** `system()`, `systemlist()`, filters, `:r !`, `:w !`, jobs,
  `:terminal`, `:grep`, `:make`, `:python3` with `shell=True`, `:lua` with `os.execute` and
  `io.popen`, spell, filetype detection, tar and zip plugins, `vimdiff`, xxd. The only difference is
  the patch number in `--version`.
- **Fixes in this release, before -> after:**
  - `null_string` and null Blob to Python: segfault -> work.
  - `backupdir` with `verbose=5`: E510, no backup -> written, with a backup.
  - `gx` on an HTML attribute: opened `https://example.com/p">link</a` -> `https://example.com/p`
    (also shows that `gx` runs its opener command, `$SHELL` set and unset).
  - session with `{}` in a file name: exit status 1 -> 0.
  - `v:numbermin / -1` in a compiled function: now gives the largest Number.
- **Unchanged:** `{}` user commands, the editorconfig plugin, `.editorconfig` detection.
- **netrw:** opening a file from a directory listing works and it has a swap file (after only).
- No new vim or xxd crash reports after the install. The `vim.basic` reports from 02:47 to 02:51 are
  the two segfaults above, which the test ran on purpose on the old version.
- Not tested: the location list use-after-free, the empty spell tree, deeply nested Vim9 code,
  `mkspell` and quickfix speed.

Lua's `io.popen`, reported as broken in earlier vim reports, worked both before and after.

## For the owner
Nothing.
