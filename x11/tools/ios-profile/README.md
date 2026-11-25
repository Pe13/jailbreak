# ios-profile

Per-process cost and a sampling profiler for the iPad (it has no `top`, `sample` or usable `spindump`).

    aarch64-apple-darwin-clang -w -O2 -isysroot ~/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 -arch arm64 xtop.c -o xtop
    ldid -Sent.xml xtop            # same for xsample; scp both to /var/jb/tmp and run as root

- `xtop <secs> [min%]`: CPU %, wakeups/s, Minstr/s per process. Compare Minstr/s: CPU % depends on the core and its clock, and an
  idle-ish desktop runs on slow E-core clocks, so 40% there can be a few % of a P core.
- `xsample <pid> <secs> [hz] > raw.txt`, then `symbolicate.py raw.txt > folded.txt` and `report.py folded.txt 40` on the host.
  Symbols come from `build_work`/`build_base`; a stripped library (ANGLE) shows its last exported symbol for everything.
