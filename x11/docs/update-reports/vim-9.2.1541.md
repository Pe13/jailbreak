# vim 9.2.1536 -> 9.2.1541

Status: committed
Date: 2026-12-18  Commit: the one that adds this file

## Why
Two security fixes, both rated Moderate by upstream:
- **CVE-2026-154491** (9.2.1540): with a `tags` file in a directory whose name has a newline, C
  omni-completion (^X^O) could run Ex commands, including shell commands.
  https://github.com/vim/vim/security/advisories/GHSA-hrrc-wp6p-3mc7
- **CVE-2026-155334** (9.2.1541): output shown in a `:terminal` window could make Vim read out of
  bounds and crash.
  https://github.com/vim/vim/security/advisories/GHSA-2x85-p3fc-4wmv

Documented behaviour change: abbreviations no longer expand inside a word after an undo break
(9.2.1538). The rest is a Ruby 4.1 build fix (we build without it), a test fix that also touches
`:terminal` key sending, and sh/ssh syntax files.
https://github.com/vim/vim/compare/v9.2.1536...v9.2.1541

## What changed here
- `recipes/vim.mk` version bump and changelogs; debs `vim` and `xxd` 9.2.1541+ios1.
  The Darwin xattr patch applies unchanged.
- Same file lists, `Depends:` and `--version` feature list as before. No features lost.
- Dependents: nothing links vim or xxd. No rebuilds.

## Tests on the iPad
Run on 9.2.1536 and then 9.2.1541, as `mobile`:
- **Completion bug:** the injected command ran on 9.2.1536 and did not on 9.2.1541.
- **Abbreviation bug:** `pa!= != ` before, `part != ` after.
- Same on both: xchacha20v2, xchacha20 and blowfish2 round trips, C highlighting, help, spell,
  vim9, `system()`, a job, `:terminal`, `xxd` round trip, the `vi`/`view`/`ex`/`vim`/`vimdiff`
  links, `ex -s`, editing and saving in a terminal.

Not tested:
- **The `:terminal` crash (CVE-2026-155334) did not reproduce** on the old version, with upstream's
  test input either, so these tests don't show that fix working. It is in the source we built.
- The sh and ssh syntax changes, `vimdiff` on screen, the Wayland clipboard.
- French messages: an unknown-command error stayed in English in my script, before and after. I
  didn't check why.

## For the owner
Nothing to decide.
