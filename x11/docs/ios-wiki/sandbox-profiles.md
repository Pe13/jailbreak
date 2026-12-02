# Sandbox profiles

Can a helper process confine itself (as browsers sandbox their renderers)? Measured for
Ladybird's helpers. Full investigation and matrix: `x11/docs/ladybird-sandbox-confinement.md`;
probes: `x11/linux-build/probes-ladybird-sandbox/`.

Source: first measured on the A10, iPadOS 17.6.1, 2026-08-02. Re-measured on the M1, iOS 16.6,
2026-12-02 (`jg-sbprobe4.c`, `jg-sbprobe2.c`, `jg-sblookup.c`,
`jg-sandbox-results-2026-12-02.txt`): every row of the table below reproduces, for root and
`mobile` alike. **Unverified** on the M1: CoreText under both profiles (`sbprobe3.c`), and
Ladybird's WebContent and ImageDecoder dying under `container` (needs `sbinject.c` with a
Ladybird build).

**Short version:** iOS won't compile a custom profile, and neither precompiled profile that
could fit a helper (`com.apple.WebKit.WebContent`, `container`) leaves a Linux-style helper
able to work. Reduce entitlements instead. Don't retry without reading the investigation.

## Only precompiled named profiles exist

- **Fact** (**Unverified:** no saved probe output shows the refusal): iOS refuses to compile
  SBPL, so `sandbox_init_with_parameters` takes only the names of profiles built into the OS.

## Success from `sandbox_init_with_parameters` proves nothing

- **Fact:** it returns 0 for root and `mobile` alike; whether the process can still do its
  job only shows when the job runs. A synthetic probe once "passed" `container` by looking up
  an Apple *system* service, while the real helpers look up an *app-registered* one, which
  `container` denies.
- **In code:** test confinement on the real helper (`sbinject.c` interposes
  `bootstrap_look_up` with `DYLD_INSERT_LIBRARIES`, no rebuild), not on a synthetic process.

## What the two profiles deny

| | `com.apple.WebKit.WebContent` | `container` |
|---|---|---|
| `poll`, `select`, `kevent` on descriptors made before confinement | **denied** | allowed |
| `pipe()`, `socket(AF_UNIX)`, `socket(AF_INET)` | **denied** | allowed |
| `bootstrap_look_up` of an app-registered service | **denied** | **denied** |
| `bootstrap_look_up` of an Apple system service | **denied** | allowed |
| writes to `/var/jb/tmp` | denied | denied |
| reading `/var/jb` dylibs, system frameworks, fonts; CoreText; Mach ports; threads | allowed | allowed |

So under WebContent no descriptor-based event loop can wait (Apple's own WebContent waits on
Mach messages). Under `container`, Ladybird's WebContent died allocating its paint backing
store and ImageDecoder couldn't pass Mach port descriptors.
