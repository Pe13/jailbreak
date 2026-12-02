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
