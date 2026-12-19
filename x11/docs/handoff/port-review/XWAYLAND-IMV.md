# Work queue item 16: Xwayland border clamp, imv (questions 56, 57, 58)

2026-12-08, one agent. Owner answers (fourth round): 56 yes, 57 yes, 58 "yes, if it really
tidies the code". Findings behind them: `O11.md` (xwayland rows 1-4, imv rows 1-5).

Device: iPad over Tailscale, the running KDE session. KWin's Xwayland was restarted once by
killing it (KWin kept running and started the new binary on the next X client). Test files in
`/var/jb/var/mobile/tmp/xrtest`, deleted afterwards.

## 1. xwayland 24.1.14+ios12 (question 56)

### What was wrong
- ANGLE-Metal has no texture border clamp (`gles-border-clamp.c`, O11). Upstream glamor
  refuses to start on GLES without `GL_OES_texture_border_clamp`; patch 0002 only turned that
  into a warning.
- `glamor_set_composite_texture` still set `GL_CLAMP_TO_BORDER` for every RepeatNone picture.
  ANGLE rejects it (GL_INVALID_ENUM) and the wrap stays GL_REPEAT, so a transformed picture
  sampled the texture again outside its edges.
- Upstream glamor has no "GLES without border clamp" path in 24.1. It does have the shader
  path this needs: `RepeatFix + RepeatNone` in `rel_sampler_rgba/rgbx` returns transparent
  outside [0,1). glamor already uses it for large pixmaps and for alpha-less transformed
  RepeatNone pictures (`glamor_render.c:636-645`).
- `glamor_program.c`'s render programs (glyphs and simple composites) refuse transformed
  sources (`glamor_program.c:674`) and set no wrap mode, so they never sample outside the
  picture. Untransformed composites are clipped to the source picture. Only the transformed
  path in `glamor_render.c` needed the change. Gradients have their own shader.

### Fix (patch 0002 rewritten, not a new patch on top of it)
- `glamor_priv->has_texture_border_clamp`: true for desktop GL, GLES 3.2, or either
  extension.
- Without it, RepeatNone sets `GL_CLAMP_TO_EDGE`, and a transformed RepeatNone picture takes
  the existing `RepeatFix` shader path (the same condition upstream uses for alpha-less
  formats, widened by `|| !has_texture_border_clamp`).
- The startup line is now `(II) glamor: no texture border clamp, RepeatNone is done in the
  shader`.
- What still differs from real border clamp: with a bilinear filter, the edge is cut at the
  picture border instead of fading over half a pixel. The patch header says so.

### Same build
- **Scanner:** a native file points `dependency('wayland-scanner', native: true)` at
  `WAYLAND_NATIVE_ROOT`, as `wayland-protocols.mk` does. The meson log now says
  `Build-time dependency wayland-scanner found: YES 1.24.0` (it was the host's 1.26.0). The
  comment in `xwayland.mk` was rewritten. That comment had an uncommitted edit from someone
  else; it now describes the new setup.
- **Patch 0001:** `@MEMO_PREFIX@/bin/sh` instead of `/var/jb/bin/sh`. The built binary has
  the string `/var/jb/bin/sh`.
- The series (0001-0007) applies to a fresh 24.1.14 tarball.

### Test on the iPad
Test client `xrender-repeatnone.c` (Xlib + XRender, built in scratch, not kept). It fills a
gray window, then draws a 64x64 ARGB picture with RepeatNone twice: scaled 2x with
FilterNearest into a 280x280 box, and rotated 30 degrees with FilterBilinear into another
280x280 box. Then it reads the window back with XGetImage.

| | +ios11 (before) | +ios12 (after) |
|---|---|---|
| Scaled box, right of the image (200,100) | ffffff (repeated image) | 808080 (gray) |
| Scaled box, below the image (84,250) | ffffff | 808080 |
| Scaled box, far corner (290,310) | ff0000 (repeated left edge) | 808080 |
| Rotated box, corners (325,45), (595,315) | ffffff | 808080 |
| Non-gray pixels outside the scaled image | 62016 | 0 |
| Inside the image (red edge, white centre) | correct | correct |

- Screenshots (grim) agree. Before: both boxes are filled edge to edge with tiled copies of
  the image (stripes, and diagonal stripes for the rotated one). After: one 128x128 image and
  one rotated 64x64 image on gray.
- Also checked after the update: xterm draws its text, glxgears runs (about 420 FPS on
  llvmpipe, window drawn), and Dolphin with `QT_QPA_PLATFORM=xcb` draws its full window
  (sidebar, icons, toolbar) under Xwayland.
- A standalone `Xwayland :9 -verbose 3` printed the new info line, and also
  `glamor: dropping stale GL error 0x502 before probing depth 8`. That is GL_INVALID_OPERATION,
  so patch 0005's stale error does not come from border clamp (that was GL_INVALID_ENUM, and
  `CLAMP_TO_BORDER` is no longer called). See question 3.
- Installed: xwayland 24.1.14+ios12 (it was +ios11 before).

## 2. imv 5.0.1+ios15 (questions 57, 58)

### Patch series: 11 patches down to 4
| new | from | why |
|---|---|---|
| 0001-ios-meson-and-stat-portability | 0001 | unchanged |
| (deleted) | 0002 | question 57: the private-Xwayland launcher. The `imv` script is upstream's again: `imv-wayland` when `WAYLAND_DISPLAY` is set, otherwise `imv-x11`. |
| 0002-ios-wayland-gles-egl | 0003 + 0004 + 0009 | 0009 removed 0004's fallbacks to the core EGL calls and added the checks, so it corrects 0004. 0003 changes the same function. |
| (dropped) | 0006 | the "GL_VERSION can transiently be NULL" check. `load_gl_functions` runs after `eglMakeCurrent`, which 0002 now checks. |
| 0003-ios-gles2-canvas | 0005 + 0007 + 0008 + 0010 + 0011 | 0007 replaced 0005's BGRA upload, 0008 fixed 0005's shader for desktop GL, 0010 replaced 0005's tile upload, and 0011 removed 0005's no-op macros. Each corrected 0005. |
| 0004-ios-link-wayland-glesv2 | new (replaces four `install_name_tool ... \|\| true` lines) | see below |

- The squashed patches were made from trees with the old patches applied, using `command diff`.
  The code is unchanged: the new series applied to fresh sources is identical (`diff -r`) to
  the old series with 0002 and 0006 left out, plus the meson change.
- **Header correction.** The old 0004 said `EGLNativeWindowType` is "not pointer-sized" on this
  build. That is wrong: ANGLE's `eglplatform.h` has `typedef void *EGLNativeWindowType` for
  `__APPLE__`. The real reason is in the wiki (`gpu-and-egl.md`, "Getting a Wayland EGL
  display"): the Xios EGL shim gives a Wayland display only through `eglGetPlatformDisplay*`,
  and real ANGLE has no Wayland platform. The new 0002's header says that.
- **Linking (0004).** All of imv's GL code is in its common static library, which took the
  `gl` dependency and linked Mesa's libGL into every program. On Darwin the common library now
  gets only the GL headers (`partial_dependency(compile_args, includes)`). `imv-wayland` links
  `glesv2`, which is ANGLE, and `imv-x11` keeps `gl`. `otool -L`: imv-wayland has
  `/var/jb/lib/angle/libEGL.dylib` and `libGLESv2.dylib` and no libGL; imv-x11 has
  `@rpath/libGL.1.dylib`; imv-msg links no GL.
- **imv-compat.h.** It is not moved into a patch. xios-compat (FIX_STRATEGIES 8.79) has both
  things it provided: `xios-wordexp.h`, whose reallocs are checked, and `xios-timers.h`
  (SIGEV_THREAD with CLOCK_MONOTONIC, which is what imv's key repeat uses). The recipe
  force-includes both and depends on `xios-compat`, like `grim.mk`. `nm -u` shows no
  `wordexp` or `timer_*` imports. `build_info/imv-compat.h` is no longer used.
- **One addition:** `-D_DARWIN_C_SOURCE` in imv's `c_args`. imv builds with
  `-D_XOPEN_SOURCE=700`, which hides `pthread_cond_timedwait_relative_np` and `NSIG` from
  `xios-timers.h`. The first build failed with "call to undeclared function
  'pthread_cond_timedwait_relative_np'" and "undeclared identifier 'NSIG'". See question 1.
- `build_info/imv.changelog` is new (none existed). The control's description no longer says
  "Xwayland fallback".

### Test on the iPad (KDE session, as mobile, `DISPLAY` unset)
- `imv -W 900 -H 700 t.png t.jpg t.gif`. The launcher ran `imv-wayland` (ps). Log: iosc_egl
  bound, a 900x700 window surface, the Metal fence enabled, no warning.
- PNG drawn (grim). `imv-msg <pid> zoom 3` zoomed in. `pan 200 150` moved the image (a
  black margin appeared at the top left). `next` showed the JPEG drawn correctly.
- **GIF did not open.** `next` from the JPEG went back to the PNG. This build has no GIF
  backend: `-Dlibnsgif=disabled`, and libnsgif is not packaged. This was the same before. See
  question 2.
- `quit` over IPC ended it, and its IPC socket was removed.
- `/tmp/.X11-unix`: the listing before and after the run is identical (only `/tmp`'s own mtime
  changed). No Xwayland was started. imv-wayland links no X library.
- imv and libturbojpeg0 were installed for the test and purged afterwards (neither was
  installed before). Not tested: zoom out at a small scale (see question 4), and imv-x11.

## Questions for the owner

1. **(xios-compat, low) `xios-timers.h` under strict feature macros.** A port that defines
   `_XOPEN_SOURCE` or `_POSIX_C_SOURCE` can't use it as is, because it needs
   `pthread_cond_timedwait_relative_np` and `NSIG`, which Darwin then hides. imv got
   `-D_DARWIN_C_SOURCE` in its recipe. Options:
   - (a) Make the header work in that mode: declare `pthread_cond_timedwait_relative_np`
     itself, and fall back to `__DARWIN_NSIG`. Add a test built with `-D_XOPEN_SOURCE=700`.
     Then drop imv's define at its next rebuild.
   - (b) Keep defining `_DARWIN_C_SOURCE` in each port that needs it, and say so in 8.79.

   Recommended: (a). Every later port moved to xios-timers would otherwise hit the same thing
   (mako, wayland and swayimg are on the migration list).
2. **(imv, low) GIF and BMP.** imv opens PNG and JPEG only. GIF and BMP need libnsgif and
   libnsbmp (small NetSurf C libraries, built from source), and nothing packages them. Package
   them and enable `-Dlibnsgif`/`-Dlibnsbmp`? Recommended: yes, as its own small task, if you
   want imv for GIFs. Otherwise leave it.
3. **(xwayland, low) The stale GL error that patch 0005 drains** is GL_INVALID_OPERATION
   (0x502) before the depth-8 format probe. It is not from border clamp. Options:
   - (a) Find the call that leaves it, using `GL_KHR_debug` output in a debug run, fix that
     call, and drop 0005.
   - (b) Keep 0005 and only log the code once at the default verbosity (O11's suggestion).

   Recommended: (a). Without the cause, 0005 could also hide a real failure.
4. **(imv, low, [R]) No mipmaps on GLES.** `load_gl_functions` loads `glGenerateMipmap` only
   when `atoi(GL_VERSION) >= 3`. ANGLE's string starts with "OpenGL ES 3.0", so `atoi` gives
   0, mipmaps are never made, and an image zoomed far out is minified without them (shimmer
   and aliasing). `glGenerateMipmap` is core in GLES 2. Fix: on the GLES path, load it
   unconditionally (one line in patch 0002). Read in the code, not seen on the device.
   Recommended: yes, at the next imv rebuild.
5. **(device) A stale `/tmp/.X11-unix/X1`** (`srwx------ mobile`, 2026-12-06 23:37) is still
   there; O11 saw it too. Nothing listens on it. It is probably left over from the old imv
   fallback's private Xwayland. Delete it? iOS also clears it at the next reboot, because
   `/tmp` is `/private/var/tmp`. Recommended: delete. It is not mine, so I left it.
6. **(imv, low) No default config.** The package rule copies only `bin` and `share`, so the
   default `imv_config` that meson installs is not shipped. imv runs without it, using
   built-in defaults. Ship it at the next rebuild? Recommended: yes.

## Tracked files to delete (the lead or the owner; agents can't)
- `x11/ports/imv/patches/0002-ios-xwayland-wrapper.patch`
- `x11/ports/imv/patches/0003-ios-wayland-gles-context.patch`
- `x11/ports/imv/patches/0004-ios-wayland-platform-egl.patch`
- `x11/ports/imv/patches/0005-ios-gles2-canvas.patch`
- `x11/ports/imv/patches/0006-ios-null-gl-version.patch`
- `x11/ports/imv/patches/0007-ios-cairo-rgba-upload.patch`
- `x11/ports/imv/patches/0008-ios-cross-gl-shader.patch`
- `x11/ports/imv/patches/0009-ios-require-platform-egl.patch`
- `x11/ports/imv/patches/0010-ios-contiguous-bitmap-tiles.patch`
- `x11/ports/imv/patches/0011-ios-remove-gles-dead-fallbacks.patch`
- `x11/linux-build/build_info/imv-compat.h`

All of these are out of the series, and the sync already removed the old patches from
`build_patch/imv`. The Procursus copy of `imv-compat.h` goes at the next sync after the
jailbreak file is deleted.

## Files changed
- `x11/ports/xwayland/patches/0001-os-rootless-popen-shell.patch`,
  `0002-glamor-gles-border-clamp-optional.patch` (rewritten; same file name).
- `x11/linux-build/recipes/xwayland.mk`, `x11/linux-build/build_info/xwayland.changelog`.
- `x11/ports/imv/patches/series`, new `0002-ios-wayland-gles-egl.patch`,
  `0003-ios-gles2-canvas.patch`, `0004-ios-link-wayland-glesv2.patch`.
- `x11/linux-build/recipes/imv.mk`, `x11/linux-build/build_info/imv.control`, new
  `x11/linux-build/build_info/imv.changelog`.

## Wiki
O11's proposed `gpu-and-egl.md` entry "ANGLE-Metal has no texture border clamp" still waits for
your approval. If you approve it, its "In code" line can point at xwayland +ios12 patch 0002 as
the example.
