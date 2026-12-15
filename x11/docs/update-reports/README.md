# Update reports

One report per update attempt, `<recipe>-<version>.md`, written by the nightly security updater
(`x11/tools/nightly-updates/`, started at 02:00 by a systemd user timer). A title that starts
with **IMPORTANT** means a high-severity fix is held back, because installing it would remove more
than the incompatible packages: read it first. Its status line says
where it stands:

- `committed`: built, tested on the iPad with no regression, committed (never pushed).
- `tested-uncommitted`: built and tested with no regression, but the files also hold uncommitted
  work of the owner's, so the agent may not commit them. The owner commits and sets `committed`.
- `interrupted`: cut off by Claude's usage limit or the time limit; the next night finishes it first.
- `waiting`: not taken, because a package that depends on it isn't ready and the update fixes
  nothing severe. A `Recheck: <date>` line below the status makes the updater look again on that
  date. A `committed` report can carry one too: a severe fix was taken and a dependent waits.
- `awaiting-device-test`: built, but the iPad was unreachable; left uncommitted, and the next
  night's run tests it.
- `regression`: tested, something broke that upstream does not document; previous debs were
  reinstalled on the iPad and the bump is left uncommitted.
- `failed`: could not be built; recipe restored, the attempted diff is beside the report.

A version with a report is not tried again. To retry one, change its status line to
`Status: retry` or delete the report. When the usage limit stops a night, packages that were not
started get no report and stay in the queue.

Packages that depend on the updated one are rebuilt or updated with it when they need it; the
rules (owner, 2026-12-15) are in `x11/tools/nightly-updates/agent-prompt.md`.

`QUEUE.md` (not in git, rewritten every night) starts with when the updater last ran, the last
update it committed and the nights it missed (computer off, asleep, ...). Then it lists what the updater did not get to or finish,
and why: usage limit, the 07:00 deadline, another build running, a version lookup that failed. A
package that needs no update appears nowhere.

Settled reports are removed after two weeks: `committed` ones with no `Recheck:`, and others once
a newer version of the same recipe is committed. Open ones stay until they are settled. Removed
reports are in the git history: `git log --diff-filter=D --name-only -- x11/docs/update-reports`.

What is in scope: recipes marked `"security": true` in
`x11/linux-build/upstream-version-policy.json`, and only fix releases of the series we ship
(see `audit-upstream-versions.py --security-only`). A new series is reported by the auditor
and left to the owner.
