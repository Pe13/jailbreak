# Update reports

One report per update attempt, `<recipe>-<version>.md`, written by the nightly security updater
(`x11/tools/nightly-updates/`, started at 02:00 by a systemd user timer). Its status line says
where it stands:

- `committed`: built, tested on the iPad with no regression, committed (never pushed).
- `awaiting-device-test`: built, but the iPad was unreachable; left uncommitted, and the next
  night's run tests it.
- `regression`: tested, something broke that upstream does not document; previous debs were
  reinstalled on the iPad and the bump is left uncommitted.
- `failed`: could not be built; recipe restored, the attempted diff is beside the report.

A version with a report is not tried again. To retry one, change its status line to
`Status: retry` or delete the report.

What is in scope: recipes marked `"security": true` in
`x11/linux-build/upstream-version-policy.json`, and only fix releases of the series we ship
(see `audit-upstream-versions.py --security-only`). A new series is reported by the auditor
and left to the owner.
