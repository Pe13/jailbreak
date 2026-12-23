# GPU, EGL and buffers

iOS has Metal and IOSurface; it has no DRM, GBM, dmabuf, Mesa hardware driver or GLX. Every
GL client here draws through **ANGLE** (GLES on Metal), behind **our iosc EGL shim**, which
turns a Wayland EGL window into a swapchain of IOSurface buffers that iosc composites. The
chain and the shim's contract: `x11/docs/qtwayland-angle-iosurface.md`. Which GL library to use
for what, with measurements: `x11/docs/handoff/gpu-backends.md`.

**Short version:** sign the process that creates the EGL display with at least
`com.apple.security.iokit-user-client-class` (our `build_info/iosc-gpu-client-ent.xml` has
it); load `/var/jb/lib/angle` first; get the display with
`eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR, wl_display)`; allocate shared buffers as
IOSurfaces (ARGB8888, linear), never through DRM/GBM/dmabuf, and pass them to other processes
as Mach ports, not IDs; flush explicitly, and wait on fences with `GL_SYNC_FLUSH_COMMANDS_BIT`.

Below, "ANGLE" means a fact about ANGLE on Metal, "shim" one about our shim. In
`/var/jb/lib/angle`, `libEGL.angle.dylib` is the real ANGLE; `libEGL.dylib` (and the `.so`,
`.so.1`, `.2.dylib` links) is the shim (`jg-egl-results-2026-12-02.txt`).

## No DRM, GBM or dmabuf

- **You see:** a crash on a null `drmDevice()` or `dmabufAttributes()`; `QRhiGles2: Failed to
  create temporary context` / `Failed to create RHI` from a KWin feature that draws nothing;
  `xwayland-glamor-gbm.c: call to undeclared function 'gbm_device_get_backend_name'`;
  Firefox's GPU features blocklisted until its probe stopped printing an empty render node.
- **Fact:** `/dev/dri` doesn't exist (`sys-limits-results-2026-12-02.txt`). **Unverified:**
  that ANGLE has no dmabuf queries (so a format list taken from the EGL display is empty) and
  reports the DRM render node as `""` (observed in KWin and Firefox; no probe).
- **In code:** IOSurface buffers instead. In KWin: `ioscGpuAllocator()` with
  `DRM_FORMAT_ARGB8888` and `DRM_FORMAT_MOD_LINEAR` only, `importIoscBufferAsTexture()`
  (FIX_STRATEGIES 8.63). Xwayland: `xwayland-glamor-iosurface.c`, and keep `gbm` unresolved
  on Darwin even when `gbm.pc` exists in `build_base` (8.11). Firefox: patch 0014.

## The display needs `iokit-user-client-class`

- **You see:** `EGL_NO_DISPLAY` with `eglGetError()` still `EGL_SUCCESS`; Qt prints
  `qt.qpa.wayland: EGL not available` and runs without GL (Mixxx: `Initializing without
  OpenGL`).
- **Fact:** the ANGLE Metal display
  (`eglGetPlatformDisplayEXT(EGL_PLATFORM_ANGLE_ANGLE, EGL_DEFAULT_DISPLAY,
  {…TYPE_METAL_ANGLE})`) fails that way in a process without
  `com.apple.security.iokit-user-client-class` (the classes `AGXDeviceUserClient`,
  `IOGPUDeviceUserClient`, `IOSurfaceRootUserClient`, `IOSurfaceSendRight`,
  `IOSurfaceAcceleratorClient`). With only that key, the display initialises (EGL 1.5; ANGLE
  2.1.28223 when probed) and a GLES 3.0 pbuffer context is current ("ANGLE Metal Renderer: Apple M1 GPU").
  Same for root and `mobile`, through the real ANGLE or the shim.
- **Source:** iOS 16.6, 2026-12-02: `jg-egl.c`, `jg-egl-results-2026-12-02.txt`.
- **Unverified:** what the other keys of `iosc-gpu-client-ent.xml` are needed for (IOSurface
  sharing with iosc, the event broker); and that QtGui executables need
  `platform-application`. `qtwayland-angle-iosurface.md` says they do; the entitlement file's
  comment and `x11/docs/handoff/kde-kf6.md` say otherwise. A process that loads UIKit with
  the GPU entitlements and no `platform-application` gets a working display (`jg-egl`); check
  with a real QtGui binary signed both ways.
- **In code:** `$(call SIGN,<pkg>,iosc-gpu-client-ent.xml,,,nogeneral)` on the executable that
  creates the display, not on libraries; a wrapper exporting `DYLD_LIBRARY_PATH` with
  `/var/jb/lib/angle` (FIX_STRATEGIES 8.72; Firefox `firefox-ent.xml`).

## **Unverified:** one Metal display per process (ANGLE)

- **You see:** a second display request in a process returns `EGL_NO_DISPLAY` with
  `eglGetError()` still `EGL_SUCCESS`; Qt then says `EGL not available` (KWin, 2026-07: its
  backend and Qt's QPA each asked for a display).
- **Fact:** not reproduced. Real ANGLE returns the same display for repeated requests, with
  the same or different attributes, and a second, working display for a different native
  display (`jg-egl-results-2026-12-02.txt`). Through the shim, signed exactly like
  `kwin_wayland` and connected to the running KDE desktop: two Wayland displays, Wayland then
  Metal, and Metal then Wayland all returned the same working display, with a context current
  on each (`ent-egl-wayland.c`, `ent-egl-wayland-results-2026-12-02.txt`). The shim caches
  the process's display since commit 4ef068ab and has no switch to bypass the cache, so it
  hides any second request. `EGL_NO_DISPLAY` + `EGL_SUCCESS` is exactly what a missing
  entitlement produces, so KWin's failure may have come from a differently signed caller.
- **To check:** log both of KWin's calls (arguments, thread) with `IOSC_EGL_DEBUG` in a build
  without the cache.
- **In code:** the shim's cache is harmless; keep it.

## Getting a Wayland EGL display (shim)

- **You see:** `eglGetDisplay(wl_display)` returns `EGL_NO_DISPLAY` (Firefox: `NO_DISPLAY` in
  its GL setup).
- **Fact:** the shim hands out a Wayland display only through `eglGetPlatformDisplay`/`...EXT`
  with `EGL_PLATFORM_WAYLAND_KHR`; for plain `eglGetDisplay` it logs `iosc_egl: eglGetDisplay
  cannot carry a Wayland pointer; use eglGetPlatformDisplay*`. Real ANGLE refuses
  `EGL_PLATFORM_WAYLAND_KHR` outright (`EGL_BAD_ATTRIBUTE`), so Wayland clients need the shim.
- **Source:** `x11/wayland/iosc_egl_shim.c` (that message); `ent-egl-wayland-results-2026-12-02.txt`.
- **In code:** call `eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR, wl_display, NULL)`
  (Firefox patch 0014). GTK, Qt and SDL already do.

## No native fences; flush explicitly (ANGLE)

- **You see:** an app frozen with no CPU use, the main thread in `glClientWaitSync` under
  `rx::mtl::CommandQueue::waitUntilSerialCompleted` (Console froze when its last tab closed:
  libadwaita renders a thumbnail off screen).
- **Fact** (observed, **Unverified** by a probe): ANGLE on Metal has no native
  (`EGL_ANDROID_native_fence_sync`) fences, so code relying on one to flush (KWin's
  `EGLNativeFence`) flushes nothing; a fence waited on with flags `0` that was never flushed
  waits forever. Check: `eglQueryString(EGL_EXTENSIONS)` on the real ANGLE, then an unflushed
  `glClientWaitSync` with a timeout.
- **In code:** `glFlush()` where upstream relies on a native fence (FIX_STRATEGIES 8.63);
  `GL_SYNC_FLUSH_COMMANDS_BIT` when waiting (8.60,
  `x11/ports/gtk4/patches/0003-gskglframe-flush-before-waiting-on-fence.patch`). Diagnose a
  hang with `lldb` on the device, `thread backtrace all`.

## Share IOSurfaces between processes by Mach port, not by ID

- **You see:** `IOSurfaceLookup(id)` returns NULL in the receiving process, although the ID is
  right and the sender still holds the surface. Firefox logs `Failed to look up MacIOSurface`.
- **Fact:** on iOS 16.6, `IOSurfaceLookup` finds a surface only in a process that already
  holds it. Across processes it returns NULL, also for surfaces created with
  `kIOSurfaceIsGlobal`, for VideoToolbox's decoded frames (NV12, created with
  `kIOSurfaceIsGlobal` as Firefox asks), and as root. A Mach send right works:
  `IOSurfaceCreateMachPort` in the owner, the right copied out of the owner's task
  (`task_for_pid` + `mach_port_extract_right`, `MACH_MSG_TYPE_COPY_SEND`), then
  `IOSurfaceLookupFromMachPort` gives the same surface and its pixels. After that import,
  `IOSurfaceLookup` by ID works in the receiver while it holds the surface.
- **Also:** a process signed with no entitlements can't create IOSurfaces at all:
  `IOSurfaceCreate` returns NULL and a VideoToolbox decode fails with -12780. Signed with
  `firefox-ent.xml` it can (which key that needs is **Unverified**; the IOKit user-client
  keys of "The display needs `iokit-user-client-class`" are the likely ones).
- **Source:** iOS 16.6, 2026-12-02, as `mobile`, signed with `firefox-ent.xml`:
  `x11/linux-build/probes-ios-platform/iosurface-lookup.c`,
  `iosurface-lookup-results-2026-12-02.txt`.
- **In code:** send a port, never only the ID. A send right can't cross a Unix socket, so
  the receiver extracts it from the sender's task by pid, as iosc does for Wayland clients
  (`iosc_iosurface.create_buffer` carries the port name: `x11/wayland/iosc_iosurface.c`,
  Xwayland's `x11/linux-build/recipes/build_info/xwayland-glamor-iosurface.c`). Code ported from macOS that sends IDs (Firefox's
  `SurfaceDescriptorMacIOSurface`) has to attach the port; Firefox's socket IPC already moves
  Mach rights this way (`processes-and-ipc.md`).

## IOSurface textures are GL origin

- **You see:** content upside down after switching a dmabuf path to IOSurfaces.
- **Fact** (observed in KWin, **Unverified** by a probe): dmabuf textures carry a FlipY
  transform in KWin; IOSurface textures don't need one. Check with a render-and-readback probe.
- **In code:** turn off upstream's vertical flips on that path (FIX_STRATEGIES 8.63).

## Qt Quick must be told to use OpenGL

Qt defaults to Metal on Apple platforms and crashes on a Wayland window:
`apple-target-in-upstream-code.md`, "Qt".
