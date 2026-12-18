# nano 9.3 -> 9.4

Status: committed
Date: 2026-12-18  Commit: see `git log -- x11/linux-build/recipes/nano.mk`

## Why
A routine release: **upstream lists no security fixes** (no CVE ids) for 9.4. Its notes have two
new options: `set modernbindings` (^Q quit, ^O open, ^X cut, ...) and `set arrowcolor`.
https://www.nano-editor.org/news.php

## What changed here
- `recipes/nano.mk`: 9.3 -> 9.4; changelog entry; deb `nano 9.4+ios1`.
- `ports/nano/patches/nanorc.diff` applies unchanged.
- The build skips the PGP check (`NO_PGP=1` on this host), so I checked the tarball by hand: good
  signature from 168E6F4297BFD7A79AFD4496514BBE2EB8E1961F, the key Arch pins for nano.
- Compared with 9.3: same linked libraries and `Depends:`, no file lost, one new translation
  (`af`). `/var/jb/etc/nanorc` has upstream's new comments; the iPad's copy was unmodified and was
  replaced without a prompt.
- No installed package depends on nano. Nothing else rebuilt.

## Tests on the iPad
The real editor driven through a pseudo-terminal as `mobile`, on 9.3 and then 9.4, same results:
save UTF-8, search and replace, undo/redo, cut and paste, syntax colours (by name, shebang,
libmagic), lock file, search history, backup, running a command into the buffer, `pico`, German
messages, mouse mode. On 9.4, `modernbindings` and `arrowcolor` also work.

One test fails on both versions: with `$SHELL` unset, running a command (^T) inserts nothing.
With `SHELL=/var/jb/bin/sh` it works. The likely cause is nano falling back to `/bin/sh`
(not checked).

Not tested: a person using it on screen (touch, hardware keyboard), and the spell checker, linter
and formatter.

## For the owner
Nothing to decide. The `$SHELL`-unset failure above predates this update and is not fixed.
