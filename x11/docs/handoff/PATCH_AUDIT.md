# Patch audit (2026-11-25)

Every patch in `x11/ports/*/patches` was read, changed lines only (the long new-file bodies of crispy-doom's touch controls, PortAudio's iOS host API and KWin's tablet/`<expected>` files were skimmed). Of the KDE fix scripts in `linux-build/recipes/*-ios-fixes.sh`, the small ones were read in part, and the large ones (KWin, Plasma) by their comments and by the measurement below. `linux-build/patches`: mutter and gnome-settings-daemon in part, bun in part, the rest not. `recipes-ladybird/` (the creator's old series) and Ladybird's own series are being replaced by the 2026.48 port and are not covered.
The audit itself changed nothing; section 7 says what has been fixed since. **[V]** = checked on this host that day; everything else is from reading only. No device was available.

The lessons are in `AGENT_GUIDE.md`, section 15.

## 1. Real bugs in our patches
| Port | Problem | Better |
|---|---|---|
| swayimg 0001 **[V, read in the tree]** | `FdTimer::reset` starts a detached thread that keeps `this`. Destroying the timer frees the object the thread then reads, and it may write to a descriptor number already reused. One thread per reset. | Drop the patch's timer and event code: epoll-shim has `timerfd` and `eventfd`, and wayland, mako and fuzzel already use it. |
| waybar 0002 **[V, read]** | The time zone is `$TZ` or else `UTC`, so the clock is wrong when the session doesn't export `TZ`. The session profile does export it in login shells. | Read `/var/db/timezone/localtime` as `launch-gnome-session.sh` does. |
| gnome-session 0001 | Crash-loop limit cut from 60 s to 3 s, with no reason given. A component that crashes every 4 s restarts forever. | Upstream's value; fix whatever was crashing. |
| foot 0001, fuzzel 0002 | `sem_init` returns ENOSYS on iOS, so all render and match workers are turned off. Correct, but single-threaded. | A small semaphore on mutex + condition variable in the shared compat header; keep the workers. |
| fuzzel 0002 | `exit_on_kb_focus_loss = false` hides a missing focus event in iosc. Also strips an absolute `WAYLAND_DISPLAY`. | Fix iosc's focus. |
| imv 0009 **[V]** | `assert(eglInitialize(...))`: the calls disappear with `NDEBUG`. Latent: our build is `debug`, `b_ndebug=false`. | Call, then check the result. |
| gtk4 0002 | `(EGLNativeDisplayType)(intptr_t)ptr` silences the compiler; where that type is 32-bit the pointer is cut. | Use the platform-display entry point, as imv 0004 and SDL do. |
| epiphany 0001 **[V]** | Says iOS has no `newlocale`. It does, in `<xlocale.h>`. Language names go untranslated and every name counts as valid. | One include: the original file passes a syntax check with it. |
| epiphany 0004 | Never creates the portal, even with a session bus. | Only when there is no bus. |
| portmidi 0001 | `micros_per_host_tick` is an integer: 0 on a 125/3 clock (inherited from upstream). | `double`. |
| plasma-workspace script | `Q_EMIT ActivationToken(id, QString())` sends an empty token, so a notification click can't raise its window. | Skip the signal, or use a real xdg-activation token. |

## 2. Not needed any more
| Patch | Evidence |
|---|---|
| openttd 0004-0024 (`clang14-*`, 21 patches) | **[V]** Reverted together, 33 of the affected files were syntax-checked with our clang 23. Six failed, all for a missing `<sstream>`: keep 0007 and the include part of 0008, drop the rest. |
| curl 0001 | **[V]** `CURL_VERIFY_RUNTIMELIBS` already does nothing when `$cross_compiling` is `yes`. |
| plasma-workspace: `kioworkers` disabled | **[V]** The reason given ("our kio is built without D-Bus") is out of date: `kio.mk` has `USE_DBUS=ON`, and `KDirNotify` and `ForwardingWorkerBase` are in the sysroot. Not built or tested. |
| mpv 0001 | It hid a bad symbol binding in hardware-decoder enumeration. `+ios6` enumerates (`--hwdec=videotoolbox-copy`) and works. |
| epiphany 0003 | Fakes an accessibility address to avoid a null display in WebKit. The null check is webkitgtk 0014; check that webkitgtk-modern has it before dropping. |
| webkitgtk-modern 0036 | Superseded by 0040, by its own description. |
| nettle 0001 | Keeps two exports its own header says nothing imports. Second look: it is a deliberate, documented export superset of the package it replaces. Keep. |
| webkitgtk (the whole 2.44 series) | epiphany and geary use webkitgtk-modern, and there is no webkitgtk deb in `build_dist`. |
| harfbuzz 0001, mesa 0001 | **[V]** Not applied to our trees; no recipe of ours uses them. |
| angle, amethyst-ios, babl, gegl, gexiv2, gimp, krita-lager, libreoffice, openjdk21, tigervnc-xserver | **[V]** No recipe of that name here (skip list or the creator's Docker scripts). |
| gnome-settings-daemon power stubs | The `power` plugin is in `disabled_plugins` in the same patch. |
| gnome-shell's Rsvg stub | librsvg is in our sysroot. Whether its typelib is on the device wasn't checked. |
| imv 0002 | Starts a private Xwayland from the launcher. 0003-0010 made the native path work, but the wrapper still prefers Xwayland. |
| krita 0003-0008, 0011, 0012 (`qt66-*`) | Written for Qt 6.6; ours is 6.10. Not compiled without them. 0009 and 0013 stay: our lcms2 is 2.12 **[V]**. |
| nautilus 0001 | Still needed while GLib is 2.78 **[V]**, but `(x ? 0 : 0)` should be a deleted line and a comment. |

krita 0020 has no `.done` file in the current build tree, but the `+ios6` package contains it **[V]**.

## 3. Works, but at the wrong layer
- **The same shim again and again:** `pipe2` in 6 ports (sdl2, sdl3, swayimg, tofi, fuzzel, waybar), `<threads.h>`/`<uchar.h>` in 3 (foot, fuzzel, tofi) plus `uchar` in basu, `itimerspec` in 3, `strchrnul` in 2, an sd-login shim in 2 (accountsservice, libgdm), C++23 pieces in kwin, btop, openttd, kate, plasma-workspace, xdg-desktop-portal-kde and swayimg. One compat package in the sysroot would replace them; KWin's `<expected>` is the model.
- **Toolchain faults patched per package:** no compiler-rt (`__muloti4`, both webkitgtk series); the cctools driver adds a link flag that fails `-Werror` probes (gexiv2); Procursus's XPC headers clash with Foundation (webkitgtk 0006/0007, physfs, transmission).
- **Compositor faults patched in clients:** tofi 0002 (seat version), fuzzel 0002 (focus), gtk4 0004 (late `wl_surface.enter`, well explained).
- **WebKit without JIT or Gigacage** (webkitgtk-modern 0003, 0011, 0020): on 2026-11-25 a probe on the iPad got 32 GiB of address space with `com.apple.developer.kernel.extended-virtual-addressing`, and ran code written to read/write memory and then made executable, under entitlements we already use. Both limits can be retried.
- **Literal `/var/jb`** in libepoxy, sdl2, sdl3, ibus, xwayland, nwg-look, gnome-shell, epiphany, webkitgtk, imv. `DO_PATCH` replaces `@MEMO_PREFIX@`, as libffi and tigervnc-xserver use.
- **Never-true conditions as a switch:** `'iosdisabled'` (zathura), `'_ios_force_portal'` (libadwaita), `macosx_NOTIOS` (openjdk21), `if false` (pulseaudio), `x = x` (gtk3, gtk4).
- **Unconditional deletions** where a guard would do: accountsservice's version script (prints a fixed version), evolution-data-server's linker flags, tracker's `year_modifier`, waybar's modules, tigervnc's inverted `if(APPLE)`.
- **History kept as a series:** imv 0005 is corrected by 0006-0011, openttd spends 21 patches on one subject. Squash by topic.
- **Cosmetic:** thunar renames the app, mesa-demos changes the window size and deletes comments.

## 4. Mechanics
- **`DO_PATCH` cannot fail.** It is a shell `for` loop whose exit status is the last patch's: a failed patch in the middle is skipped and the build goes on. It applies every file in `build_patch/<pkg>` by name and never reads `series`. **[V, read]** In today's trees every listed patch is applied and reverses cleanly, except those named above, kwin 0003's CMake hunk (overwritten by the fix script's here-document) and portmidi (a mail series, can't be reversed as one).
- **KDE fix scripts** (about 40 files, 500 KB) edit sources with regular expressions. KWin, libplasma, konsole, kate, kpty, kscreen and powerdevil fail when an edit finds nothing. plasma-workspace and plasma-desktop only log it. **[V]** On a fresh 6.7.5 extract with every `replace()` tracked: plasma-workspace 21 edits match nothing, plasma-desktop 9, plasma-mobile 3; 10 edits target files that no longer exist; 4 report `PORT-TODO`. Some are superseded X11 edits. These look like lost behaviour and need a look: plasma-workspace `desktopview.cpp` (layer window) and `shellcorona.cpp` (previous window), the pager's X11 branch, taskmanager `parentPid`, and plasma-mobile's Folio application list.
- These scripts should become port patches, one package at a time, starting with plasma-workspace and plasma-desktop.

## 5. Models to copy
libffi 0001, gtk4 0003, qtbase 0001-0004, vte 0001, tofi 0003, pulseaudio 0001 (`pa_get_binary_name`), mozjs 0004/0005, kiconthemes 0001/0002, kwin 0001/0002, wesnoth 0002-0004, openjdk21 0005/0006, zero-ad 0002, gnome-desktop 0002, gcr3 0001, pasteboard-utils 0001, neofetch 0001, foot 0001 (the pty part), the konsole, kate and kpty scripts, and the CVE backports (flac, libsndfile, libxslt).

Fine as they are, nothing to note: appstream, basu 0002/0003, btop, colord, crispy-doom, dunst, exo, fcft, folks, gjs, geary, geoclue, gnome-font-viewer, gnome-terminal, gnome-text-editor, grim, gwenview, kate 0001, libdazzle, libglu, libsigcplusplus, libwnck3, mako, mpv 0002-0004, nghttp2, okular, p11-kit, pango, papers, plasma-workspace 0001, polkit, slurp, swaybg, tofi 0001, transmission 0001, upower, warzone2100, wayland, wesnoth 0001, xdg-desktop-portal-kde, xfce4-session, xwayland 0002-0005, zero-ad, zero-ad-fcollada. `qt610-cve` (11 diffs, upstream CVE fixes) was not read.

## 6. Suggested order
1. Make `DO_PATCH` stop on the first failure, and make plasma-workspace and plasma-desktop fail like KWin's script.
2. Section 1, from the top.
3. Section 2: the openttd, curl, mpv, nettle and webkitgtk removals need one build each.
4. The shared compat package.

## 7. Fixed since (2026-11-25; what was tested on the iPad is in ROADMAP R23)
- **`DO_PATCH`** stops on a failed patch. Tested on throwaway trees, then every setup that can run alone (100 of them) was run on freshly extracted sources: all pass. Not run that way: mutter, python3, qtbase, zero-ad-fcollada, tigervnc-xserver (their setups have other dependencies or write into the sysroot).
- **Plasma scripts (workspace, desktop, mobile):** every missed edit (41 + 19 + 11, counting `re.sub` and missing files, which the first measurement did not) was looked at, and any edit that matches nothing now fails the script. None was lost behaviour worth restoring: upstream 6.7 has its own X11 guards, moved the code, or the matching 6.7 edit exists further down. They are deleted (about 600 lines); the patched 6.7.5 trees are identical to what the old scripts made. Reasons that have ended, for later: Klipper's barcode page is cut though prison is now built; kicker on Wayland no longer calls `requestActivate()` after 6.7 made it X11-only (upstream's choice).
- **swayimg `+ios2`:** `timerfd`/`eventfd` from epoll-shim. Besides the use-after-free, the old pipe was never drained, so an expired status timer would have kept waking the loop.
- **waybar `+ios2`:** zone from `/var/db/timezone/localtime`.
- **gnome-session `+ios2`:** upstream's 60 s crash limit. A component that really does crash twice a minute now ends in the failure screen: watch for it.
- **imv `+ios14`, epiphany `+ios5`, openttd `+ios3`:** see sections 1 and 2; OpenTTD's 27 patches are 7.

- **Packaged later the same day:** foot `+ios4` and fuzzel `+ios2` (workers back, on `recipes/xios-semaphore.h`, stress-tested on the host with ThreadSanitizer), epiphany `+ios6` (portal created when there is a session bus), portmidi `+ios2` (microseconds per tick as a double). With `--only foot` or `--only fuzzel` the sync leaves the shared header out; sync it too.

Corrections: plasma-workspace's empty activation token is in the X11-only branch; on Wayland upstream asks KWin for a real token, so nothing is wrong. gtk4 0002's cast sits in a fallback reached only when the platform-display call fails, and every GTK app depends on it: change it with the iPad at hand.

Still to do in section 1: fuzzel focus (needs iosc work and the iPad), gtk4 0002. Section 2: everything except OpenTTD. mpv 0001 and `kioworkers` need the iPad.
