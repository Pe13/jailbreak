# Port review RPATH: build-host paths in shipped LC_RPATHs

## Scope and date

- **Question:** shipped Mach-O files carry `LC_RPATH` entries that point at the build host
  (`/home/pi/repos/Procursus-roothide/build_base/...`). Find every case, fix the cause, stop it
  coming back.
- **Date:** 2026-12-07.
- **Method:** a new read-only scanner, `x11/tools/scan-deb-rpaths.py`, reads the load commands of
  every Mach-O in the newest deb of each package in `build_dist` (823 debs). On the iPad,
  `DYLD_PRINT_SEARCHING=1` shows what dyld does with those rpaths. The cause was traced in the
  meson checkout Procursus uses (`~/.local/bin/meson` -> `/home/pi/repos/meson`, 1.3.99).

## Findings

| Class | Debs | Files | Cause |
|---|---|---|---|
| `build_base/.../var/jb/usr/lib` (also `.../lib/angle`, `.../usr/lib/mutter-14`) | 120 | 259 | meson, see below. 94 meson recipes, every one of them. |
| `build_work/.../boost-games/build/stage/lib` | 2 | 20 | boost-games (CMake). Its `CMakeCache.txt` has no `CMAKE_BUILD_WITH_INSTALL_RPATH`, so its tree was configured before that flag was added to `DEFAULT_CMAKE_FLAGS`; the build rpath of in-tree libraries survived the install. A `rebuild-` should clear it (inferred, not built). |
| relative `lib` | 1 (libwoff2-1) | 3 | woff2's CMakeLists sets `CMAKE_INSTALL_RPATH` to `CMAKE_INSTALL_LIBDIR`, which is relative. **Fixed** (below). |
| `/usr/lib/swift` | 18 (swift, llvm/clang/lldb, com.max.xios, xios-launcher-tools) | 157 | Swift's standard rpath. It is a real directory on the device, so it is allowed. |

Packages with a host-path or relative rpath before this work: 123 debs, 282 Mach-O files (141 debs and 439
files if `/usr/lib/swift` is counted). Now 122 debs and 279 files: woff2 is clean, and libdazzle
has one host rpath instead of two.

**The meson cause.** On install meson rewrites the rpaths of Mach-O files in
`scripts/depfixer.py` `fix_darwin`: it deletes every `LC_RPATH` the linker got (its build-tree
`@loader_path/...` entries and the directories of absolute external libraries, i.e.
`build_base/.../lib`, added by `rpaths_for_non_system_absolute_shared_libraries`) and adds the
project's `install_rpath`. It runs only when `shutil.which('install_name_tool')` finds an
**unprefixed** `install_name_tool`, and it reads rpaths with an unprefixed `otool`. This host has
only `aarch64-apple-darwin-install_name_tool` and `-otool`, so the step is skipped silently and
every meson binary ships its build rpaths. Procursus's `AFTER_BUILD` then only appends
`/var/jb/usr/lib`, after them.

The same skip leaves meson's build-tree `@loader_path` rpaths in place: 526 of them in 193 files
of the newest debs of the 95 affected recipes (`@loader_path/../pulse`, `@loader_path/../../gtk`,
`@loader_path/../../mtk/mtk`, ...). They resolve to directories that mostly do not exist on the
device. Some recipes depend on them today: gnome-settings-daemon rewrites one with
`install_name_tool -rpath old new`, geary and mutter add their private directories beside them.

**What the iPad sees.** dyld tries every rpath in order for each `@rpath/...` library, and the
host path comes before `/var/jb/usr/lib`. Each host rpath costs two failed lookups per library
(the path and the same path under `/private/preboot/Cryptexes/OS`):
- `gdbus help` (libglib2.0-bin): 37 `@rpath` lookups, 18 failed probes of `/home/pi/...`, plus
  the `@loader_path/../glib`-style misses.
- A program loading libdazzle and through it GTK3: 106 failed `/home/pi/...` probes with
  libdazzle +ios1, 88 with +ios2 (one of its two host rpaths gone).

Each probe is a failed path lookup, so the time is small per start, but it is paid by every
process of the 120 debs on every start, and it publishes the build host's directory layout.

**Side finding (not fixed, not rpath).** `libpcre2-8` and `libpcre2-16` on the iPad import
`_SLJIT_UPDATE_WX_FLAGS` from the flat namespace, and nothing exports it: `dlopen(...,
RTLD_NOW)` of anything that pulls in GLib fails with `symbol not found in flat namespace
'_SLJIT_UPDATE_WX_FLAGS'`. With lazy binding it works, so it would only hit a pcre2 JIT path or
`DYLD_BIND_AT_LAUNCH`. Worth its own look.

## Fixed in source

- **Check in PACK** (`x11/linux-build/procursus-common-edits.py`, `patch_rpath_check`, applied to
  Procursus's `Makefile`): every Mach-O in a deb is read with `$(OTOOL) -l`, and any `LC_RPATH`
  that is not `@...`, under `$(MEMO_PREFIX)/`, `/usr/lib/` or `/System/` prints
  `WARNING: <deb>: <file> has LC_RPATH <path>, a path that is not on the device (port-review/RPATH.md)`.
  It warns instead of failing because 95 recipes would fail until question 1 is settled; it
  should become an error once the fix is in. Seen working on the libdazzle +ios2 build. The edit
  raises if PACK's anchor line is missing.
- **Scanner** `x11/tools/scan-deb-rpaths.py` (same policy as the PACK check; `-v` lists every
  file; exit 1 when anything is found). For whole-tree audits and for checking old debs.
- **woff2 1.0.2+ios2** (`recipes-ladybird/woff2.mk`): passes an absolute
  `CMAKE_INSTALL_LIBDIR`, so the dylibs get `/var/jb/usr/lib` instead of `lib`. The `.pc` files
  are unchanged.
- **libdazzle 3.44.0+ios2** (`recipes/libdazzle.mk`): the cross file's `c_link_args` passed
  `-Wl,-rpath,$(BUILD_BASE)/...`; removed. Meson still adds the same directory itself (the
  general cause), so one host rpath remains until question 1 is settled.

## Questions for the owner

1. **How should the meson build rpaths be removed?** (The two designs below differ in what
   they touch; I changed neither.)
   - **A. Let meson do its own cleanup.** Make an unprefixed `install_name_tool` and `otool`
     visible to meson (for example symlinks to the cctools ones in a directory that the meson
     recipes put on `PATH`, or in `build_tools`). Meson then removes every build rpath on
     install, including the `@loader_path/...` build-tree ones, as it does on a Mac.
     - In practice: the cause itself is fixed and the binaries come out as on macOS.
     - It also deletes rpaths that recipes pass on purpose through the cross file or LDFLAGS
       (meson removes all rpaths it finds, its own source says so): epiphany's
       `/var/jb/usr/lib/epiphany`, and any `-Wl,-rpath` to ANGLE or private directories. Recipes
       that edit meson's build-tree rpath afterwards (gnome-settings-daemon's `-rpath old new`)
       stop working. So each of the 95 recipes needs a look at its next rebuild, and an
       unprefixed `otool` on `PATH` could also change what some autotools/libtool configure
       scripts detect.
   - **B. A central cleanup in Procursus's `AFTER_BUILD`.** It already loops over every staged
     Mach-O to set ids, add `/var/jb/usr/lib` and strip. Add: delete every `LC_RPATH` that starts
     with `$(BUILD_ROOT)/` (covers `build_base`, `build_work`, `build_stage`), with
     `install_name_tool -delete_rpath`, failing the build if that fails. It runs before strip
     and before `SIGN`, and it never touches `/var/jb` or `@` rpaths.
     - In practice: one small edit in `procursus-common-edits.py`, no recipe changes, and it
       also catches boost-games and any future build system that leaks a host path.
     - It does not remove meson's `@loader_path` build-tree rpaths (harmless misses, and some
       recipes rely on them today).
   - **Recommendation: B**, and turn the PACK warning into an error at the same time. It is
     small, it cannot remove a deliberate device rpath, and it fixes every build system at once.
     A can follow later as its own, recipe-by-recipe job if the `@loader_path` leftovers ever
     matter.

## Packages still to rebuild

They pick the fix up at their next `rebuild-` once question 1 is answered (boost-games
probably already with a plain `rebuild-`). Recipes (95): accountsservice appstream atkmm
at-spi2-core baobab boost-games cairomm colord dconf d-spy epiphany fcft file-roller folks foot
fuzzel gcr gcr3 gdk-pixbuf geary geoclue geocode-glib girara gjs glib2.0 glibmm glib-networking
gnome-autoar gnome-bluetooth gnome-calculator gnome-console gnome-control-center gnome-desktop
gnome-font-viewer gnome-online-accounts gnome-session gnome-settings-daemon gnome-shell
gnome-terminal gnome-text-editor gobject-introspection graphene grim gtk+3.0 gtk4
gtk4-layer-shell gtk-layer-shell gtkmm3 gtksourceview5 gusb gweather4 harfbuzz hitori imv
json-glib libadwaita libdazzle libgdm libhandy libnotify libpeas libportal libsecret libsoup3
libwnck3 libxkbcommon libxmlb lilv mako mesa mpv mutter nautilus pango pangomm papers polkit
pulseaudio shared-mime-info slurp sord sratom swaybg swayimg tofi tracker upower vte waybar
wayland wayland-utils wl-clipboard xwayland zathura zathura-pdf-poppler.

The full per-file list: `x11/tools/scan-deb-rpaths.py -v`.

## Wiki facts and probes

- Candidate fact for `x11/docs/ios-wiki/linking-and-dyld.md` (not added; needs the owner's
  approval and a probe): dyld on iOS 16.6 tries every `LC_RPATH` in load-command order for each
  `@rpath` library, and for an absolute rpath it also tries the same path under
  `/private/preboot/Cryptexes/OS`. A relative rpath (`lib`) is taken relative to the current
  directory. Seen with `DYLD_PRINT_SEARCHING=1` on `gdbus` and on a woff2 test program.
- Candidate fix strategy (8.80, once the owner approves question 1): "Shipped Mach-O carries a
  `build_base` rpath: meson's Darwin rpath cleanup needs an unprefixed `install_name_tool`".

## Measurements

- Scan of 823 debs: about 60 s (8 threads).
- woff2 test (`w2test`, links libwoff2dec and libwoff2enc, calls the decoder, the final-size
  and the max-compressed-size functions) on the iPad: same output with +ios1 and +ios2
  (`final_size=0 decode_ok=0 max_compressed=1088`); with +ios1 dyld logs `LC_RPATH 'lib'` for
  each woff2 library, with +ios2 not. libwoff2-1 +ios2 is installed on the iPad.
- libdazzle test (`dlopen` of `libdazzle-1.0.0.dylib`, fuzzy index with three entries, match
  "gtl"): 1 match, exit 0, with +ios2 installed. 106 -> 88 failed `/home/pi` probes. libdazzle
  +ios2 is installed on the iPad.
- Both test programs ran from `/var/jb/var/mobile/tmp` and were deleted.

## Not reviewed

- Whether any of the 95 recipes needs one of the `@loader_path` build-tree rpaths at run time
  (only matters for design A).
- boost-games was not rebuilt.
