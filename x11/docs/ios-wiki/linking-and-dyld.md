# Linking and dyld

Binaries are Mach-O, linked by Apple's ld64 (cctools) and loaded by dyld. Both are stricter
than GNU ld and ld.so in ways Linux build systems don't expect.

**Short version:** a dylib may not have undefined symbols, so name every library it uses on
its link line; no ELF symbol aliases or version scripts; every `@rpath` library needs an
`-rpath`; `DYLD_LIBRARY_PATH` works and beats rpaths. apt checks only `Depends:`, never what
dyld will load. Inspect with `aarch64-apple-darwin-otool` or `llvm-objdump`.

## ld64 doesn't allow undefined symbols in a dylib

- **You see:** `ld: undefined symbol: "_u_strFromUTF8_78" in libcamel...`, or `Undefined
  symbols for architecture arm64`, where the same library links on Linux.
- **Fact:** ld64 refuses to build a dylib with an undefined symbol, and refuses an executable
  that uses a symbol only a dependency's dependency provides. Linux linkers refuse the
  executable case too (GNU ld: `DSO missing from command line`; lld: `undefined symbol`), but
  let a *shared library* be built with undefined symbols, resolved at load time. That is why a
  library link that works on Linux fails here. (This page said until 2026-12-02 that Linux
  linkers find symbols through dependencies; they don't.)
- **Source:** host build probe `sys-link.sh`, `sys-link-results-2026-12-02.txt` (cctools ld64
  against the 16.x SDK; GNU ld 2.47; lld).
- **In code:** name each library on the link line, e.g. `pkg_check_modules(ICU icu-i18n
  icu-uc)` (FIX_STRATEGIES 8.13). `-Wl,-reexport-l<dep>` on the middle library lets its users
  link with that library alone. `-undefined dynamic_lookup` silences the error (deprecated on
  iOS, and it hides real gaps: see "apt is satisfied").

## No ELF symbol aliases, no version scripts

- **You see:** `error: aliases are not supported on darwin` (`__attribute__((alias(...)))`,
  e.g. `libxfce4panel-aliasdef.c`); `ld: unknown option: --version-script`.
- **Source:** observed building xfce4-panel and libwnck3 (FIX_STRATEGIES 8.20, 8.22).
  **Unverified** by a dedicated build probe.
- **In code:** configure with `--disable-visibility` or make the alias macro expand to
  nothing (8.20); guard `-Wl,--version-script` with `host_machine.system() != 'darwin'`
  (8.22). On Mach-O, exports are controlled with `-exported_symbols_list` or visibility
  attributes.

## `@rpath` libraries need an `-rpath` in every binary that links them

- **You see:** `dyld: Library not loaded: @rpath/libiosexec.1.dylib`, an abort at launch; a
  helper in a crash loop, and the session failing later (a crashing broker meant `wayland-0`
  never appeared).
- **Fact:** some Procursus libraries have an `@rpath/...` install name (`libiosexec`,
  `libgtkintl`: `otool -D`). A binary linking `-liosexec` without
  `-Wl,-rpath,/var/jb/usr/lib` aborts at launch.
- **Source:** `sys-spawn.c` (the no-rpath build), `sys-spawn-results-2026-12-02.txt`.
- **In code:** `-Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib` wherever such a library is
  linked; check with `otool -l` (`LC_RPATH`) (FIX_STRATEGIES 8.44).
- `Library not loaded ... (no such file)` for a library whose package *is* installed: the deb
  may contain a symlink into the build host's tree (`dpkg-deb -c` shows ` -> /home/...`;
  observed, FIX_STRATEGIES 8.57).

## `DYLD_LIBRARY_PATH` and `DYLD_INSERT_LIBRARIES` work

- **Fact:** dyld honours both for binaries under `/var/jb`, as `mobile`, GPU-signed binaries
  included. `DYLD_LIBRARY_PATH` takes precedence over a binary's rpath; an inserted library can
  interpose functions.
- **Source:** iOS 16.6, 2026-12-02: `sys-dyld.c`, `sys-dyld-run.sh`,
  `sys-dyld-results-2026-12-02.txt`.
- **In code:** the desktops export `DYLD_LIBRARY_PATH=/var/jb/usr/lib:/var/jb/lib/angle`;
  Firefox's wrapper adds `/var/jb/lib/angle`.

## ANGLE and Mesa ship GLES and EGL under the same names

- **Unverified:** that Mesa's `libGLESv2`/`libEGL` in `build_base` come first on the search
  path and get linked instead of ANGLE's (FIX_STRATEGIES 8.45, observed when it was written).
  `build_base` now links those names to ANGLE (2026-12-02, `sys` audit), so this may no
  longer happen. Check with `otool -L` on a freshly linked EGL client.
- **In code:** link ANGLE explicitly (`-L$ANGLE_LIB` first, or by full path) and confirm with
  `otool -L`; at run time `/var/jb/lib/angle` on `DYLD_LIBRARY_PATH` (`gpu-and-egl.md`).

## apt is satisfied, dyld is not

- **You see:** everything installs, then a program fails with a missing library (Procursus
  `libtiff5` needs `libjpeg.62`; Procursus has only `libjpeg.8`).
- **Fact:** apt checks `Depends:` only; `-undefined dynamic_lookup` hides missing symbols at
  link time too; package names drift (`libtiff6`/`libtiff5`, `libicu74`/`libicu78`).
- **Source:** observed with the scanners in FIX_STRATEGIES 8.46. **Unverified** by a probe.
- **In code:** scan with `x11/tools/scan-deb-links.py` and `scan-device-links.py` (8.46).
  Libraries loaded at run time (typelibs' `shared-library=`, plugins) are invisible to the
  scan (8.58).

## Inspecting Mach-O on the host

- `aarch64-apple-darwin-otool` (`-hv`, `-L`, `-l`, `-D`) for dylibs and executables;
  `aarch64-apple-darwin-ObjectDump` for `.o` files; both in `~/cctools/bin`. Host GNU
  `objdump` can't read Mach-O; `llvm-objdump` can (`sys-link.sh` case 7).
- `ldid -e <binary>` prints the entitlements a binary is signed with.
