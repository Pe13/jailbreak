#!/usr/bin/env python3
"""Remove settled update reports older than two weeks (owner, 2026-12-15).

Usage: rotate-reports.py <reports dir> [days]

A report is also the updater's memory that a version was tried, so age alone is not enough:
  - "Status: committed" without a "Recheck:" line is settled;
  - any other status (failed, waiting, regression, ...) is settled once a newer version of the
    same recipe is committed. Until then it stays, however old it is.
The removal is committed, so every report stays in the git history; one that git doesn't have in
its current form is committed first. A .diff goes with its report.
"""
import os
import re
import subprocess
import sys
import time
from pathlib import Path


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True)


def version_key(v):
    return [(0, int(p)) if p.isdigit() else (1, p) for p in re.findall(r"\d+|[a-z]+", v.lower())]


def main():
    reports = Path(sys.argv[1]).resolve()
    limit = time.time() - int(sys.argv[2] if len(sys.argv) > 2 else 14) * 86400
    os.chdir(reports)
    seen = []
    for f in sorted(reports.glob("*-*.md")):
        text = f.read_text()
        status = re.search(r"^Status: (\S+)", text, re.M)
        if status:
            recipe, version = f.stem.rsplit("-", 1)
            seen.append((f, recipe, version, status[1], bool(re.search(r"^Recheck: ", text, re.M))))
    committed = [(r, version_key(v)) for _, r, v, s, _ in seen if s == "committed"]
    names = []
    for f, recipe, version, status, recheck in seen:
        if f.stat().st_mtime > limit:
            continue
        done = status == "committed" and not recheck
        superseded = any(r == recipe and v > version_key(version) for r, v in committed)
        if not (done or superseded):
            continue
        names += [g.name for g in (f, f.with_suffix(".diff")) if g.exists()]
    if not names:
        return
    unsaved = [n for n in names if git("ls-files", "--error-unmatch", "--", n).returncode
               or git("diff", "--quiet", "HEAD", "--", n).returncode]
    if unsaved:
        git("add", "--", *unsaved)
        r = git("commit", "-q", "-m", "Update reports: keep settled ones in the history", "--", *unsaved)
        if r.returncode:
            print("rotation: nothing removed, could not commit:", r.stderr.strip())
            return
    for n in names:
        os.unlink(n)
    r = git("commit", "-q", "-m", "Update reports: remove settled ones older than two weeks", "--", *names)
    if r.returncode:
        print("rotation: the removal is not committed:", r.stderr.strip())
    print("rotated:", ", ".join(names))


main()
