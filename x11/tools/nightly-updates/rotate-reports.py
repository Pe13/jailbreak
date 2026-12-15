#!/usr/bin/env python3
"""Remove settled update reports older than two weeks (owner, 2026-12-15).

Usage: rotate-reports.py <reports dir> <dir for reports git doesn't have> [days]

A report is also the updater's memory that a version was tried, so age alone is not enough:
  - "Status: committed" without a "Recheck:" line is settled;
  - any other status (failed, waiting, regression, ...) is settled once a newer version of the
    same recipe is committed. Until then it stays, however old it is.
Reports committed to git are removed and the removal is committed (the text stays in the
history); others are moved to the second directory. A .diff goes with its report.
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
    reports, spare = Path(sys.argv[1]).resolve(), Path(sys.argv[2])
    limit = time.time() - int(sys.argv[3] if len(sys.argv) > 3 else 14) * 86400
    os.chdir(reports)
    seen = []
    for f in sorted(reports.glob("*-*.md")):
        text = f.read_text()
        status = re.search(r"^Status: (\S+)", text, re.M)
        if status:
            recipe, version = f.stem.rsplit("-", 1)
            seen.append((f, recipe, version, status[1], bool(re.search(r"^Recheck: ", text, re.M))))
    committed = [(r, version_key(v)) for _, r, v, s, _ in seen if s == "committed"]
    tracked, moved = [], []
    for f, recipe, version, status, recheck in seen:
        if f.stat().st_mtime > limit:
            continue
        done = status == "committed" and not recheck
        superseded = any(r == recipe and v > version_key(version) for r, v in committed)
        if not (done or superseded):
            continue
        for g in (f, f.with_suffix(".diff")):
            if not g.exists():
                continue
            in_git = git("ls-files", "--error-unmatch", "--", g.name).returncode == 0
            if in_git and git("diff", "--quiet", "HEAD", "--", g.name).returncode == 0:
                tracked.append(g.name)
            else:
                spare.mkdir(parents=True, exist_ok=True)
                g.rename(spare / g.name)
                moved.append(g.name)
    if tracked:
        for name in tracked:
            os.unlink(name)
        r = git("commit", "-q", "-m", "Update reports: remove settled ones older than two weeks",
                "--", *tracked)
        if r.returncode:
            print("rotation: the removal is not committed:", r.stderr.strip())
    if tracked or moved:
        print(f"rotated: {', '.join(tracked + moved)}")


main()
