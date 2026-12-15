# Update reports

One report per update attempt, `<recipe>-<version>.md`, written by the nightly security updater
(`x11/tools/nightly-updates/`, started at 02:00 by a systemd user timer). Its status line says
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

What is in scope: recipes marked `"security": true` in
`x11/linux-build/upstream-version-policy.json`, and only fix releases of the series we ship
(see `audit-upstream-versions.py --security-only`). A new series is reported by the auditor
and left to the owner.
