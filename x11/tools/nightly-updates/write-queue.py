#!/usr/bin/env python3
"""Write QUEUE.md: when the nightly updater last ran, and what it did not get to
(owner, 2026-12-15). Never rotated; rewritten by every run.

Usage: write-queue.py <QUEUE.md> <night> start
       write-queue.py <QUEUE.md> <night> skip <why the night did not run>
       write-queue.py <QUEUE.md> <night> end <audit.json>

"start" is written before the first agent, so a night cut off by a power-off shows as unfinished.
"end" reads left.tsv (recipe, from, to, reason) and done.tsv (recipe version) beside the audit.
The list, "Waiting since" and the dates are carried over in a comment at the end of the file.
Packages whose newest version could not be looked up are listed too.
"""
import json
import os
import re
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

out, night, mode = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
now = datetime.now().strftime("%Y-%m-%d %H:%M")
st = {"run": None, "end": None, "update": None, "missed": [], "skip": None, "seen": None, "rows": []}
if out.exists():
    m = re.search(r"^<!-- state (.*) -->$", out.read_text(), re.M)
    if m:
        st.update(json.loads(m[1]))

# Nights between the previous sign of life and this one: the timer never started.
if st["seen"] and st["seen"] < night:
    d, gap = date.fromisoformat(st["seen"]) + timedelta(1), []
    while d.isoformat() < night:
        gap.append(d.isoformat())
        d += timedelta(1)
    st["missed"] = (st["missed"] if st["skip"] else []) + gap
st["seen"] = night

if mode == "start":
    if st["skip"] and st["skip"][0] != night:
        st["missed"].append(st["skip"][0])
    st.update(run=now, end=None, skip=None)
elif mode == "skip":
    if st["skip"] and st["skip"][0] != night:
        st["missed"].append(st["skip"][0])
    st["skip"] = [night, sys.argv[4]]
else:
    audit = Path(sys.argv[4])
    since = {r[0]: r[2] for r in st["rows"]}
    st["rows"] = []
    for line in (audit.parent / "left.tsv").read_text().splitlines():
        recipe, a, b, why = line.split("\t")
        st["rows"].append([recipe, f"{a} -> {b}" if a else b, since.get(recipe, night), why])
    for r in json.load(open(audit)):
        if r["status"] in ("unknown", "track-missing"):
            recipe = os.path.basename(r["file"]).removesuffix(".mk")
            error = str(r.get("error") or r["status"]).replace("|", "/").replace("\n", " ")[:120]
            st["rows"].append([recipe, f"{r['current']} -> ?", since.get(recipe, night),
                               f"its newest version could not be looked up: {error}"])
    done = (audit.parent / "done.tsv").read_text().split("\n")[:-1]
    if done:
        st["update"] = [night, ", ".join(done)]
    st["end"] = now

t = ["# Nightly updates: last run and queue", "",
     "Written by the nightly updater; don't edit.", ""]
if st["run"]:
    t.append(f"- **Last run:** started {st['run']}, " +
             (f"ended {st['end']}." if st["end"] else
              "**not ended**: it is still running, or it was cut off (computer turned off?)."))
else:
    t.append("- **Last run:** none recorded.")
if st["update"]:
    t.append(f"- **Last updates committed:** {st['update'][1]} (night of {st['update'][0]}).")
if st["skip"]:
    t.append(f"- **The night of {st['skip'][0]} did not run:** {st['skip'][1]}.")
if st["missed"]:
    t.append(f"- **No run on:** {', '.join(sorted(set(st['missed'])))} (computer off or asleep, or "
             "nobody logged in).")
t += ["", "## Still in the queue", ""]
if st["rows"]:
    t += ["Tried again the next night, in this order. Updates that were tried have a report.", "",
          "| Package | Update | Waiting since | Why |", "|---|---|---|---|"]
    t += ["| " + " | ".join(r) + " |" for r in st["rows"]]
else:
    t.append("Nothing.")
t += ["", f"<!-- state {json.dumps(st)} -->"]
out.write_text("\n".join(t) + "\n")
