# iOS platform probes

Small programs that measure what iOS really does, so ports don't rely on SDK headers or on
guesses. The facts they establish are written up, with what to do in code, in the iOS
reference wiki (`x11/docs/ios-wiki/`); this README says how each probe works and holds its
raw results (`*-results-<date>.txt` next to each source).

| Probe | Measures | Wiki page |
|---|---|---|
| `taskport.c` (+ `build.sh`, `run-all.sh`) | getting another process's task port; moving Mach rights | `processes-and-ipc.md` |
| `proc-pidinfo-cwd.c` | another process's working directory through `proc_pidinfo` (no `/proc`) | `processes-and-ipc.md` |
| `vtkeys.c`, `jg-vt.c` | VideoToolbox keys, codecs, the VP9 entitlement | `videotoolbox.md`, `sdk-availability.md` |
| `sysapis.c`, `jg-sdkapis.c` | system calls and libSystem symbols the SDK hides or omits | `sdk-availability.md`, `processes-and-ipc.md` |
| `libc-symbols.c`, `libc-headers-checks.sh` | C11 threads/uchar, byteswap, iconv, UUID, locales, semaphores, IOKit main port | `c-and-cxx-libraries.md`, `libsystem-and-frameworks.md` |
| `ports-libc.c`, `ports-frameworks.c` | functions and frameworks that port patches treat as missing | `libsystem-and-frameworks.md` |
| `ent-present-failing.c` | the same failing functions rerun with candidate entitlements and as root | `libsystem-and-frameworks.md` |
| `cxx-build-probe.sh`, `cxx-header-features.cpp`, `cxx-runtime-symbols.cpp` | libc++: header-only versus runtime, `std::pmr`, `to_chars` | `c-and-cxx-libraries.md` |
| `any-cast-dylib.cpp` | `std::any_cast<T *>` across dylibs when `T` is incomplete (a Wayland protocol struct): fails unless the storing image compares type names (results 2026-12-06) | `c-and-cxx-libraries.md` (proposed, O3) |
| `cxx-tbd-symbols.py`, `cxx-tbd-check.c` | every symbol an SDK stub (`.tbd`) exports, looked up on the device | `sdk-availability.md` |
| `cxx-pmr-link.sh` (host) | where a `std::pmr` program fails, by SDK, before and after `ios-sdk` 0003 | `sdk-availability.md`, `c-and-cxx-libraries.md` |
| `sys-limits.c` | open files, stacks, semaphores, ptys, `fork`, absent Linux paths | `platform-basics.md`, `processes-and-ipc.md` |
| `sys-spawn.c` | `#!` scripts with and without libiosexec, `system()`, rpath | `filesystem-and-users.md` |
| `popen.c` | `popen()` without `/bin/sh`, with and without libiosexec, as mobile and root: a stream at end of file, 127 only from `pclose()` (results 2026-12-18) | `filesystem-and-users.md` |
| `sys-fs.c` | prefix, read-only root, sticky `/var/jb/tmp`, binaries killed in `/var/jb/tmp` | `filesystem-and-users.md` |
| `sys-dyld.c`, `sys-dyld-run.sh` | `DYLD_LIBRARY_PATH`, `DYLD_INSERT_LIBRARIES` | `linking-and-dyld.md` |
| `sys-link.sh` (host) | ld64 versus GNU ld/lld on undefined symbols | `linking-and-dyld.md` |
| `lld-macho-gaps.sh` (host) | `-stack_size` and `-r` with cctools ld64, upstream lld and the Apple fork's lld (results 2026-12-21) | `linking-and-dyld.md` |
| `arm64e-current-abi-tweak.m`, `arm64e-current-abi-run.sh`, `arm64e-current-abi-regions.c` | a current-ABI (USR00) tweak built on Linux, in SpringBoard with ElleKit's OldABI.dylib moved aside (results 2026-12-21) | `linking-and-dyld.md` |
| `sys-exc.c` | own Mach exception ports; thread ports in messages | `signals-and-exceptions.md`, `processes-and-ipc.md` |
| `machtrap.c` | Firefox's Mach trap route: handler rewrites the faulting thread's PC | `signals-and-exceptions.md` |
| `sys-ipc.c` | socket flags, `shm_open` across processes | `processes-and-ipc.md` |
| `unix-dgram.c` | AF_UNIX datagram socketpairs: no SOCK_SEQPACKET, 2048-byte send limit, ENOBUFS when full, no wake-up on peer close (WebKitGTK IPC; results 2026-12-06) | `processes-and-ipc.md` (proposed, O2) |
| `shm-map-private.c` | a POSIX shm descriptor cannot be mapped `MAP_PRIVATE` (EINVAL, read-only or read-write fd) and `write(2)` on it fails ENXIO even after `ftruncate`; an unlinked regular file maps `MAP_PRIVATE` fine. Wayland keymap fds must be mappable MAP_PRIVATE (niri/Smithay keymap fix; results 2026-12-08) | `processes-and-ipc.md` |
| `eventfd-xproc.c` | a one-descriptor eventfd stand-in that crosses processes (a FIFO opened O_RDWR, unlinked: works, 8 KB = 1024 wake-ups before EAGAIN, kqueue sees the peer's write); kqueue descriptors can't be sent (`sendmsg` EINVAL); a second `ftruncate` on a `shm_open` descriptor fails EINVAL (PipeWire port; results 2026-12-08) | `processes-and-ipc.md` |
| `inotify-kqueue.c` | what libinotify-kqueue's configure measures at run time (NOTE_EXTEND on a parent when a file moves in/out: no) and which EVFILT_VNODE flags XNU reports per action (write gives WRITE\|EXTEND, read/open/close give nothing, a directory gets WRITE for create/delete/rename; `O_EVTONLY` and `O_SYMLINK` work); the library's upstream suite on the device: `libinotify-kqueue-tests-results-2026-12-09.txt` (239 pass, 0 fail, 20 skipped; results 2026-12-09) | `processes-and-ipc.md` (proposed, niri-noctalia.md question 12) |
| `rlimit-data.c` | `setrlimit` of `RLIMIT_DATA`, `RLIMIT_AS` (= `RLIMIT_RSS`) and `RLIMIT_STACK`: any cap below the process's virtual size (about 425 GiB) fails `EINVAL`, as mobile and as root; 1 TiB and `RLIM_INFINITY` work (Luciole helpers; results 2026-12-10) | `platform-basics.md` |
| `utf8-locale.c` | which locale names `newlocale`/`setlocale` accept for UTF-8: only `UTF-8` (`/usr/share/locale/UTF-8` is the only locale directory); `C.UTF-8`, `en_US.UTF-8` and friends return NULL (Luciole archives; results 2026-12-10) | `c-and-cxx-libraries.md` |
| `wifi-bt.c` (+ `wifi-bt-ent.xml`) | the iPad's own Wi-Fi (private MobileWiFi.framework) and Bluetooth (BluetoothManager.framework) from a fakesigned process: with `com.apple.wifi.manager-access`, as root or mobile, power state, current network, known networks, scan and rejoin work, and the power switch is the manager property `AllowEnable` (`WiFiManagerClientSetPower` does nothing); with `com.apple.bluetooth.system`, power on/off, paired and connected devices and discovery work; without them nothing is returned, even as root (Noctalia Wi-Fi/Bluetooth bridge, niri-noctalia.md question 22; results 2026-12-09); joining a new WPA network (`WiFiNetworkSetPassword` + `WiFiDeviceClientAssociateAsync`) works but is not remembered until `WiFiManagerClientAddNetwork`, and `WiFiManagerClientRemoveNetwork` forgets one (test network and password from the environment only; `wifi-join-results-2026-12-10.txt`) | (none yet; proposed in niri-noctalia.md) |
| `wifi-scan-error.c` (signed with `wifi-bt-ent.xml`) | the error argument of MobileWiFi's `WiFiDeviceClientScanAsync` callback: a plain integer (0, or 37 = `EALREADY` for overlapping scans on one client, with NULL results), never a heap pointer, so not the `CFErrorRef` the community header and `xios-nm-bridge` assumed (it crashed in `CFErrorGetCode`); a call within 0.1 s of the previous one is refused and never called back (results 2026-12-13) | `libsystem-and-frameworks.md` |
| `darwin-fd-handles.c` | Darwin stand-ins for Linux file handles (Luciole port): `O_RDONLY\|O_SYMLINK` pins an item like `O_PATH\|O_NOFOLLOW` (a symlink itself), `O_SYMLINK\|O_NOFOLLOW` fails ELOOP, an `O_EVTONLY` directory cannot be used to create inside it, unreadable items cannot be opened; `F_GETPATH` works on all of them; `renameatx_np` `RENAME_EXCL`/`RENAME_SWAP` and `fclonefileat` (new names only) work on APFS; **no `/dev/fd` on iOS** (results 2026-12-09) | (none yet; proposed in niri-noctalia.md question 27) |
| `sysmon-darwin.c` | where a system monitor gets CPU, memory, swap, load, network, disk, temperature and GPU figures on iOS: `host_processor_info`, `host_statistics64` + `hw.memsize`, `vm.swapusage`, `getloadavg`, `NET_RT_IFLIST2` (64-bit counters), `getmntinfo`, 40 IOHID temperature sensors (usage page 0xff00/5; "PMU tdieN" die sensors rise from 35 to 55 °C under load), the GPU's `PerformanceStatistics` (`IOGPU` service; `IOAccelerator` matches nothing) all work as mobile with no entitlements; no CPU frequency sysctl (Noctalia system monitor; results 2026-12-10) | (none yet; Noctalia port patch 0008) |
| `inplace-overwrite.sh` | a signed executable rewritten in place (same inode) is killed at its next exec while a process still runs the old file; after that process exits, or with a new inode, it runs (results 2026-12-10) | `platform-basics.md` |
| `cache-delete-paths.sh` | the paths built into iOS's CacheDelete programs: no mention of `/var/jb` or Preboot (read-only, forces no purge; results 2026-12-17) | `filesystem-and-users.md` |
| `hid-keys.c` (+ `hid-keys-ent.xml`) | hardware keyboards: what each key sends (HID monitor client, after the keyboard's remaps), the remap properties on the service, live `UserKeyMapping`, and Settings' `ModifierKeysRemapping`, which iOS applies at connect to any key, not only modifiers (Logitech Combo Touch Home -> Esc, Lock -> Delete Forward; results 2026-12-11) | (none yet; `handoff/keyboard.md`) |
| `cpu-cluster.c`, `cpu-cluster-contexts.sh` | which kind of core a process runs on (its cycles per CPU second: 3.2 GHz performance, 2.06 GHz efficiency on the M1), from SSH, QoS clamps, launchd jobs with various plist keys and labels, 8 at once, a niri session (results 2026-12-21) | `cpu-cores.md` |
| `jetsamproperties-modes.py` (host) | the `EnergyEfficiencyMode` entries in launchd's per-label database (results 2026-12-21) | `cpu-cores.md` |
| `app-child-cluster.c`, `app-child-cluster.sh`, `app-child-cluster-run.sh` | processes started by an app (loaded into the Xios app with opainject): cores in front, in the background, and after the app is killed (results 2026-12-21) | `cpu-cores.md` |
| `launchd-submit-jpi.c`, `launchd-submit-jpi.sh` | `_JetsamPropertiesIdentifier` on a job submitted with `SMJobSubmit` (results 2026-12-21) | `cpu-cores.md` |
| `running-process-class.c` | which scheduling classes can be put on a running process: Darwin background, task roles, thread QoS (results 2026-12-21) | `cpu-cores.md` |
| `busy-vs-light.c` | which kind of core a busy and a light thread get, alone, in one process and in two, over SSH and under `ioscd` (results 2026-12-21) | `cpu-cores.md` |
| `sigtrap.c` | catching faults and traps with POSIX signals | `signals-and-exceptions.md` |
| `jitmodes.c`, `jg-rwx-exec.c`, `jg-alias-order.c` | ways to get executable memory for a JIT | `jit-memory.md` |
| `jitmem.c` | committing and decommitting JIT pages (results: `jitmem-decommit-results-2026-12-01.txt`) | `jit-memory.md` |
| `jg-remap-lib.c` | remapping signed code (libffi) | `jit-memory.md` |
| `jg-addrspace.c` | address-space limit, with and without the extended-addressing entitlement | `jit-memory.md` |
| `jg-egl.c`, `ent-egl-wayland.c` | what the ANGLE display needs; two displays in one process | `gpu-and-egl.md` |
| `egl-noquery.c` | whether `eglQueryString(EGL_NO_DISPLAY, ...)` before the first display spoils ANGLE-Metal display creation (it does not; results 2026-12-06) | `gpu-and-egl.md` |
| `gles-framework-bind.c` | whether GL calls bound to Apple's `OpenGLES.framework` reach a current ANGLE context (they do not: silent no-ops; results 2026-12-06) | `gpu-and-egl.md` (proposed, O3) |
| `gles-border-clamp.c` | whether ANGLE-Metal offers texture border clamp (`GL_CLAMP_TO_BORDER`), which glamor uses for Render's RepeatNone (it does not: GL_INVALID_ENUM, the wrap stays GL_REPEAT; results 2026-12-06) | `gpu-and-egl.md` (proposed, O11) |
| `munmap-gap.c` | `munmap` of a range that is already unmapped or covers a gap (KSharedDataCache unmaps twice): SIGKILL, EXC_GUARD `DEALLOC_GAP`, for anonymous and MAP_SHARED mappings (results 2026-12-06) | `signals-and-exceptions.md` (proposed, O12) |
| `reaper-apis.c` | what Ladybird's macOS ProcessReaper needs, on a child: `task_name_for_pid`, `TASK_AUDIT_TOKEN`, `audit_token_to_pid`, `proc_pidpath_audittoken`, `EVFILT_PROC`/`NOTE_EXIT` (all work as mobile and root), and whether a child outlives its parent's SIGKILL (it does, reparented to launchd; results 2026-12-07) | `processes-and-ipc.md` (proposed, O10) |
| `iosurface-lookup.c` | sharing an IOSurface between processes: by ID (`IOSurfaceLookup`) or by Mach port | `gpu-and-egl.md` |
| `jg-sbprobe4.c`, `jg-sbprobe2.c`, `jg-sblookup.c` | sandbox profiles (copies of `probes-ladybird-sandbox`) | `sandbox-profiles.md` |
| `jg-macros.c` (build probe) | Apple target macros and SDK contents | `apple-target-in-upstream-code.md` |

The `*.xml` files are the entitlement sets the probes were signed with (named after the probe).
Each source's header comment says how to build, sign and run it; `build.sh` builds only
`taskport.c`.

**Entitlement names in results:** "fx" means different files in different probes: in the
`taskport` results it is `iosc-gpu-client-ent.xml`, in `vtkeys` results `firefox-ent.xml`.
New probes name the xml file instead.

**Building:** don't put `build_base/.../usr/include` on the include path ahead of the SDK; it
holds 16.4-era copies of system headers that shadow the SDK's (`sdk-availability.md`). Add it
after the SDK, only for the third-party headers you need, or declare those functions yourself.

**Adding a probe:** one self-contained `.c` file printing one line per case (what was tried,
the result, errno). Build it with the cctools clang and the SDK the port uses, sign it with
the entitlements of the program the fact is for, run it as `mobile` from
`/var/jb/var/mobile/tmp`, delete the binaries afterwards, and save the output here as
`<probe>-results-<date>.txt`. Then add the fact to the wiki.

## Task ports (`taskport.c`)

Written for the Firefox port's IPC blocker ([`../../docs/handoff/firefox.md`](../../docs/handoff/firefox.md):
Mach rights over the socket channel). Firefox on Darwin passes shared memory and semaphores
as Mach send rights, and over socket channels the parent moves them using each child's task
port. macOS gets that port from the child through a `bootstrap_check_in` service, which iOS
launchd refuses. `taskport.c` tries the other ways to get it and then runs Firefox's own
broker operations with it:

| Mode | How the parent gets the child's task port | Entitlement |
|---|---|---|
| `handoff-bootstrap` | the child's bootstrap port is the parent's at spawn (`posix_spawnattr_setspecialport_np`); the child sends `mach_task_self()` and gets the real one back | none |
| `handoff-exc` | the same through an exception port (`posix_spawnattr_setexceptionports_np`), so the child's startup lookups don't reach the parent | none |
| `tfp` | `task_for_pid()` | the matrix below |

Then, with the task port: a memory entry parent → child (`BrokerTransferSendRight`, both
sides write), a semaphore parent → child (`CrossProcessSemaphore_mach`), and a memory entry
child → parent (`BrokerExtractSendRight`).

Signed copies (`build.sh`): `plain` (no entitlements), `fx` (Firefox's current
`iosc-gpu-client-ent.xml`, which already has `get-task-allow`), `tfp` (+`task_for_pid-allow`),
`stp` (+`com.apple.system-task-ports`, `.control`). `run-all.sh` runs the matrix.

**Reading the result.** The first passing row picks the route. A `handoff-*` pass means macOS's
model works with no new entitlement: patch Firefox to hand over the task port at spawn.
`tfp` passing only with `fx` children and the `tfp` parent is a small cost (Firefox's own
processes). If only `stp` passes, don't ship that: a compromised parent could control every
process on the device. Do the socket-only route (`shm_open` + descriptors) instead.

```sh
x11/linux-build/probes-ios-platform/build.sh            # -> probes-ios-platform/out/
ssh root@<ip> mkdir -p /var/jb/var/mobile/tmp/fxipc
scp x11/linux-build/probes-ios-platform/out/* root@<ip>:/var/jb/var/mobile/tmp/fxipc/
ssh root@<ip> su mobile -c /var/jb/var/mobile/tmp/fxipc/run-all.sh   # as mobile, as Firefox runs
ssh root@<ip> rm -rf /var/jb/var/mobile/tmp/fxipc
```

Run it as `mobile`: as root, `task_for_pid` rules differ from what Firefox will meet.
### Results (iPad, iOS 16.6, Dopamine, 2026-12-01)

Full output in `taskport-results-2026-12-01.txt`. Dopamine marks every `/var/jb` binary as a
platform binary (`cs flags ... platform-binary`, even ad hoc with no entitlements).

| Parent | Child | Mode | Result |
|---|---|---|---|
| plain | plain | handoff-bootstrap | FAIL: the child dies before its message arrives |
| plain/fx | plain/fx | handoff-exc | FAIL: the child reads the carrier port, then dies sending `mach_task_self()` (crash report written) |
| plain | plain | tfp | FAIL: `task_for_pid` returns KERN_FAILURE |
| fx | fx | tfp | **PASS**, all three broker operations |
| tfp | fx / plain | tfp | PASS |
| stp | fx / plain | tfp | PASS |

`task_for_pid` works when the child has `get-task-allow` or the parent has
`task_for_pid-allow`. Firefox is already signed with `iosc-gpu-client-ent.xml`, which gives
every process `get-task-allow`, so **macOS's broker works with no new entitlement**: the parent
calls `task_for_pid` on the child after spawning it. `system-task-ports` is never needed. A
process can't send its own task port on iOS 16, so macOS's own handoff can't be copied.

## VideoToolbox hardware-selection keys on iOS 16 (`vtkeys.c`)

The SDK declares VideoToolbox's hardware-selection keys from iOS 17 (the encoder's from 17.4).
`vtkeys` looks each one up with `dlsym`, prints its value, and uses it: VP9 and H.264 decoder
sessions with no specification, `EnableHardwareAcceleratedVideoDecoder` and
`RequireHardwareAcceleratedVideoDecoder`, the `UsingHardwareAccelerated*` properties, and an
H.264 encoder session likewise. Build and run it like `taskport` (no script):

```sh
CC=/home/pi/cctools/bin/aarch64-apple-darwin-clang
$CC -arch arm64 -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 -O2 \
    vtkeys.c -o out/vtkeys-fx -framework VideoToolbox -framework CoreMedia -framework CoreFoundation
cp out/vtkeys-fx out/vtkeys-gpu
ldid -S../build_info/firefox-ent.xml out/vtkeys-fx
ldid -S../build_info/iosc-gpu-client-ent.xml out/vtkeys-gpu
```

Copy both to `/var/jb/var/mobile/tmp`, run them as `mobile`, delete them afterwards.

### Results (iPad, iOS 16.6, 2026-12-01; `vtkeys-results-2026-12-01.txt`)

- All seven constants are exported, with the same values as on iOS 17: the decoder and encoder
  `Enable`/`RequireHardwareAccelerated*` specifications, both `UsingHardwareAccelerated*`
  properties, `EnableLowLatencyRateControl`. They are missing only from the iOS 16 headers.
- Decoder sessions for VP9 and H.264 open with `RequireHardwareAcceleratedVideoDecoder`
  (VideoToolbox refuses it when no hardware decoder takes the format), so both decode in
  hardware.
- `UsingHardwareAcceleratedVideoDecoder` is not answered on a decoder session (-12900,
  `kVTPropertyNotSupportedErr`); `UsingHardwareAcceleratedVideoEncoder` is (`true`, H.264).
- `VTRegisterSupplementalVideoDecoderIfAvailable` is absent.
- `VTIsHardwareDecodeSupported`: H.264 and HEVC yes, AV1 no; VP9 yes only with
  `com.apple.coremedia.allow-alternate-video-decoder-selection` (`firefox-ent.xml`). Without
  it a VP9 session fails with -12906 (`kVTCouldNotFindVideoDecoderErr`).

What Firefox's patch 0015 does with this: see `docs/handoff/firefox.md`.

## System APIs the port treated as missing (`sysapis.c`)

Looks up with `dlsym` and uses what patches 0004, 0005, 0010 and 0012 assumed iOS lacks:
`posix_spawn_file_actions_addchdir_np` (spawns `pwd` in `/var/jb/usr`),
`responsibility_spawnattrs_setdisclaim`, `accept4`, `socket()` with `SOCK_CLOEXEC`,
`MAP_JIT` and the `pthread_jit_*` W^X functions (writes and runs `mov w0, #42; ret`). Built
like `vtkeys` (no extra frameworks); one copy signed with `firefox-ent.xml`, one with
`dynamic-codesigning` added (`out/dcs.xml`).

### Results (iPad, iOS 16.6, 2026-12-01; `sysapis-results-2026-12-01.txt`)

- `posix_spawn_file_actions_addchdir_np`: **present** (libsystem_kernel) and works, though
  both the 16.4 and the 27.2 SDK mark it unavailable on iOS. Patch 0010 had made a launch with
  a working directory fail with ENOTSUP; the SDK is patched instead (`x11/ports/ios-sdk` 0002).
- `responsibility_spawnattrs_setdisclaim`: absent. Patch 0010 keeps it to macOS: right.
- `accept4`: absent; `socket()` rejects `SOCK_CLOEXEC` (Linux's 0x80000 and the 0x10000000
  compat value) with errno 43 (EPROTONOSUPPORT). Patch 0005's fcntl emulation: right.
- `pthread_jit_write_protect_np`, `_supported_np`, `pthread_jit_write_with_callback_np`:
  absent. `MAP_JIT` fails with EINVAL with or without `dynamic-codesigning`. Patches 0004 and
  0012 (no fast W^X, mprotect JIT): right. (`be_memory_inline_jit_restrict_*` are inline
  functions in BrowserEngineCore's header, which this SDK doesn't ship.)

## Catching faults with POSIX signals (`sigtrap.c`)

Patch 0012 turned WebAssembly off: Darwin's wasm trap handler uses per-thread Mach exception
ports, which iOS forbids a process to set on itself (EXC_GUARD). Firefox's Linux path uses
`sigaction` instead. `sigtrap` installs SIGSEGV/SIGBUS/SIGTRAP/SIGILL handlers as Firefox does
(`SA_SIGINFO | SA_NODEFER | SA_ONSTACK`, alternate stack), faults, and resumes by moving the PC
in the `ucontext`. Built like `vtkeys`; signed with `firefox-ent.xml`.

### Results (iPad, iOS 16.6, 2026-12-01; `sigtrap-results-2026-12-01.txt`)

- A load from a `PROT_NONE` page raises **SIGBUS** (not SIGSEGV, as on Linux) with the right
  fault address; `brk` raises SIGTRAP; `udf` raises SIGILL. Each handler ran once and the
  thread resumed after the PC was moved: the POSIX trap path works on iOS. Not tried in
  Firefox yet (its signal path installs SIGBUS only for 32-bit ARM).

## Ways to get JIT code memory (`jitmodes.c`)

What Ladybird and MeloNX do, tried on this iPad. Ladybird (`Libraries/LibJS/Rust/src/jit/executable_memory.rs`)
maps JIT chunks read/execute and flips pages with `mprotect` on iOS; it uses `MAP_JIT` with
`pthread_jit_write_protect_np` on macOS only. MeloNX (`/home/pi/repos/MeloNX`) needs
`dynamic-codesigning` (TrollStore) or `CS_DEBUGGED` (a debugger attached: StikDebug,
SideStore) and then maps read/write and `mprotect`s to read/execute; on iOS 26 with TXM it
uses a dual mapping (`vm_remap` a writable view of a read/execute region). `jitmodes` tries
each in its own process and prints the `csops` flags. Signed with `firefox-ent.xml`, and with
`dynamic-codesigning` added (same results).

### Results (iPad, iOS 16.6, Dopamine, 2026-12-01; `jitmodes-results-2026-12-01.txt`)

- csops flags `0x26803b0d`: platform binary (Dopamine marks `/var/jb` binaries so),
  `get-task-allow`, **not** `CS_DEBUGGED`.
- Works (writes `mov w0, #42; ret`, runs it, gets 42): read/execute first then `mprotect`
  flips; read/write first then `mprotect` to read/execute; a `PROT_NONE` reservation, then
  read/write, then read/execute; SpiderMonkey's original commit (`mmap(MAP_FIXED)` read/write
  in a 64 MB `MAP_NORESERVE` reservation); the dual mapping.
- Fails: read/write/execute pages (SIGBUS on the first instruction fetch); `MAP_JIT`
  (EINVAL), with or without `dynamic-codesigning`.
- Re-run of the probe behind patch 0012 (`jitmem-decommit-results-2026-12-01.txt`):
  `mmap(MAP_FIXED)` over once-executable pages fails (ENOMEM) and `MADV_FREE_REUSABLE` needs
  writable pages, as 0012 says. Its other statement, that pages become executable through
  `mprotect` only if they were mapped executable to begin with (KERN_CODESIGN_ERROR otherwise),
  does not reproduce in any of these cases. 0012's read/execute reservation works but isn't
  required.
- Not tried in a browser: the dual mapping (no `mprotect` per code write) would be the fast
  path here, but SpiderMonkey writes code at the address it runs it from.
