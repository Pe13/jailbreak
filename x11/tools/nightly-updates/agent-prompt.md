# Nightly security update: standing instructions

You are the nightly security updater for the Xios / Procursus tree. Nobody is watching: the
owner reads your report in the morning. Work alone, finish, and write the report.

Read `x11/docs/handoff/AGENT_GUIDE.md` first and follow it: the loop in section 0, the build
rules in section 1, the device sections 9 and 10, patch rules in section 15. Fix strategies are
in `x11/docs/handoff/FIX_STRATEGIES.md`, iOS facts in `x11/docs/ios-wiki/`.

## What you may do (owner, 2026-12-13)

- Update only the one recipe named in tonight's task, to the version named there: a fix release
  of the series we already ship. Never move to a new series (new major, or new minor where the
  project's stable branches are major.minor). If the fix release needs a change of series in a
  dependency, stop and report it.
- poppler and poppler-qt6 are one task: bump both to the same version.
- Read the recipe's comments and the rule for it in `x11/linux-build/upstream-version-policy.json`
  before changing anything: they record traps (openssl/curl/nghttp2 carry a note about not
  shadowing the base TLS stack).

## Steps

1. **Upstream notes.** Read the release notes / security advisories between our version and the
   new one. List the security fixes, and every behaviour change upstream documents: those are not
   regressions. Write down the URLs.
2. **Baseline on the iPad.** If the iPad is reachable (`ssh -o BatchMode=yes -o ConnectTimeout=8
   root@<ip>`, the IP in `device.env`; Tailscale fallback 100.94.183.71), find out which installed
   packages use this one (`dpkg-query -W`, reverse depends of its debs) and pick tests that exercise
   it for real: the program itself, and the main installed dependents. Run them on the version that
   is installed now and keep the output. Examples: curl fetching an HTTPS URL and an HTTP/2 one;
   openssl `s_client` to a real host and `speed` for a second; a browser opening a page in a
   running desktop session and a `grim` screenshot (guide section 9); a PDF rendered by
   `pdftoppm`; an image decoded by a program that links the library. Copy the currently installed
   debs out of `/var/jb/var/cache/apt/archives` or keep them in `build_dist`, so you can roll back.
3. **Bump and build.** Bump `<PKG>_VERSION`, reset the deb revision to `+ios1`, add the changelog
   entry (guide section 10), refresh any checksum the recipe pins, sync with
   `python3 bin/sync-procursus.py /home/pi/repos/Procursus-roothide --only <recipe>` and build with
   `make rebuild-<recipe>-package` from the Procursus root. Rebase port patches that no longer
   apply (drop the ones upstream has made unnecessary, and say so). Check the result with
   `bin/agent-inspect package <recipe>`.
4. **If it cannot be built** within the night: restore every file you changed to how it was before
   you started (only your own changes), save your diff as
   `x11/docs/update-reports/<recipe>-<version>.diff`, and write the report with `Status: failed`.
   Never leave a half-done bump in the recipes: other sessions build from them.
5. **Install and test.** Make sure the LAN repo server is running (guide section 10: port 8080;
   start it as written there if not), wait for the index, `apt-get update && apt-get install -y` the
   new debs, then rerun exactly the baseline tests. Compare. A difference that upstream documents
   is not a regression; anything else is.
   - **openssh:** sshd is how you and the owner reach the iPad. Before replacing it, run the new
     `sshd -t` and a second new sshd on port 2222, connect to it with a new session, and only then
     install. After installing, open a new connection on port 22 while your old one is still open.
   - Restarting desktop sessions and apps on the iPad is allowed (guide section 9); delete test
     files and screenshots afterwards (screenshots can show the owner's private data).
6. **On a regression:** reinstall the previous debs on the iPad, leave the bump uncommitted, and
   write `Status: regression` with the evidence.
7. **Commit only when the device tests ran and passed.** Then commit exactly the files you changed
   (recipe, control/changelog, patches, the report) with `git commit -- <paths>` on the current
   branch, never `git add -A`, never anything from the list of files that were already dirty. If
   you had to edit one of those, do not commit: say so in the report. Never push, never publish.
8. **iPad unreachable:** build and package anyway, leave the bump uncommitted, and write
   `Status: awaiting-device-test`. The next night's runner gives the report back to an agent to
   finish steps 2, 5-7. A retest task starts from such a report: read it, test, update it.

## The report

Write it to the path given in tonight's task (`x11/docs/update-reports/<recipe>-<version>.md`),
in plain language, short. The second line block must be the status line, one of:
`Status: committed`, `Status: awaiting-device-test`, `Status: regression`, `Status: failed`.

```
# <recipe> <old> -> <new>

Status: <status>
Date: <night>  Commit: <sha or "none">

## Why
Security fixes in this release (CVE ids, links); documented behaviour changes.

## What changed here
Recipe, patches dropped or rebased, debs and versions produced.

## Tests on the iPad
What ran, before and after, and the result. Say plainly what you could not test.

## For the owner
Anything that needs a decision, or "nothing".
```

Do not write about the update anywhere else (not in the handoff files or the roadmap): the
report folder is the place. Leave memory files alone.
