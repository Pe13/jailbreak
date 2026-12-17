# vim 9.2.1531 -> 9.2.1536

Status: committed
Date: 2026-12-17  Commit: the one that adds this file

## Why
- **Security fix (9.2.1533):** heap buffer overflow when reading an xchacha20 encrypted file with a
  line longer than a decryption block. Upstream gives it no CVE, advisory or severity.
  https://github.com/vim/vim/pull/22098
- Other changes: the Wayland selection is released when Vim is suspended (9.2.1534), libsodium
  detection with newer compilers (9.2.1535), libvterm updated (9.2.1536), a flaky test (9.2.1532),
  runtime docs and Vim syntax file.
- Notes: https://github.com/vim/vim/compare/v9.2.1531...v9.2.1536 and
  https://github.com/vim/vim/security/advisories (nothing published for this range).

## What changed here
- Debs: `vim` and `xxd` 9.2.1536+ios1. No port patches involved.
- **Fixed a packaging gap from the 2026-12-16 takeover:** vim links Wayland, cairo, pango, glib,
  harfbuzz, pixman, zlib and libgtkintl, but declared none of them. They are now in `Depends:`
  (`libz1, libwayland0, libcairo2, libpango-1.0-0, libglib2.0-0, libharfbuzz0b, libpixman-1-0,
  libgtkintl`) and in the recipe's prerequisites. All were already installed on the iPad.
- File lists match the old debs; `xxd` now also ships its changelog. libsodium, `:terminal` and the
  Wayland clipboard are still built in.
- Dependents: nothing links vim or xxd. No rebuilds.

## Tests on the iPad
Run on 9.2.1531 and again on 9.2.1536, with the same results:
- Write and read back with `cm=xchacha20v2`, `xchacha20` and `blowfish2`, including long multibyte
  lines.
- `:terminal` (colours, UTF-8), C syntax highlighting, help, spell, vim9, `system()`, a job,
  French messages.
- `xxd` round trip, the `vi`/`view`/`ex`/`vim`/`vimdiff` links, `vim -es`, `ex -s`.
- `vimtutor` without a terminal exits 1 on both versions.

On 9.2.1536 only: editing and saving in a real terminal, and opening `vimdiff` there, both worked.
The only differences are the version lines and one more line in `help usr_toc` (documented doc fix).

Not tested:
- Opening a file that triggers the overflow (my long-line files read correctly on both versions).
- Releasing the selection on suspend.
- **Copying between two Vims through the Wayland clipboard gives an empty paste in a plain `iosc`
  desktop, before and after.** Both report `clipmethod=wayland`. It is not caused by this update; I
  didn't find out whether the cause is Vim, `iosc` or my test (neither Vim had a focused window).

I started an `iosc` desktop for the clipboard test and stopped it afterwards.

## For the owner
Nothing to decide. The clipboard result above is worth a try by hand if you use `"+y` in Vim.
