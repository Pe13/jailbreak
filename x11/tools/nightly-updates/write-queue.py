#!/usr/bin/env python3
"""Write QUEUE.md: the updates the night did not get to, and why (owner, 2026-12-15).

Usage: write-queue.py <QUEUE.md> <night> <left.tsv> <audit.json or -> [note]

left.tsv has one line per item: recipe, from, to, reason. The file is rewritten every night and
never rotated; "Waiting since" is carried over from the previous one. Packages whose newest
version could not be looked up (audit status "unknown" or "track-missing") are listed too. A
night that could not run at all passes a note and keeps the old rows.
"""
import json
import os
import re
import sys
from pathlib import Path

out, night, left, audit = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3]), sys.argv[4]
note = sys.argv[5] if len(sys.argv) > 5 else ""

old = []
if out.exists():
    for line in out.read_text().splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) == 4 and re.fullmatch(r"\d{4}-\d\d-\d\d", cells[2]):
            old.append(cells)
since = {c[0]: c[2] for c in old}

rows = []
if note:
    rows = old
else:
    for line in left.read_text().splitlines():
        recipe, a, b, why = line.split("\t")
        rows.append([recipe, f"{a} -> {b}" if a else b, since.get(recipe, night), why])
    if audit != "-":
        for r in json.load(open(audit)):
            if r["status"] in ("unknown", "track-missing"):
                recipe = os.path.basename(r["file"]).removesuffix(".mk")
                error = str(r.get("error") or r["status"]).replace("|", "/").replace("\n", " ")[:120]
                rows.append([recipe, f"{r['current']} -> ?", since.get(recipe, night),
                             f"its newest version could not be looked up: {error}"])

text = ["# Updates still in the queue", "",
        "Written by the nightly updater; don't edit. Updates it did not get to or finish, with the",
        "reason. They are tried again the next night, in this order. Tried updates have a report.",
        "", f"Last night: {night}." + (f" **It did not run: {note}**" if note else ""), ""]
if rows:
    text += ["| Package | Update | Waiting since | Why |", "|---|---|---|---|"]
    text += ["| " + " | ".join(r) + " |" for r in rows]
else:
    text.append("The queue is empty.")
out.write_text("\n".join(text) + "\n")
