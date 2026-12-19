# KCoreAddons: KSharedDataCache back on the real backend (work queue item 15, question 64)

2026-12-08, one agent. Result: **kf6-coreaddons 6.30.0+ios2**, built, installed and tested on the iPad.

## Finding

`kcoreaddons.mk` sent iOS to the no-op cache (`kshareddatacache_win.cpp`, by a sed on `src/lib/CMakeLists.txt`)
because the process was killed in `munmap`. Cause: upstream `KSDCMapping::detachFromSharedMemory`
(`src/lib/caching/ksdcmapping_p.h`) calls `::munmap(m_mapped, m_mapSize)` twice in a row (the first unchecked, the
second checked). Linux returns EINVAL for the second. iOS kills the process (probe `munmap-gap.c`, EXC_GUARD DEALLOC_GAP).
Result of the workaround: no `.kcache` files, so KImageCache users (KSvg, the Plasma theme) re-rendered everything at each start.

## Fix

Patch `x11/ports/kcoreaddons/patches/0001-ksdc-unmap-once.patch` (plus `series`) deletes the first call. The recipe
now has `DO_PATCH` and the sed is gone; version `+ios2`, changelog `build_info/kf6-coreaddons.changelog` (new).
Checked: the patch applies to a fresh 6.30.0 tarball (`patch -p1 --dry-run`), and the build log shows it applied.

Every munmap path was read, and none needs more than that one deletion:
- Detach and destructor: `m_mapped` and `m_mapSize` are cleared right after, so a later detach unmaps nothing.
- Resize in `mapSharedMemory`: one munmap of the first mapping (size as mapped), then a new mmap whose size is what `m_mapSize` and the final munmap use.
- Failure paths that throw before `m_mapped` is set (wrong cache version, mlock failure) unmap nothing and leak the mapping. Not fatal, left alone (upstream behaviour).
- A throw from the KSDCMapping constructor skips its destructor, so there is no second detach.
- Lengths that are not page multiples are rounded the same way by mmap and munmap.
- Noted, not touched: when the file's cache is larger than requested, the remap uses the requested size, so `isLockedCacheSafe()` later fails and the cache is deleted and recreated. Wasteful, never fatal.

Side effect: the deb grew from 337 KB to 493 KB because `.qm` translations are now built (host-qttools, already in the recipe); not part of this fix.

## Measurements (iPad, mobile, offscreen, 7 runs each, medians)

Test program (host-built, deleted afterwards): `KImageCache` with 16 MiB, 600 breeze SVG icons: look up, on a miss render
with QSvgRenderer at 64 px and insert. Cache file `/var/jb/var/mobile/tmp/ksdc-bench.kcache`, removed between cold runs.

| | before (+ios1, no-op) | after (+ios2) |
|---|---|---|
| empty cache ("cold") | 208.8 ms, 600 misses | 211.0 ms, 600 misses (first run ever 277 ms) |
| warm cache | 208.8 ms, 600 misses (nothing persists) | 31.5 ms, 600 hits |
| cache open | 0 ms | 1 ms |
| file | none | 16,875,616 bytes |

A warm start is 6.6 times faster; a cold one costs about the same. Not measured: a real Dolphin or System Settings first window
(no clean "first window" marker).

In the KDE session, the files are under `/var/jb/var/mobile/Library/Caches/`: `plasma_theme_default.kcache`
(16,875,616 bytes) and `kwinsession.kcache` (5,488,736 bytes); the first is rewritten on each start.

## Stress

Three rounds of `xios-device session stop`, `session kde`, then Dolphin and System Settings started and killed (SIGTERM).
Result: no new file in `/var/mobile/Library/Logs/CrashReporter/` (before and after listings compared), no jetsam log
newer than 2026-12-03, no "corrupt" or kcache message in `kde-plasma.log`, the caches kept valid and were reused, and grim shows the
panel with its icons. `kill -9` and a power cut were not tried.

Mistake to record: my first stress script killed `plasmashell` alone; the launcher then stops KWin when plasmashell exits
(`plasmashell exited (rc=0); stopping KWin`), and my apps aborted with no display (SIGABRT, the known no-display noise; 9 crash
reports of dolphin, systemsettings and plasmashell at 12:04 to 12:07). That was my script, not the cache.

All test files (bench, scripts, cache, logs) are deleted from the iPad. The bench first ran with the default path and wrote
`/var/mobile/Library/Caches/ksdc-bench.kcache` (outside /var/jb); I deleted that one at once and moved the later runs to `/var/jb`.

## Questions

1. Over SSH (no session environment) Qt resolves the cache directory to `/var/mobile/Library/Caches`; in the session it is
   `/var/jb/var/mobile/Library/Caches`. Nothing to change if every KDE process runs in the session environment. Options:
   (a) leave it; (b) none needed. Recommended: (a). Decision only if you see `.kcache` files in the system Caches.
