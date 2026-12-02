#!/usr/bin/env python3
"""cxx-tbd-symbols: list the symbols a .tbd stub exports (tbd v4), one per line.
Usage: cxx-tbd-symbols.py <file.tbd> [section]   (section: exports (default) or reexports)
Used with cxx-tbd-check.c to compare the 27.2 SDK's libc++ stub with the device's dylib."""
import re, sys
text = open(sys.argv[1]).read()
section = sys.argv[2] if len(sys.argv) > 2 else "exports"
m = re.search(r"(?ms)^%s:\n(.*?)(?=^\S|\Z)" % section, text)
body = m.group(1) if m else ""
names = set()
for block in re.findall(r"symbols:\s*\[(.*?)\]", body, re.S):
    for tok in re.findall(r"'([^']*)'|([^\s,']+)", block):
        n = tok[0] or tok[1]
        if n and not n.startswith("$ld$"):
            names.add(n)
print("\n".join(sorted(names)))
