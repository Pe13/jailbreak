# libSystem functions and frameworks: what exists

Check here before patching around a function or framework "iOS doesn't have". Each row was
looked up with `dlsym`/`dlopen` on the device and, where present, called. The SDK column says
what the headers claim; when the two disagree, the device wins (`sdk-availability.md`).

**Short version:** `fork` (declared normally in both SDKs), SystemConfiguration and CoreServices
exist although patches assumed otherwise; `system()` exists but has no shell to run. C11 threads and `uchar.h`
functions, `wordexp`, `ppoll`, `pipe2`, `timer_create` and the old `NS*` dyld-module calls
really are absent. `shmget` kills the caller.

## libSystem functions (iOS 16.6, 2026-12-02)

| Function | SDK | Device | Probe |
|---|---|---|---|
| `fork` | available (both SDKs prohibit it only on watchOS and tvOS) | **works** (under Dopamine; see `processes-and-ipc.md`) | `ports-libc`, `sys-limits` |
| `system` | `__IOS_PROHIBITED` (both SDKs) | present; returns **127**: no `/bin/sh` (`filesystem-and-users.md`). libiosexec's header maps it to `ie_system`, which works | `ports-libc`, `sys-spawn` |
| `popen` | declared | present, but runs nothing: the stream is at end of file and `pclose` returns exit status 127 (`filesystem-and-users.md`, "There is no `/bin/sh`"); libiosexec doesn't wrap it | `popen` |
| `posix_spawn_file_actions_addchdir_np` | unavailable on iOS | **works** | `sysapis` |
| `shmget`, `semget`, `msgget` (System V IPC) | declared | present, but the system calls are **unimplemented**: each kills the caller with SIGSYS, as does a nonexistent syscall number; no entitlement or root changes it | `ports-libc`, `ent-present-failing` |
| `getutxent`, `pututxline`, `setutxent` | declared | present; `_PATH_UTMPX` is `/var/run/utmpx` (exists, root-owned, 0644) and `getutxent` reads records as `mobile` and root. **Unverified:** writing (`pututxline`, not called: the file is outside `/var/jb`) | `ports-libc`, `ent-present-failing` |
| `newlocale`, `freelocale`, `uselocale` | 16.x: only in `<xlocale.h>`; 27.2: `<locale.h>` | work with `"C"`, `"POSIX"`, `""`; named locales fail with ENOENT: **no locale data** except `/usr/share/locale/UTF-8/LC_CTYPE` (so `"UTF-8"` works for `LC_CTYPE_MASK` only). `PATH_LOCALE` is honoured | `libc-symbols`, `ent-present-failing` |
| `uuid_generate`, `uuid_parse`, `uuid_unparse` | `<uuid/uuid.h>` | work (in libsystem_c) | `libc-symbols` |
| `iconv_open` | `<iconv.h>` | **not in libSystem**: only in `/usr/lib/libiconv.2.dylib`; UTF-8 → UTF-16LE correct | `libc-symbols` |
| `sem_init` | deprecated | ENOSYS; `sem_open` works (`platform-basics.md`) | `libc-symbols` |
| `kIOMainPortDefault`, `kIOMasterPortDefault` (IOKit) | Main: iOS 15.0; Master: unavailable on iOS | both exported, both 0; `IOMainPort` works | `libc-symbols` |
| `mach_vm_map`, `mach_vm_deallocate`, `mach_vm_read_overwrite` | header is an `#error` on iOS | work | `jg-sdkapis` |
| `thrd_*`, `mtx_*`, `cnd_*`, `call_once`, `tss_*` (C11 threads) | no header | **absent** | `libc-symbols` |
| `mbrtoc16`, `c16rtomb`, `mbrtoc32`, `c32rtomb` (C11 uchar) | no header | **absent** | `libc-symbols` |
| `bswap_16/32/64` | no `<byteswap.h>` | nothing (glibc macros); use `OSSwapInt*` | `libc-symbols` |
| `wordexp`, `wordfree`, `ppoll`, `pipe2`, `timer_create` | not declared or unavailable | **absent** | `ports-libc` |
| `NSLookupAndBindSymbol`, `NSAddressOfSymbol`, `NSLinkModule`, `NSCreateObjectFileImageFromFile` | unavailable | **absent** | `ports-libc` |
| `__muloti4` | — | **absent** | `ports-libc` |
| `accept4` | not declared | **absent** | `sysapis` |
| `pthread_jit_write_protect_np` and friends | see `sdk-availability.md` | **absent** | `sysapis` |

Probes are in `x11/linux-build/probes-ios-platform/`; each has a
`<probe>-results-<date>.txt` next to it.

Functions that exist but fail were rerun with candidate entitlements and as root
(`ent-present-failing.c`, `ent-present-failing-results-2026-12-02.txt`): nothing changed.
The candidates were guesses plus `kwin_wayland`'s set; the SIGSYS control (a nonexistent
syscall number) shows System V IPC is unimplemented rather than denied.

## Frameworks (iOS 16.6, 2026-12-02)

| Framework | Device | Note |
|---|---|---|
| SystemConfiguration | **loads, works**: `SCDynamicStoreCopyProxies` returns the proxy settings, `SCDynamicStoreCopyComputerName` the device name | Python's `_scproxy` was disabled on the opposite belief |
| CoreServices | loads | `exempi.mk` says it's missing |
| OpenGLES | loads | (we draw through ANGLE: `gpu-and-egl.md`) |
| VideoToolbox, IOSurface, IOKit | load | `videotoolbox.md` |
| OpenGL, DiskArbitration, Carbon | **absent** (not in the dyld cache) | macOS only |
| BrowserEngineCore | **absent** on 16.6 | so no `be_memory_inline_jit_restrict_*` (`jit-memory.md`) |
| AppKit, ApplicationServices, FSEvents | not in either SDK | macOS only |

- **Source:** `ports-frameworks.c`, `ports-frameworks-results-2026-12-02.txt`; SDK contents:
  `jg-macros-results-2026-12-02.txt`. VideoToolbox: `vtkeys.c`.

## Private frameworks: MobileWiFi and BluetoothManager need one entitlement each

- **You see:** MobileWiFi's C API (`WiFiManagerClientCreate`, ...) returns no devices and power
  0, and `BluetoothManager` reports `available` 0 with no devices, even as root. Setting Wi-Fi
  power with `WiFiManagerClientSetPower` or `WiFiDeviceClientSetPower` is accepted and changes
  nothing.
- **Fact:** both frameworks load and work from a fakesigned process running as `mobile`, given
  `com.apple.wifi.manager-access` (Wi-Fi) and `com.apple.bluetooth.system` (Bluetooth); no
  other entitlement is needed for what was tried. With them: Wi-Fi power state, the current
  network, the known networks, a scan (`WiFiDeviceClientScanAsync`), and leaving and rejoining
  a known network (`WiFiDeviceClientDisassociate`, `WiFiDeviceClientAssociateAsync`); Bluetooth
  power (`setPowered:`/`setEnabled:`), paired and connected devices, and discovery. The Wi-Fi
  switch (what Settings toggles) is the manager property `AllowEnable`:
  `WiFiManagerClientSetProperty(manager, CFSTR("AllowEnable"), on)`; the two `SetPower` calls
  are ignored even as root with the full Settings entitlement set.
- **Source:** iOS 16.6, 2026-12-09: `probes-ios-platform/wifi-bt.c`, `wifi-bt-ent.xml`,
  `wifi-bt-results-2026-12-09.txt` (network and device names masked). The entitlement sets of
  Settings and SpringBoard on the iPad (`ldid -e`) hold both keys. Online (checked 2026-12-09):
  a jailbreak write-up uses exactly these two entitlements, `AllowEnable` through
  `WiFiManagerClientSetProperty`, and `setPowered:`/`setEnabled:`
  (<https://zenn.dev/straight_tamago/articles/061164b55bd140>, 2024-02-09), and the rpcclient
  project reads and sets Wi-Fi power through `AllowEnable`
  (<https://rpc-project.readthedocs.io/en/stable/_modules/rpcclient/ios/wifi.html>). That
  `SetPower` is ignored rests on the probe alone. Not tried: joining a new network with a
  password, forgetting a network, pairing a new Bluetooth device.
- **In code:** sign the helper with only the entitlement it needs; switch Wi-Fi with
  `AllowEnable`, not `SetPower`. Turning Wi-Fi off from a desktop cuts SSH over Wi-Fi, so test
  that detached.

### MobileWiFi's scan and associate callbacks pass the error as an integer, not a CFError

- **You see:** a program crashes after hours with `EXC_BAD_ACCESS` (SIGSEGV) at
  `KERN_INVALID_ADDRESS at 0x0000000000000010` or `0x00000000e00002eb`, with
  `CFErrorGetCode` on top of your scan callback, called from
  `_wifi_manager_client_dispatch_scan_results` and a `CFRunLoop` source. Successful scans
  never crash, so it shows up only when a scan fails.
- **Fact:** the third argument of the `WiFiDeviceClientScanAsync` callback is a plain integer:
  0 on success, otherwise an error code, with a NULL result array. Seen: 37 (`EALREADY`, a scan
  already running on this client), 16 (`EBUSY`) and `0xe00002eb`. The only public header
  (a community one, gist davidmurray/5007313, 2013) types it as `WiFiErrorRef`, a
  pointer to a `CFErrorRef`, and our code took it as a `CFErrorRef`. Both are wrong.
  Also: the client library refuses a `WiFiDeviceClientScanAsync` call made less than 0.1 s after
  the previous one (it logs `WiFiDeviceClientScanAsync called 0.00s ago, rejecting` on stderr),
  and that call never gets a callback. Overlapping scans fail only on the same client. A scan
  started by another process did not fail.
- **Source:** iOS 16.6, 2026-12-13: `probes-ios-platform/wifi-scan-error.c`,
  `wifi-scan-error-results-2026-12-13.txt`. The probe prints the raw argument and never
  dereferences it: it was 0x25, not a heap pointer (`malloc_zone_from_ptr`). Five
  `xios-nm-bridge` crash reports (2026-12-10 to 12-13) show 0x10 and 0xe00002eb in the same
  slot. Online (checked 2026-12-13): the gist (<https://gist.github.com/davidmurray/5007313>)
  is the only source found, and it has the wrong type. **Unverified:** that the
  associate callback (`WiFiDeviceClientAssociateAsync`, fourth argument) is an integer too.
  Joins in the probes only ever passed 0, the same as no error under either reading. It is
  assumed from the scan callback, which takes the same `WiFiErrorRef` type in the gist. A
  failed join would check it.
- **In code:** declare the argument `int` in both callbacks and never pass it to CF. A caller
  that waits for a scan must also handle the failure path and the refused call that never
  calls back. `xios-nm-bridge` (`xios-session-stubs` 0.2.14+ios13) and `wifi-bt.c` do this.

## Hardware sensors: temperatures and GPU load readable as mobile, no entitlement

- **You see:** a system monitor ported from Linux shows no temperature and no GPU (it looks in
  `/sys/class/hwmon`, thermal zones and DRM sysfs); `hw.cpufrequency` is ENOENT; matching
  `IOAccelerator` in the IORegistry finds nothing.
- **Fact:** two private routes work from a plain process running as `mobile`, with no
  entitlements (IOKit itself is a private framework on iOS):
  - **Temperatures:** the IOHID event system. `IOHIDEventSystemClientCreate`, set matching to
    `PrimaryUsagePage` 0xff00 and `PrimaryUsage` 5, then for each service
    `IOHIDServiceClientCopyEvent(service, 15 /* temperature */, 0, 0)` and
    `IOHIDEventGetFloatValue(event, 15 << 16)` gives °C; the `Product` property names the
    sensor. The iPad (M1, iOS 16.6) lists 40 sensors; "PMU tdieN" and "PMU2 tdieN" are the SoC
    die sensors (35 °C idle, about 55 °C after 25 s of six busy loops). There is no separate
    GPU sensor.
  - **GPU load:** the `PerformanceStatistics` dictionary of the IORegistry service of class
    `IOGPU` (here `AGXAcceleratorG13G_B0`): `Device Utilization %` and `In use system memory`
    (bytes); `GPUConfigurationVariable` holds `num_cores` (8). It shares the RAM (`hw.memsize`).
  - Not available: a CPU frequency (`hw.cpufrequency` and `hw.cpufrequency_max` are ENOENT).
    `hw.nperflevels` (2) and `hw.perflevelN.physicalcpu` (4 and 4) give the core split.
  Apple says there is no supported way to read these on iOS; that matters for the App Store,
  not for us.
- **Source:** iOS 16.6, 2026-12-10, as mobile: `probes-ios-platform/sysmon-darwin.c`,
  `sysmon-darwin-results-2026-12-10.txt`. Online (checked 2026-12-10): the `sensors` tool for
  iPhone/iPad matches `(0xff00, 5)`, defines `kIOHIDEventTypeTemperature` as 15 and reads
  `IOHIDEventFieldBase(kIOHIDEventTypeTemperature)`,
  <https://github.com/freedomtan/sensors> (`sensors/sensors.m`); Flutter's iOS profiler reads
  `PerformanceStatistics` / `Device Utilization %` from the GPU's IOKit service (it matches the
  older name `sgx`),
  <https://api.flutter.dev/ios-embedder/profiler__metrics__ios_8mm_source.html>; Apple DTS:
  no supported way to get CPU, GPU or battery temperature on iOS,
  <https://developer.apple.com/forums/thread/696700>. The `IOGPU` class name rests on the probe.
- **In code:** Noctalia patch 0008 (`src/system/darwin_sysinfo.cpp`) does both. Use
  `MACH_PORT_NULL` for the main port (see c-and-cxx-libraries.md). Skip readings at or below 0
  or above 150 °C; some sensors report placeholders.
