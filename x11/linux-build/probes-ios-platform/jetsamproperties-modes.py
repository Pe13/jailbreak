#!/usr/bin/env python3
"""jetsamproperties-modes.py: what Apple's launchd database says about a daemon's CPU mode.

launchd takes per-label settings (jetsam band, memory limits, EnergyEfficiencyMode) from
/System/Library/LaunchDaemons/com.apple.jetsamproperties.<board>.plist, not from the job's own
plist. Copy the file from the device and run this on the host:

  scp root@<ip>:/System/Library/LaunchDaemons/com.apple.jetsamproperties.J408.plist .
  python3 -I jetsamproperties-modes.py com.apple.jetsamproperties.J408.plist [label...]

Prints, per process kind (Daemon, App, ...), the EnergyEfficiencyMode values and how often
they occur, then the full entries of the labels asked for."""
import collections
import plistlib
import sys

db = plistlib.load(open(sys.argv[1], 'rb'))['Version4']
for kind, sections in db.items():
    if not isinstance(sections, dict):
        continue
    for name, entries in sections.items():
        if not isinstance(entries, dict):
            continue
        modes = collections.Counter(e['EnergyEfficiencyMode'] for e in entries.values()
                                    if isinstance(e, dict) and 'EnergyEfficiencyMode' in e)
        print(f"{kind:17} {name:9} {len(entries):4} labels  EnergyEfficiencyMode: {dict(modes) or 'none'}")
for label in sys.argv[2:]:
    for kind, sections in db.items():
        for name, entries in (sections.items() if isinstance(sections, dict) else []):
            if isinstance(entries, dict) and label in entries:
                print(f"{label}: {kind}/{name}: {entries[label]}")
