# iOS reference wiki

What iOS really does as a porting target: the kernel, the system libraries, the SDK, and how
upstream code reacts to an iOS triple. Every fact here was measured on a device or observed
while porting, and says which. Read it before patching a port around a guess.

- How to *fix* a recurring build or runtime problem: `x11/docs/handoff/FIX_STRATEGIES.md`
  (entries link back to the facts here).
- Working rules: `x11/docs/handoff/AGENT_GUIDE.md`.

## How to use it

- **You have an error or a crash:** search the wiki for the exact text
  (`grep -rn "EXC_GUARD" x11/docs/ios-wiki`). Each fact lists the messages it produces under
  **You see**. The symptom index below covers the common ones.
- **You are about to port a subsystem** (JIT, IPC, media, GPU, a Qt or Meson project): read
  its page first. Each page starts with a **Short version** for code decisions.
- **You wonder whether an API exists or works:** `sdk-availability.md`, then the topic page.
  If it isn't there, write a probe (below) rather than trusting the SDK header.

## Symptom index

| You see | Page |
|---|---|
| `'xlocale.h'`, `'byteswap.h'`, `'threads.h'`, `'uchar.h'` or `'memory_resource'` not found; `no member named 'format'` / `'contains'` / `'fold_left'` in `std` | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| `no member named 'par'` in `std::execution`; `no member named 'current_zone'` / `'zoned_time'` in `std::chrono` | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| `is only available on iOS 17.0 or newer`, `is unavailable: not available on iOS` | [sdk-availability.md](sdk-availability.md) |
| `kIOMasterPortDefault` is unavailable | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| Some icon or text glyphs render blank with cairo-ft (cairo 1.16) | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| No temperature, GPU load or CPU frequency for a system monitor | [libsystem-and-frameworks.md](libsystem-and-frameworks.md) |
| build_base headers break a newer SDK (`time.h:198`) | [sdk-availability.md](sdk-availability.md) |
| `ld: undefined symbol` that a Linux link resolves transitively; `aliases are not supported on darwin`; `unknown option: --version-script` | [linking-and-dyld.md](linking-and-dyld.md) |
| `dyld: Library not loaded: @rpath/...` | [linking-and-dyld.md](linking-and-dyld.md) |
| ``Option `-stack_size' is not yet implemented``; `lld does not support linking for platform iOS`; a tweak needs `oldabi` | [linking-and-dyld.md](linking-and-dyld.md) |
| `dyld: Symbol not found` for a program that linked cleanly | [sdk-availability.md](sdk-availability.md) |
| Linux code takes the macOS branch: undefined `osx_*`, AppKit, AVAudioSession, `UIView` | [apple-target-in-upstream-code.md](apple-target-in-upstream-code.md) |
| A KDE tool "doesn't exist" (`.app` bundle), settings apply only after restart, no `.desktop` file installed | [apple-target-in-upstream-code.md](apple-target-in-upstream-code.md) |
| Crash in `QRhi::updateSwapChainProxyData` / `objc_msgSend` on the first frame (Qt picked Metal) | [apple-target-in-upstream-code.md](apple-target-in-upstream-code.md) |
| `EGL_NO_DISPLAY`, `EGL not available`, `Failed to create RHI`, hang in `glClientWaitSync`, null `drmDevice()` | [gpu-and-egl.md](gpu-and-egl.md) |
| `IOSurfaceLookup` returns NULL in another process; `Failed to look up MacIOSurface` | [gpu-and-egl.md](gpu-and-egl.md) |
| SIGBUS on the first instruction of JIT code; `MAP_JIT` gives EINVAL; SIGBUS in a libffi closure | [jit-memory.md](jit-memory.md) |
| SIGBUS where Linux gives SIGSEGV; setting up a Mach exception handler | [signals-and-exceptions.md](signals-and-exceptions.md) |
| `Killed: 9` running a binary you just copied over the old one (`scp`, `cp`) | [platform-basics.md](platform-basics.md) |
| Killed with `EXC_GUARD` `ILLEGAL_MOVE` (a thread port in a message) | [processes-and-ipc.md](processes-and-ipc.md) |
| A function "missing on iOS" (`fork`, `wordexp`, `pipe2`, `thrd_create`, ...); a framework "not on iOS"; SIGSYS from `shmget` | [libsystem-and-frameworks.md](libsystem-and-frameworks.md) |
| `dyld: Symbol not found: __ZNSt3__13pmr...`; `'to_chars' is unavailable: introduced in iOS 16.3` | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| `posix_spawn failed: No such file or directory` / `Operation not permitted` for a script; child exits 127 | [processes-and-ipc.md](processes-and-ipc.md) |
| A command run by a program (filter, pager, compressor, `popen()`) gives empty output and no error | [filesystem-and-users.md](filesystem-and-users.md) |
| `KERN_INVALID_CAPABILITY` moving a thread port; child dies sending its task port | [processes-and-ipc.md](processes-and-ipc.md) |
| `socket()` gives EPROTONOSUPPORT with `SOCK_CLOEXEC`; `sem_init` gives ENOSYS | [processes-and-ipc.md](processes-and-ipc.md), [platform-basics.md](platform-basics.md) |
| `/proc/<pid>/cwd` missing; a new terminal window opens in the home folder instead of the shell's | [processes-and-ipc.md](processes-and-ipc.md) |
| FreeType error 1 and SQLite error 14 together (too many open files) | [platform-basics.md](platform-basics.md) |
| `mobile` can't replace a file root left in `/var/jb/tmp`; a test binary is killed (exit 137); socket path too long | [filesystem-and-users.md](filesystem-and-users.md) |
| Caches under `/var/jb` only grow; an uninstalled program's cache stays | [filesystem-and-users.md](filesystem-and-users.md) |
| A file watcher never sees `IN_CLOSE_WRITE`, `IN_OPEN` or `IN_ACCESS` (inotify on kqueue) | [filesystem-and-users.md](filesystem-and-users.md) |
| A helper can't open `/proc/self/fd/3`, `/dev/fd/3` or `/proc/self/exe`; `undeclared identifier 'O_PATH'` | [filesystem-and-users.md](filesystem-and-users.md) |
| `setrlimit(RLIMIT_DATA)` / `ulimit -d` fails `EINVAL`; a helper dies before `exec` | [platform-basics.md](platform-basics.md) |
| Opening a file finds no application; `gio mime` has no default | [platform-basics.md](platform-basics.md) |
| `newlocale`/`setlocale` NULL for `C.UTF-8` or `en_US.UTF-8` | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| `std::filesystem::equivalent` gives `not_supported` for a missing file | [c-and-cxx-libraries.md](c-and-cxx-libraries.md) |
| GLib file times end in `:0` nanoseconds; etags never match `stat()` | [filesystem-and-users.md](filesystem-and-users.md) |
| `EXC_BAD_ACCESS` in `CFErrorGetCode` from a MobileWiFi scan or associate callback (`_wifi_manager_client_dispatch_scan_results`); `WiFiDeviceClientScanAsync called 0.00s ago, rejecting` | [libsystem-and-frameworks.md](libsystem-and-frameworks.md) |
| MobileWiFi lists no devices, `BluetoothManager` not available; `WiFiManagerClientSetPower` does nothing | [libsystem-and-frameworks.md](libsystem-and-frameworks.md) |
| `-12906` (`kVTCouldNotFindVideoDecoderErr`) for VP9; `-12900` asking whether decode is in hardware | [videotoolbox.md](videotoolbox.md) |
| "Allow Paste" for every copy; `pbpaste` prints `(null)`; `pasteboard name ... is not valid` | [pasteboard.md](pasteboard.md) |
| A sandboxed helper can't `poll`/`kevent` or look up its app's Mach service | [sandbox-profiles.md](sandbox-profiles.md) |
| A program is much slower in a desktop terminal or iGhostVT than over SSH (more user time); `make -j8` doesn't use the performance cores | [cpu-cores.md](cpu-cores.md) |

## Pages

| Page | What it covers |
|---|---|
| [platform-basics.md](platform-basics.md) | Limits (open files, stacks, memory rlimits), what Linux subsystems don't exist, ptys, semaphores, the MIME cache |
| [libsystem-and-frameworks.md](libsystem-and-frameworks.md) | Which libSystem functions and frameworks exist and work, against what the SDK says, MobileWiFi and BluetoothManager entitlements |
| [filesystem-and-users.md](filesystem-and-users.md) | The `/var/jb` prefix, no `/bin/sh`, `/var/jb/tmp`, root versus `mobile`, caches iOS doesn't purge, file-watch events, nanosecond file times, no `/dev/fd`, no `O_PATH` |
| [apple-target-in-upstream-code.md](apple-target-in-upstream-code.md) | How macros, CMake, Meson, ECM and Qt treat an iOS target, and what that breaks |
| [sdk-availability.md](sdk-availability.md) | The SDKs in use, wrong availability annotations, header gaps, how the SDK is patched |
| [c-and-cxx-libraries.md](c-and-cxx-libraries.md) | libc and libc++ gaps of the iOS 16 SDKs, the `UTF-8` locale |
| [linking-and-dyld.md](linking-and-dyld.md) | ld64 versus GNU ld, lld's gaps, current-ABI arm64e, `@rpath`, `DYLD_LIBRARY_PATH`, apt versus dyld, tools |
| [gpu-and-egl.md](gpu-and-egl.md) | GPU through ANGLE (Metal) and IOSurface: no DRM, no dmabuf, fences, entitlements |
| [jit-memory.md](jit-memory.md) | Executable memory for JITs: W^X flips, dual mapping, RWX, `MAP_JIT`, code remapping, decommit |
| [signals-and-exceptions.md](signals-and-exceptions.md) | POSIX signals for faults and traps, Mach exception ports (EXC_GUARD) |
| [processes-and-ipc.md](processes-and-ipc.md) | `posix_spawn`, scripts, task ports, immovable ports, sockets, shared memory |
| [videotoolbox.md](videotoolbox.md) | Hardware video decode: codecs, the VP9 entitlement, hardware-selection keys |
| [pasteboard.md](pasteboard.md) | Reading and writing the iOS pasteboard from the app and from tools |
| [sandbox-profiles.md](sandbox-profiles.md) | What named sandbox profiles allow a helper process |
| [cpu-cores.md](cpu-cores.md) | Performance and efficiency cores: launchd's efficient mode for daemons and their children, QoS clamps, processes started by apps |

## Writing a fact

Each fact is a `##` or `###` heading that states it ("`MAP_JIT` is refused"), then:

- **You see:** the exact error text, crash signature or behaviour, so a search finds it.
- **Fact:** what iOS (or the SDK, or the upstream build system) does, and why if known.
- **Source:** where it was measured: device, iOS version, date, and the probe or log. If it
  was only inferred, or seen once in one port, say so.
- **In code:** what to do, the fix strategy that applies (`FIX_STRATEGIES` 8.n) and the
  patches that rely on the fact.

Fields that would be empty are left out. Tables are fine for matrices (one row per case).

### Evidence (owner's rule, 2026-12-02)

Every statement that something works, fails, exists or is missing must link the evidence
that shows it, of one of these kinds:

- **Device probe** (required for runtime behaviour): a program in
  `x11/linux-build/probes-ios-platform/` and its saved output, named in **Source**
  (`jitmodes.c`, `jitmodes-results-2026-12-01.txt`).
- **Build probe** (for SDK and toolchain facts): a small compile or link test against the
  named SDK, kept in the same directory with its output.
- **Source citation** (for how upstream code or build systems behave): file and line in the
  upstream tree or our port patch.

Anything else is a **speculation** and must be marked as such: start the line with
**Unverified:** and say what would check it. A port "worked after the fix" is not evidence for
the reason given; it is an observation, and says so.

### Adding to the wiki needs the owner's approval

Don't add or change a fact directly. Write the probe, save its output, and propose the
fact (wording, evidence link) to the owner; add it after approval. Corrections of a fact found
wrong follow the same route, and name the patches that relied on it.

- **Probes live in the repo**, small and self-contained, with their saved output next to them:
  `x11/linux-build/probes-ios-platform/` (README there: how to build, sign and run one). Older
  probe sets: `probes-bun-jit/`, `probes-ladybird-sandbox/`, `probes-qv4-jit/`. Run them as
  `mobile` from `/var/jb/var/mobile/tmp` and delete the binaries afterwards (guide section 9).
- **When a belief turns out wrong, say so**, with the patches that relied on it. Wrong
  beliefs survive in patches for years.
- **One topic per page**; link pages to each other. New page: add it to both tables above.
- Results can differ by device, iOS version and jailbreak. Note the setup; don't generalise
  from one device without saying so.

## Setups the measurements come from

Unless a fact says otherwise: the owner's iPad, **iPad13,16 (M1), iOS 16.6** (Darwin 22.6.0),
Dopamine (rootless, `/var/jb`). Dopamine marks every binary under `/var/jb` as a platform
binary, even ad hoc signed with no entitlements, and that changes what a process may do (see
`jit-memory.md`). Every probe also runs with Dopamine's hooks loaded (`systemhook.dylib`, which
for example brings in `forkfix.dylib` on `fork`): a result says what works *under Dopamine*,
which is where everything we ship runs, not necessarily on a stock device.

A function that exists but fails isn't "doesn't work" until the probe has also been run with
candidate entitlements (the ones Apple's own users of it have: `ldid -e` on their binaries,
`com.apple.*` strings in the framework) and as root. VP9 decoding was exactly such a case.

Older measurements come from the original creator's **iPad7,12 (A10), iPadOS 17.6.1**,
Dopamine, and are marked "A10".

## Related documents

- `x11/docs/ios-platform-features.md`: a survey of platform APIs (display pacing, MetalFX,
  sandbox profiles, jetsam), A10. Code comments cite its section numbers, so it stays where it
  is.
- `x11/docs/mozjs-jit-plan.md`, `x11/docs/opencode-bun-spike.md`: JIT work for SpiderMonkey
  and Bun, with their own measurements.
- `x11/docs/qtwayland-angle-iosurface.md`: how Qt draws through ANGLE and IOSurface.
- `x11/docs/ladybird-sandbox-confinement.md`: the full sandbox-profile investigation.
