# git 2.56.1 -> 2.98.0

Status: committed
Date: 2026-12-23  Commit: the one that adds this report ("git 2.98.0+ios1")

## Why
No CVE or advisory is fixed by this step. The recent ones (CVE-2026-111760, high, and five more) were
already fixed in the 2.56.1 we shipped. 2.98.0 is a feature release, not a patch release (upstream jumped
the number ahead of Git 3.0). It was taken because fixes go only to the current series (version policy).
- Release notes: https://github.com/git/git/blob/v2.98.0/Documentation/RelNotes/2.98.0.adoc
- Advisories: https://github.com/git/git/security/advisories
- Tarball sha256 matches kernel.org's `sha256sums.asc`; the PGP signature itself was not checked.

Documented behaviour changes, not regressions:
- `git blame` uses `.git-blame-ignore-revs` by default.
- `git log --follow` follows renames across merges only with `--follow=merges`.
- `hook.<event>.enabled` now also disables ordinary hook files.
- `credentialStore.lockTimeoutMS` is now `credentialStore.lockTimeout`.
- HTTP retries wait 10 s by default and back off.
- `git repo info` prints `references.storageFormat` instead of `references.format`.

## What changed here
- `recipes/git.mk`: version 2.98.0, deb `2.98.0+ios1`.
- **Rust parts are now built** (cross-compiled, no external crates). We had them off, which also left out
  SHA-1/SHA-256 interoperability (`extensions.compatObjectFormat`). That works now.
- **Fixed, broken in 2.56.1 too:** `git filter-branch` failed with `/bin/sh: not found`, and a custom man
  viewer (`man.<name>.cmd`) failed the same way. Patch 0001 now covers these and `git instaweb`'s wrapper.
  `shell-smoke.sh` has a check for the first two.
- `git.control`: declares `libz1`, which git already linked.
- Files in the deb: everything from 2.56.1, plus two man pages and a Japanese translation.
- Dependents (swiftpm, fish-pure-prompt; gitea and theos-dependencies are not installed): they run git and
  don't link it, so none was rebuilt. No feature lost.

## Tests on the iPad
On 192.168.1.8, with `$SHELL` set and unset.
- git script (74 checks: local, HTTPS, git:// and fake-ssh transports, hooks, aliases, editor, pager,
  filters, merge and diff tools, submodules, filter-branch, signing, archive, translations).
  Before: 4 failed (filter-branch, compatObjectFormat, each twice). After: 0 failed.
- Shell smoke test: before, 66 checks, 0 failed. With the two new checks added, 2.56.1 gave 70 checks,
  4 failed (those two, twice); 2.98.0 gives 70 checks, 0 failed.
- SwiftPM resolving a git dependency, and the fish prompt in a repository: same result on both versions.

Not tested: `git instaweb` (no web server set up), CVS and SVN bridges (tools not installed), sending mail
(dry run only), pushing to a real server over HTTPS or SSH (no credentials), upstream's own test suite.

The iPad is now on 2.98.0+ios1. To go back: `apt-get install --allow-downgrades git=2.56.1+ios2`.
`git version --build-options` still prints `shell-path: /bin/sh`; that line is only a label.

## For the owner
Nothing.
