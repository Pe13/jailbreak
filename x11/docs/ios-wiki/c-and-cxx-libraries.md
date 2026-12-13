# C and C++ libraries

What Darwin's libc and libc++ lack compared with glibc and a current libstdc++/libc++, and
what only *looks* missing because an SDK's headers are old. Which SDK a recipe uses matters
(`sdk-availability.md`):

| | Theos 16.4/16.5 SDK (`~/cctools`, most recipes) | Xcode 27.2 SDK (Swift, Firefox) |
|---|---|---|
| libc++ headers | 15 (`_LIBCPP_VERSION 15006`) | 22 (`220106`) |
| `<memory_resource>`, `<expected>` | absent | present (but `std::pmr` fails at load, below) |
| `<format>` | the file exists, `std::format` isn't usable | usable from target 16.3 |
| `<xlocale.h>`, `<uuid/uuid.h>` | yes | yes |
| `<byteswap.h>`, `<threads.h>`, `<uchar.h>` | **absent** | **absent** |

Source: `libc-headers-checks.sh` and `cxx-build-probe.sh` with their results
(`x11/linux-build/probes-ios-platform/`, 2026-12-02).

**Short version:** what exists at run time is in `libsystem-and-frameworks.md`. In C: include
`<xlocale.h>` for `locale_t` with the 16.x SDK, map byteswap to `OSByteOrder.h`, shim C11
threads and `uchar.h` (the device has neither), link `-liconv`. In C++: most "missing" C++20/23
library features are header-only and work on iOS 16 with newer libc++ headers; only
`std::pmr` (and a few rarer pieces) need runtime symbols the device lacks. Our packages target
**iOS 16.0** (owner's decision, 2026-12-02), so features the SDK ties to 16.3 or later
(`std::format`, floating-point `to_chars`) still need replacing.

## libc

### `locale_t` and `newlocale`: `<xlocale.h>` with the 16.x SDK
- **You see:** `unknown type name 'locale_t'`, `call to undeclared function 'newlocale'` or
  `'freelocale'`.
- **Fact:** the functions exist and work on the device (`newlocale(LC_ALL_MASK, "C")`,
  `uselocale`, `freelocale`). The 16.x SDK declares them only in `<xlocale.h>`; the 27.2 SDK's
  `<locale.h>` declares them. `newlocale("en_US.UTF-8")` returns NULL with ENOENT: the device has no
  locale data beyond `/usr/share/locale/UTF-8/LC_CTYPE` (`libsystem-and-frameworks.md`).
- **Source:** `libc-symbols.c`, `libc-symbols-results-2026-12-02.txt`;
  `libc-headers-checks.sh`.
- **In code:** `#include <xlocale.h>` on Darwin (FIX_STRATEGIES 8.3).

### No C11 threads or `uchar.h`, at run time either
- **You see:** `fatal error: 'threads.h' file not found` (or `uchar.h`).
- **Fact:** neither SDK has the headers, and libSystem exports none of `thrd_*`, `mtx_*`,
  `cnd_*`, `call_once`, `tss_*`, `mbrtoc16`, `c16rtomb`, `mbrtoc32`, `c32rtomb`. libc++'s
  `<cuchar>` doesn't help (it includes the missing header). `wchar_t` is 4 bytes.
- **Source:** `libc-symbols.c`, `libc-symbols-results-2026-12-02.txt`.
- **In code:** header shims are the only route (an SDK header patch can't help, since the
  functions don't exist): pthread wrappers for threads; `mbrtowc`/`wcrtomb` for `mbrtoc32`/
  `c32rtomb` (FIX_STRATEGIES 8.21, 8.28; `foot`, `fuzzel`, `tofi`, `basu`). **Unverified:**
  that the `mbrtowc` mapping matches under a UTF-8 locale.

### No `<byteswap.h>`
- **Fact:** `bswap_*` are glibc macros; nothing exists at run time.
- **In code:** `OSSwapInt16/32/64` from `<libkern/OSByteOrder.h>` (inline) (8.21; `fcft`).

### UUID and iconv
- The util-linux UUID API is in libSystem and works; `build_base`'s OSSP `uuid.pc` (same
  name, incompatible API) must not be linked: `typedef redefinition with different types
  ('struct uuid_st' vs '__darwin_uuid_t')` (FIX_STRATEGIES 8.34).
- `iconv_open` is not in libSystem: link `-liconv` (8.41).
- Source for both: `libc-symbols-results-2026-12-02.txt`.

### `kIOMainPortDefault` and `kIOMasterPortDefault`: depends on which header you get
- **You see:** `use of undeclared identifier 'kIOMainPortDefault'` (with `build_base` on the
  include path), or `'kIOMasterPortDefault' is unavailable: not available on iOS` (against an
  SDK's own header).
- **Fact:** both SDKs declare `kIOMainPortDefault` (available from iOS 15.0, `IOKitLib.h:112`)
  and mark `kIOMasterPortDefault` and `IOMasterPort` unavailable on iOS. The device's IOKit
  exports both (both 0), and `IOMainPort` works. This page and FIX_STRATEGIES 8.18 said the
  opposite until 2026-12-02. The undeclared error comes from
  `build_base/.../include/IOKit/IOKitLib.h`, an old copy that declares only the Master name and
  comes before the SDK; QtCore built against it imports `_kIOMasterPortDefault`, which works.
- **Source:** `libc-symbols.c`, `libc-headers-checks.sh` and their results.
- **In code:** with `build_base` on the include path, use the Master name (FIX_STRATEGIES 8.18,
  `qtbase.mk` step 16); against an SDK's own headers, use `kIOMainPortDefault`.

## libc++: header-only versus runtime

### Most C++20/23 library features are header-only
- **You see** (with the 16.x SDK): `no member named 'format' in namespace 'std'`; `invalid
  operands to binary expression ('std::string_view' and 'std::string_view')`; `no member
  named 'keys' in namespace 'std::ranges::views'`; `no member named 'contains'` /
  `'fold_left'` in `std::__1::ranges`; `no template named 'make_unique_for_overwrite'`;
  `'expected' file not found`.
- **Fact:** `ranges::contains`, `fold_left`, `ranges::to`, `views::keys`, string_view `<=>`,
  `make_unique_for_overwrite` and `std::expected` are templates: nothing is missing on the
  device, only the 16.x SDK's libc++ 15 headers are old. Built with the 27.2 SDK's headers
  (`-std=c++23`) they compile and run correctly on iOS 16.6.
- **Source:** `cxx-build-probe.sh`, `cxx-header-features.cpp` and their results.
- **In code:** compile with the private libc++ 23 headers (`cxx-modern-libcxx.mk`; kwin,
  WebKitGTK) instead of rewriting upstream code (FIX_STRATEGIES 8.26).

### `std::pmr` is absent from the device, and the 27.2 headers don't warn
- **You see:** with the 16.x SDK, `fatal error: 'memory_resource' file not found`; with newer
  headers, an undefined `std::__1::pmr::...` symbol at link time. Before `ios-sdk` patch 0003
  the 27.2 SDK linked it, and the program died at launch:
  `dyld: Symbol not found: __ZNSt3__13pmr15memory_resourceD2Ev` (`sdk-availability.md`, "A
  stub can promise symbols the device lacks").
- **Fact:** iOS 16.6's `libc++.1.dylib` exports none of the 33 `std::pmr` symbols. libc++
  leaves `_LIBCPP_AVAILABILITY_PMR` empty on purpose: annotating it breaks `std::string` and
  `std::vector` through a clang bug (llvm PR40340), so the compiler never warns.
  Also absent: the `bad_expected_access<void>` vtable, `__hash_memory`, floating-point
  `from_chars`, the `<print>` helpers (`__is_posix_terminal`).
- **Source:** `cxx-runtime-symbols.cpp`, `cxx-runtime-symbols-results-2026-12-02.txt`.
- **In code:** replace `std::pmr` containers with ordinary ones (FIX_STRATEGIES 8.26, `kate`);
  check builds with `x11/tools/check-device-libcxx.sh`.

### Floating-point `to_chars` and `std::format`: on the device, blocked below target 16.3
- **You see:** `error: 'to_chars' is unavailable: introduced in iOS 16.3`, even for
  `std::format("{}", 42)` (`<format>` instantiates the float formatter).
- **Fact:** the device has them and they're correct (`to_chars` gives "1.5", "1e+300", "3.14"
  for fixed precision 2; `std::format` of ints, doubles and `{:.2f}` ran). The SDK ties them to
  iOS 16.3 (libc++ `__configuration/availability.h`).
- **Source:** `cxx-runtime-symbols-results-2026-12-02.txt`, `cxx-build-probe-results-2026-12-02.txt`.
- **In code:** at our 16.0 target they stay replaced (`snprintf`, FIX_STRATEGIES 8.26; or
  `fmt` with `fmt::runtime` for runtime strings, 8.30). Don't use
  `-D_LIBCPP_DISABLE_AVAILABILITY`: `<expected>` and `<print>` then need symbols the device
  lacks, and every binary fails to load.

### C++17 parallel algorithms, `<syncstream>`: there, behind `-fexperimental-library`
- **You see:** `no member named 'par' in namespace 'std::execution'` (or `seq`, `par_unseq`),
  or `<syncstream>` declaring no `osyncstream`.
- **Fact:** libc++ calls these parts experimental and declares them only with
  `-fexperimental-library` (`__configuration/experimental.h`: PSTL, SYNCSTREAM, TZDB,
  HARDENING_OBSERVE_SEMANTIC, OPTIONAL_ITERATOR). With it, the 27.2 SDK's libc++ runs the
  parallel algorithms on libdispatch (`__config_site`: `_LIBCPP_PSTL_BACKEND_LIBDISPATCH`); the
  flag also links the SDK's `libc++experimental.a`, which holds the backend's two compiled
  functions (iOS's libc++.1 has them in no version). On iOS 16.6, for a 16.0 target: parallel
  sort, reduce and transform are 2.2-3.3x faster on 50 M doubles over 8 threads with results
  equal to `seq`; `std::osyncstream` keeps 8 threads' lines whole; `std::optional` iterates as a
  range; the hardening observe semantic logs a failed check and continues. The library's objects
  are built for iOS 27.2, so each link prints three "built for newer iOS version" ld warnings;
  their only needs (`dispatch_apply_f`, `fputs`, `__stderrp`, libc++abi) are on iOS 16.
- **Source:** iOS 16.6, 2026-12-13: `probes-ios-platform/cxx17-parallel-algorithms.cpp`,
  `cxx-experimental-{syncstream,optional-range,hardening-observe}.cpp`,
  `cxx-experimental-results-2026-12-13.txt`; built with the host cross compiler and with
  clang++-21 on the iPad.
- **In code:** add `-fexperimental-library` to compile and link. libc++ has no TBB backend
  (that is libstdc++'s); oneTBB is not needed for `std::execution`. With Xios's toolchain,
  clang++-21 passes the flag by default (`-fno-experimental-library` turns it off) and links
  `libc++experimental1` instead of the SDK's archive: the same backend built for iOS 16.0 (no
  ld warnings), a dylib that programs using none of it don't load.

### `std::chrono` time zones: not in Apple's libc++ on any iOS
- **You see:** `no member named 'current_zone'` (or `locate_zone`, `zoned_time`, `tzdb`), with
  or without `-fexperimental-library`.
- **Fact:** Apple builds libc++ without the time zone database: the SDK's `__config_site` sets
  `_LIBCPP_HAS_TIME_ZONE_DATABASE 0`, which hides all of it for every target. (`availability.h`
  also gives TZDB to iOS 18.4, but that is libc++'s generic "introduced in LLVM 19" entry and
  never applies.) No libc++ that Apple ships has the code: libc++ builds it only into
  `libc++experimental.a` and only when `LIBCXX_ENABLE_TIME_ZONE_DATABASE` is on, which upstream
  defaults to Linux only, and the SDK's `libc++experimental.a` has no tzdb object. What libc++'s
  implementation reads at run time is partly there: `/usr/share/zoneinfo` links to
  `/var/db/timezone/zoneinfo`, which links to the installed time zone update
  (`/var/db/timezone/tz/<version>/zoneinfo`, 2026f on the iPad, updated by iOS on its own), and
  that update has IANA's `tzdata.zi` (in Apple's "rearguard" form) and zic's `leapseconds`, but
  no `leap-seconds.list`. The OS image's own copy, `/usr/share/zoneinfo.default` (2022a on iOS
  16.6), has compiled zone files and `leapseconds` but no `tzdata.zi`. There is no
  `/etc/localtime`; the zone chosen in Settings is the link `/var/db/timezone/localtime`.
- **Source:** iOS 16.6, 2026-12-13: `probes-ios-platform/cxx-experimental-tzdb.cpp`,
  `cxx-experimental-results-2026-12-13.txt`, `ls`/`readlink` of the paths above; 27.2 SDK
  `usr/include/c++/v1/__config_site`, `usr/lib/libc++.1.tbd` before ios-sdk patch 0003 and
  `libc++experimental.a`; LLVM 21 `libcxx/CMakeLists.txt` and `libcxx/src/CMakeLists.txt`,
  `src/experimental/tzdb.cpp`.
- **In code:** with Xios's toolchain, it works: `libc++experimental1` (LLVM 22.1.6, built for iOS
  16.0) has libc++'s time zone database, reading the newer of the system's `tzdata.zi` and the
  `tzdata` package's, and the zone from `/var/db/timezone/localtime`; ios-sdk patch 0004 turns
  the headers on, and clang++-21 passes `-fexperimental-library` by default
  (`probes-ios-platform/cxx-tzdb-full.cpp`: 345 zones, DST, links, 27 leap seconds, the current
  zone). Otherwise use the C library (`tzset`, `localtime_r`, `TZ`) or Howard Hinnant's `date`
  with the iOS hooks in waybar patch 0002.
