# Which GPU library to use: findings of December 2026

Measured 2026-12-22/23 on the iPad Air 5 (M1, iOS 16.6) in the KDE session. **Decision (owner,
2026-12-23): leave everything as it is.** GLES programs stay on ANGLE, old desktop-GL programs on
gl4es; no program moves to plain Metal or needs a newer GL. Numbers are fps from our own small test
programs unless stated, so use them to compare, not to predict an app.

**gl4es is the default for X11 programs since 2026-12-24 (owner).** `/var/jb/usr/lib/libGL.1.dylib`
comes from the `gl4es` package (`x11/ports/gl4es/dispatch`) and picks the library:

| The program | gets |
|---|---|
| can use the GPU | gl4es, OpenGL 2.1 |
| asks for a context above 2.1 (`glXCreateContextAttribsARB`) | WineMetalGL, 4.1; Mesa if that fails |
| lacks the GPU entitlements (`iosc-gpu-client-ent.xml`) | Mesa, software, 3.3 |

- By hand: `gl4es`, `metalgl` or `mesa <program>`. `XIOS_GL_DEBUG=1` prints the choice.
- Mesa's own file is diverted to `lib/mesa/`; removing `gl4es` brings it back. As fast as gl4es
  loaded directly (glxgears 6,400 to 6,550 fps with both).
- gl4es can't draw from two threads at once (mesa-demos `glthreads`, `sharedtex_mt`) or to GLX
  pixmaps made from an FBConfig; use `metalgl` or `mesa` for the first and `mesa` for the second.
- Mesa called `shmdt` when a context went away, which iOS answers by killing the program. The
  dispatcher ignores that signal.

## The libraries

| Library | Offers | Use |
|---|---|---|
| ANGLE (`angle`) | GLES 3 on Metal | everything on Wayland |
| gl4es (default) | GL 2.1 on ANGLE, X11 | old desktop-GL programs; usually the fastest |
| WineMetalGL (automatic above GL 2.1) | GL 4.1 on Metal, X11 | programs that need GL 3 or newer |

- **gl4es against WineMetalGL (GL 2.1):** many draws 675/226, immediate mode 522/62, sprites 394/237,
  shader 455/358, mesh 388/375; WineMetalGL wins display lists (392/624) and uploads (945/1965).
- **ANGLE against WineMetalGL (GLES 3):** draws 654/311, state switches 315/220, streamed buffers
  242/112, blur 169/48; WineMetalGL wins uploads (739/1705) and a heavy shader (472/828).
- **Why more layers can be faster:** everything ends in Metal calls, so what counts is how many draws
  and how much CPU work each layer makes. WineMetalGL spent about 2.4 times ANGLE's CPU per draw.
- **Shader maths:** before iOS 18 Metal has only "fast" or "safe" maths. WineMetalGL uses safe.
  `WINEMETALGL_SAFE_MATH=0` took its blur from 48 to 204 and the shader from 828 to 908, but fast
  maths may give wrong results with infinities and NaN.

## A newer GL in gl4es: not worth it

It is built around GLES 2 and lacks 51 of the 84 functions GL 3.0 added and most of 3.1 to 3.3.
Reporting a higher version would make programs call functions that don't exist. No package gains a
feature from it: Warzone 2100 and Krita use GLES directly, and Mixxx's textured waveforms are off
because Qt is built for GLES only (a port of that renderer to GLES 3 would bring them back).

## Plain Metal

- **SDL3 (not adopted):** its stock Metal renderer is slower than its GLES one on ANGLE (sprites 441
  against 1,435, mixed shapes 96 against 395) because it doesn't merge neighbouring draws. With
  merging added: sprites 1,275, mixed 1,160, video-like upload 1,033 against 1,165.
- **Qt Quick (not adopted):** light scenes tie at 60 fps. With 6,000 shapes: GLES 46, stock Metal 32.
  Qt creates and frees small Metal buffers every frame and rebuilds its binding record per draw; with
  both fixed, 48, and 5 to 20% less CPU than GLES in the scenes that were heavy, but more memory
  (270 MB against 160). Real KDE apps were not tried. Not worth patches carried through every Qt update.
- Programs would present Metal frames through `x11/wayland/xios_metal_layer.{h,m}`.
- **Metallibs (skipped, owner):** they only save start-up time, not frame rate.

The patches are kept on the build host in `~/scratch/metalgl/patches`: `sdl3-metal.patch`,
`qtbase-metal-on-wayland.patch`, `qtbase-metal-faster.patch`. They are not in git.

## ANGLE

- Built from source with CMake since `+xios7` (`recipes/angle.mk`), no Metal compiler needed.
- **Bug fixed in `+xios8` (patch 0004):** draws from client memory lost geometry (522 of 2,000 shapes
  in the test) because a pool of 160 tiny vertex buffers was recycled in the middle of a draw. gl4es's
  sprites went from 18 to 393 fps. The same code is still upstream on 2026-12-23, so
  the patch stays.
- `LIBGL_BATCH=1-1000` crashes gl4es in ANGLE's memmove; batching is off by default. Not fixed.

**`2.1.0+git20261207.a7c6690+es3-16+xios1` (2026-12-23): ANGLE of Chrome 159 stable, `a7c6690`** (2.1.29422, 1,199 commits newer).
Follow the commit a stable Chrome uses, not the tip: its branch keeps getting security fixes. The
recipe says where to look it up.
- Brings `bfbd2ccf3` (write past the end of an index buffer) and `dc4157ee4` (use after free when an
  allocation fails). They matter because Firefox runs web pages' WebGL on this library.
- **Speed is the same as `+xios8`:** blur 176/169 fps, shader 455/451, draws 441-509/506, gl4es
  sprites 381/392, WebGL animation at the display's rate with both. No geometry lost (0 of 2,000).
- KDE, niri, GNOME and Firefox start and draw on it. Ladybird not tested (not installed).
- **Shader bounds checks (`+xios3`, patch 0006):** fast maths let Metal's compiler remove them.
  `cc266b6f0` turned fast maths off for that (here: blur 176 to 40 fps, shader 449 to 332), but
  `caa138cd3` replaced it a week later: fast maths stay on and the index is hidden from the compiler.
  0006 backports that one and `7c075bfe6`. Same speed in the six GLES tests; shaders that do nothing
  but pick array elements lose about 3% (uniforms) and 12% (local arrays, 59 to 52 draws/s). ANGLE's
  own test for the hole doesn't trigger it on the iPad with or without the patch. GNOME, KDE
  and Firefox's WebGL run on it.
- **Not reported upstream:** 0004 and 0005 fix bugs that are still in ANGLE (0005's cause is their issue
  6844). Chromium's AI policy (`agents/ai_policy.md`) wants a person, not an agent, to answer the
  reviewers. Drafts: `~/scratch/metalgl/reports/` on the build host.
- Patch 0003 can go once the chosen commit has `bb1301f6d`.

**Bug fixed in `+xios2` (patch 0005):** in Firefox, WebGL `readPixels` after a draw could return zeros
just after start (4 or 5 of the first 30 canvases, with the old ANGLE too). Contexts share one Metal
queue, and ANGLE took a finished command buffer to mean that all lower-numbered ones were finished,
even another context's that wasn't sent yet, so the read didn't wait. Now each buffer is tracked:
no bad read in 3 runs of about 200 canvases, same speed. Any program with several contexts could
hit it. The same code is still upstream on 2026-12-23.
