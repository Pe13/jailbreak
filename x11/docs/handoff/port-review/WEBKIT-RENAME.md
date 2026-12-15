# Work queue item 20, first part: WebKit rename, Epiphany 0003, Geary (questions 44-47)

Geary also got a new patch 0005 (section 3b), found during the device test.

2026-12-08. The JIT and Gigacage task (43, 48) is separate and was not started.

## 1. Rename webkitgtk-modern to webkitgtk (44)

The 2.44 files were already deleted with `git rm` on 2026-12-07. This change moves the 2.54
files into their names.

### Moved (plain `mv`; the new paths are untracked until the owner commits)

| old path (tracked, the lead runs `git rm`) | new path (keep) |
|---|---|
| `x11/linux-build/recipes/webkitgtk-modern.mk` | `x11/linux-build/recipes/webkitgtk.mk` |
| `x11/ports/webkitgtk-modern/` (34 patches and `series`) | `x11/ports/webkitgtk/` |
| `x11/linux-build/recipes/hydrate-webkit-apple-sources-modern.sh` | `x11/linux-build/recipes/hydrate-webkit-apple-sources.sh` |

The patch files are byte-identical after the move; none of them named the old directory.

### Not moved: delete instead

`x11/linux-build/build-webkit-modern.sh` and `x11/linux-build/build-webkit-modern-inner.sh` are
the creator's Docker driver (`docker run ... procursus-vol-gtk`, `/Users/max/...` paths, the
clang-19 container env). Nothing calls them; AGENT_GUIDE section 0 forbids Docker and
`build-*.sh` entry points. They are listed for the lead to `git rm`. The docs that mention them
now say they are unused.

### Names changed inside the recipe

- Rules: `webkitgtk-modern{,-setup,-configure,-wtf,-jsc,-webcore,-webkit,-package}` became
  `webkitgtk{,...}`; `SUBPROJECTS += webkitgtk`; `DO_PATCH,webkitgtk,webkitgtk`;
  `$(BUILD_WORK)/webkitgtk`, `$(BUILD_STAGE)/webkitgtk`.
- Variables: `WEBKITGTK_MODERN_VERSION` -> `WEBKITGTK_VERSION`, `WEBKITGTK_MODERN_COMMIT` ->
  `WEBKITGTK_COMMIT`, `DEB_WEBKITGTK_MODERN_V` -> `DEB_WEBKITGTK_V`. The target-specific
  `webkitgtk-modern-package: DEB_WEBKITGTK_V := $(DEB_WEBKITGTK_MODERN_V)` is gone: with the 2.44
  recipe deleted, `DEB_WEBKITGTK_V` is set once, and the shared controls (`@DEB_WEBKITGTK_V@`)
  read it directly.
- The header comment now says what the recipe was called and when it was renamed; the
  "exactly as in the 2.44 recipe" wording is gone. The hydrate script's header says the same.
- `DEB_WEBKITGTK_V` stays **2.54.0+ios6** (see section 4: no rebuild, no new bytes).

### Other references changed

- `x11/linux-build/recipes/epiphany.mk`, `geary.mk`: prerequisite `webkitgtk-modern` ->
  `webkitgtk`.
- `x11/linux-build/recipes/cxx-modern-libcxx.mk`: comment ("Used by webkitgtk, kwin, ..."). The
  file keeps its name: it is the private libc++ 23 for several recipes, not WebKit's.
- `x11/linux-build/targets/procursus-targets.txt` and Procursus `.xios_targets.txt`:
  `webkitgtk-modern-package` -> `webkitgtk-package`.
- `x11/linux-build/probes-ios-platform/unix-dgram.c`: comment.
- Docs: `ROADMAP.md` (two lines, old name kept with "renamed 2026-12-08"), `INDEX.md`
  (`geary-webkitgtk.md` row, which still described 2.44), `FIX_STRATEGIES.md` 8.42 heading,
  `geary-webkitgtk.md` (a dated note at the top; the history below it is unchanged),
  `docs/webkitgtk-toolchain-plan.md` (the same kind of note). `AGENT_GUIDE.md` names neither
  recipe, so it is unchanged. `PATCH_AUDIT.md` and `port-review/O2.md` are dated records and
  keep the old name.
- `x11/tools` and `bin/` had no reference.

### Procursus side

- **Sync** (`--only webkitgtk,hydrate-webkit,cxx-modern-libcxx,epiphany,geary,libwebkit2gtk-4.1-0,libjavascriptcoregtk-4.1-0`):
  the dry run listed 37 pushes and 46 deletions, and the real run did exactly that. Deleted, all
  unmodified copies the script had pushed: `makefiles/webkitgtk-modern.mk`,
  `build_fixes/hydrate-webkit-apple-sources-modern.sh`, all 34 `build_patch/webkitgtk-modern/*`,
  the eight 2.44-only patches left in `build_patch/webkitgtk/` (0001, 0002, 0005, 0006, 0008,
  0009, 0013, 0014), epiphany 0003 and geary 0004. `makefiles/webkitgtk.mk` (the old 2.44 copy)
  and `build_fixes/hydrate-webkit-apple-sources.sh` were overwritten with the 2.54 versions. The
  six patch names the two stacks shared (0003, 0004, 0007, 0010, 0011, 0012) were already
  byte-identical, so they stayed. A second dry run afterwards: 0 to push, pull or delete.
  `build_patch/webkitgtk/` now holds exactly the 34 patches of the series, so DO_PATCH (which
  ignores `series`) applies the right stack.
- **Build trees, reused instead of rebuilt.** O2 thought the WebKit tree was gone; it looked one
  level too high. `build_work/iphoneos-arm64-rootless/1900/webkitgtk-modern` existed (3.5 GB,
  `.build_complete`, the +ios6 objects of 2026-11-25 19:15), and so did its stage, whose
  `libwebkit2gtk-4.1.0.24.3.dylib` has the same time as the +ios6 debs. Moves, all within
  `build_*/iphoneos-arm64-rootless/1900/`:
  - `build_work/webkitgtk` (an orphan of the deleted 2.44 recipe: 2.44.4 sources extracted and
    patched on 2026-10-18, never configured, 357 MB) -> moved out of the build tree to
    `/home/pi/scratch-webkit-rename/orphaned-2.44/build_work-webkitgtk-2.44.4`, not deleted
    (question 1).
  - `build_work/webkitgtk-modern` -> `build_work/webkitgtk`, with `.xios-source` written as
    `webkitgtk-2.54.0.tar.xz` (the tree predates the marker).
  - `build_stage/webkitgtk-modern` -> `build_stage/webkitgtk`.
  - `build_dist/webkitgtk-modern` -> `build_dist/webkitgtk` (the +ios3 to +ios6 debs, so
    `agent-inspect package webkitgtk` and the next PACK use one directory). The LAN repo server
    re-indexes by itself.
  - Left in place: `build_stage/.../.fakeroot_webkitgtk-modern` (a fakeroot state file, a few
    bytes; the `-stage` rule creates `.fakeroot_webkitgtk` fresh).
  - **Limit:** CMake's cache and `build.ninja` in the moved tree still hold the old absolute
    path. `make webkitgtk-package` does not touch them (the rule stops at `.build_complete`),
    but a hand `ninja -C build_work/.../webkitgtk/build` would. Any compile must go through
    `make rebuild-webkitgtk-package`, which the JIT task (43) needs anyway.
- **Proof:** `make -n webkitgtk-package` exits 0, prints "Using previously built WebKitGTK.",
  packs the four debs at `2.54.0+ios6` from `build_stage/.../webkitgtk`, and contains no
  "modern". (Before the build tree was moved, the same dry run walked into setup, hydrate,
  DO_PATCH on `build_patch/webkitgtk`, cmake and ninja: the rename resolved, the tree was
  missing.) Epiphany's and Geary's builds both printed "Using previously built WebKitGTK."

### Deb names and versions

Unchanged: `libjavascriptcoregtk-4.1-0`, `libjavascriptcoregtk-4.1-dev`, `libwebkit2gtk-4.1-0`,
`libwebkit2gtk-4.1-dev`, newest 2.54.0+ios6, which is what the iPad has. The next WebKit
rebuild (the JIT task) takes +ios7.

## 2. Epiphany patch 0003 removed (45)

- `0003-ios-wayland-accessibility-address.patch` is out of `x11/ports/epiphany/patches/series`;
  the file is for the lead to `git rm`. The sync deleted the Procursus copy, and the rebuilt tree
  has only 0001, 0002 and 0004 applied (`*.patch.done`).
- `epiphany 43.1+ios7`, changelog entry in `build_info/epiphany.changelog`.
- Series checked against a fresh `epiphany-43.1.tar.xz`: applies, and no `AT_SPI` remains in
  `src/`.

## 3. Geary 0004 and 0003's GMime hunk removed (46)

- `0004-use-compatible-webkit-javascript-api.patch` is out of the series; the file is for the lead
  to `git rm`. Upstream calls `evaluate_javascript`, which the host valac 0.56.19's
  `webkit2gtk-4.1.vapi` has.
- `0003-use-host-vala-metadata-when-cross-compiling.patch` regenerated with `command diff` from
  upstream + 0001 + 0002: only the `meson.build` libhandy hunk is left, and the header paragraph
  about GMime is gone. Upstream defines `GMIME_STREAM_WRITE_STRING` only for GMime <= 3.2.7; the
  sysroot's `gmime-3.0.pc` says 3.2.15.
- Series checked against a fresh `geary-46.0.tar.xz`: applies (0001 with fuzz 1, as before).
- `geary 46.0+ios2`; new `build_info/geary.changelog` (46.0+ios1 has no entry, and it says so).

## 3b. Geary patch 0005 (found on the iPad)

geary +ios2 started, but logged `Attempted to add disallowed path to sandbox:
/home/pi/repos/Procursus-roothide/build_work/.../geary/build/src`. Cause, read in
`application-client.vala`: `is_installed` compares `exec_dir`, which Geary resolves with
`realpath()` (`/private/preboot/<hash>/dopamine-hgS2HV/procursus/usr/bin`), against the
unresolved prefix `/var/jb/usr`. On Dopamine `/var/jb` is a symlink, so the check always says
"not installed". Geary then takes its web extension (`libgeary-web-process.dylib`), plugins and
GSettings schema dir from the build tree, so its web views run without the web extension. This
has been true since 46.0+ios1. The one fix: resolve the prefix with `realpath()` as well
(new `0005-resolve-install-prefix-for-installed-check.patch`, upstream-safe, falls back to the
literal path). geary bumped to **46.0+ios3** with a changelog entry; +ios2 was only installed
for this test.

## 4. Builds

| package | version | how | result |
|---|---|---|---|
| webkitgtk (4 debs) | 2.54.0+ios6 | not rebuilt; tree and stage moved | rename needs no new bytes |
| epiphany | 43.1+ios7 | `make rebuild-epiphany-package` | built; only 0001, 0002, 0004 applied; no `xios-no-atspi` string in the stage |
| geary | 46.0+ios2, then +ios3 | `make rebuild-geary-package` | built; 0001-0003 applied; `libgeary-client-46.0.dylib` imports `webkit_web_view_evaluate_javascript` (was `run_javascript`). +ios3 adds 0005; its first attempt failed in valac codegen (a `realpath` expression as a property default), rewritten as a static helper, then built |

Both builds printed only the known build_base `LC_RPATH` warnings (work queue item 21).
`scan-deb-links.py --only epiphany,geary` found no undeclared library for either.
Debs: `build_dist/iphoneos-arm64-rootless/1900/epiphany/epiphany_43.1+ios7_iphoneos-arm64.deb`,
`build_dist/iphoneos-arm64-rootless/1900/geary/geary_46.0+ios2_iphoneos-arm64.deb`.

## 5. Tests on the iPad

iPad13,16 over Tailscale, 2026-12-08 evening, running KDE session (iosc, nested KWin), as
`mobile`, scratch in `/var/jb/var/mobile/tmp/wr-test` with a throwaway HOME. Installed from the
LAN repo: `epiphany 43.1+ios7` (upgrading the +ios6 that was there), and `geary` with eight
dependencies that were not installed (`libgmime-3.0-0`, `libfolks26`, `libgoa-1.0-0b`,
`libpeas-1.0-0`, `libgspell-1-2`, `gnome-keyring`, `libstemmer0d`, `xios-desktop-stublibs`).
WebKit stayed at 2.54.0+ios6.

- **Epiphany, a11y (45): pass.** `epiphany --private-instance https://example.com`: the page
  rendered (screenshot). The log has no "Can't connect to a11y bus" line (O2 saw it in every
  web process with +ios6). `at-spi-bus-launcher`, its dbus-daemon and `at-spi2-registryd` started
  with Epiphany, so the web process now reaches the real accessibility bus. After Epiphany was
  killed, its web process was gone within the next check (about 30 s).
- **WebGL (47): does not work.** https://get.webgl.org says "While your browser seems to
  support WebGL, it is disabled or unavailable". No crash report, no log line from WebKit. So
  WebGL is compiled in and exposed, but context creation fails quietly. Not investigated further
  (question 3).
- **Geary +ios2: started, then the bug of section 3b.** With no account, the window and the
  "Welcome to Geary" account dialog rendered; the log showed the build-tree sandbox critical.
- **Geary +ios3 (46): pass.** Fresh throwaway HOME with a fake account config (`geary.ini`,
  IMAP and SMTP on 127.0.0.1, nothing listening, no password): the critical is gone, the
  account and its Outbox appear, Geary asks for the password (cancelled) and then shows "login
  problem", as expected without a server. **Compose** opened the composer, a
  `WebKitWebProcess` started, and text typed into the body rendered in the WebKit editor
  (screenshot). Not tested: receiving or reading mail, since there is no account.
- **Cleanup:** Geary, `gnome-keyring-daemon` and the WebKit helpers stopped; `geary` and the
  eight dependencies purged (`dpkg -l` shows none of them); the test directory, the two run
  scripts and six screenshots on the iPad deleted. `epiphany 43.1+ios7` stays installed (it
  replaced the +ios6 that was there). Screenshots kept on the host:
  `/home/pi/scratch-webkit-rename/wr1.png` (example.com), `wr2.png` (get.webgl.org), `wr3.png`
  (Geary +ios2), `wr4.png`-`wr6.png` (Geary +ios3, composer with text).

## Files for the lead

`git rm` (tracked, gone or replaced):
- `x11/linux-build/recipes/webkitgtk-modern.mk`
- `x11/linux-build/recipes/hydrate-webkit-apple-sources-modern.sh`
- `x11/ports/webkitgtk-modern/` (all 35 files)
- `x11/linux-build/build-webkit-modern.sh`, `x11/linux-build/build-webkit-modern-inner.sh`
- `x11/ports/epiphany/patches/0003-ios-wayland-accessibility-address.patch`
- `x11/ports/geary/patches/0004-use-compatible-webkit-javascript-api.patch`

New paths to keep (untracked): `x11/linux-build/recipes/webkitgtk.mk`,
`x11/linux-build/recipes/hydrate-webkit-apple-sources.sh`, `x11/ports/webkitgtk/`,
`x11/ports/geary/patches/0005-resolve-install-prefix-for-installed-check.patch`,
`x11/linux-build/build_info/geary.changelog`, this file.

## Questions for the owner

1. **The orphaned 2.44.4 build tree.** `build_work/webkitgtk` from the deleted 2.44 recipe
   (sources only, never built, 357 MB) had to leave that name. It is in
   `/home/pi/scratch-webkit-rename/orphaned-2.44/`. Options: (a) delete it; (b) keep it.
   Recommended: (a); nothing can use it.
2. **O2's small WebKit notes** (the `install_name_tool ... || true` over every Mach-O, signing
   `WebKitNetworkProcess` with `general.xml` instead of the GPU profile, dropping
   `libxcomposite1`, `libxdamage1`, `libxrender1`, `libatk-bridge2.0-0` from the control, the
   hydrate script's download to a temp name). None needed a rebuild here. Options: (a) fold them
   into the JIT rebuild (43), which costs a WebKit rebuild anyway; (b) leave them. Recommended:
   (a).
3. **WebGL (47) fails quietly** on get.webgl.org. Options: (a) investigate inside the JIT task's
   WebKit rebuild (it needs a rebuild anyway to add logging or change the ANGLE route); (b) a
   separate WebGL task now, starting with `WEBKIT_DEBUG` logging from the web process and the
   EGL display the bundled ANGLE gets; (c) turn `ENABLE_WEBGL` off so pages don't see a broken
   WebGL. Recommended: (b) as a short read-only investigation first (no rebuild), then decide
   between fixing the route and (c).
