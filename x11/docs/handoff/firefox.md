# Firefox

Desktop Firefox (`browser/`, GTK3, Wayland only) for the Wayland desktops (KDE, GNOME, iosc),
started 2026-11-30 at the owner's request. It tracks the latest release, for security fixes.
ROADMAP item R26 points here.

## Current state (2026-12-01)

- **Update 2026-12-15:** the recipe is at **162.0+ios2** (MFSA 2026-136), installed on the iPad;
  the owner uses it. Report and tests: `x11/docs/update-reports/firefox-162.0.md`. The rest of
  this section describes 161.0.
- **Version:** Firefox 161.0 (released 2026-11-24). Source: `firefox-161.0.source.tar.xz`
  from ftp.mozilla.org, checked against the release's `SHA256SUMS`.
- **Works on the iPad (2026-12-01, KDE, package `+ios2`):** the browser
  window, example.com over HTTPS and Google load in content processes (prealloc, extension,
  privileged about and the JS oracle utility process run), the JIT runs, the user agent is
  `Mozilla/5.0 (X11; Linux x86_64; rv:161.0) Gecko/20100101 Firefox/161.0`. WebAssembly works
  from `+ios6` (0012 no longer turns it off; it was unavailable before). The branding says "Nightly" (no `--enable-official-branding`). Google
  and the process list were checked on a test copy of the tree; the installed package was
  checked on example.com (9 processes, no freebl error, no crash report).
- **GPU (2026-12-01, KDE; first on a test copy, then `+ios3`):** hardware WebRender and
  WebGL 1/2 on ANGLE Metal (about:support: "Compositing: WebRender", WebGL renderer "ANGLE
  (Apple, ANGLE Metal Renderer: Apple M1 GPU)"), with no prefs forced. The window is drawn
  through iosc's EGL shim into IOSurfaces. WebGL Aquarium runs at 60 fps with 500 fish, no
  crash. The native compositor (`WEBRENDER_COMPOSITOR`) stays blocklisted, as on desktop
  Linux by default. Firefox's own hardware decoding path on GTK is DMABUF/VA-API, which iOS
  doesn't have; patch 0015 brings in the VideoToolbox decoder instead (VP9 and H.264 in
  hardware, from `+ios5`). What it took: patch 0014 and ANGLE on `DYLD_LIBRARY_PATH` (below).
- **Package:** `firefox 161.0+ios3` (0001-0014, `gfxtest` kept, the wrapper's
  `DYLD_LIBRARY_PATH`) is built by `make rebuild-firefox-package` and installed on the iPad
  from the LAN repo; YouTube plays on it with GPU WebRender. `+ios4` adds
  `defaults/pref/xios-prefs.js` (AV1 off, see the benchmark). `+ios5` adds patch 0015
  (VideoToolbox) and signs with `build_info/firefox-ent.xml`; installed 2026-12-02, VP9 decoded by
  `AppleVTDecoder` up to 2160p (MOZ_LOG), 4.1% dropped over 20 s windowed at 720p60. `+ios6` (0012 without the wasm
  hunk) installed 2026-12-02: the wasm test passes on the installed package too. `+ios1`
  (0001-0008) crashed at startup.
- **Input seen while testing:** clicks and plain keys work; `iosc-input-test`'s Ctrl modifier
  and its `-T` text path did not reach Firefox's address bar (not looked into: test with the
  owner's keyboard first).
- **Layout:** `mach package`'s tree in `/var/jb/usr/lib/firefox` (`omni.ja`, no test files;
  `gfxtest` stays from `+ios2`, Firefox runs it at startup to probe GL);
  `/var/jb/usr/bin/firefox` is a script that puts `/var/jb/lib/angle` first on
  `DYLD_LIBRARY_PATH` (from `+ios3`) and execs it by its absolute path. Gecko and `gfxtest`
  dlopen `libEGL.dylib`/`libGLESv2.dylib` by bare name, which dyld finds only through that
  path: without it `gfxtest` says "libEGL missing" and everything falls back to software. Only
  the KDE launcher profile sets that path for apps. There is no
  `plugin-container`: as on Linux, child processes run the `firefox` binary itself
  (`-contentproc`, `MOZ_BROWSER_CAN_BE_CONTENTPROC`), found from `argv[0]`.
- **Signing:** `build_info/firefox-ent.xml` from `+ios5`: `iosc-gpu-client-ent.xml` (as
  epiphany, for WebRender's EGL) plus `com.apple.coremedia.allow-alternate-video-decoder-selection`
  (owner's OK, 2026-12-01), without which iOS 16 says VP9 isn't supported. Up to `+ios4`,
  `iosc-gpu-client-ent.xml`.
- **Files:** recipe `x11/linux-build/recipes/firefox.mk`, mozconfig template
  `x11/linux-build/build_info/firefox.mozconfig`, pkg-config wrapper
  `build_info/firefox-pkg-config.sh`, `firefox.control`/`.changelog`, patches
  `x11/ports/firefox/patches/`. Synced to Procursus; not committed.
- **Development tree:** for new patches, `git init` the recipe's `build_work/.../firefox`,
  `git add` each file before editing it, and export with `git diff` per patch. The recipe
  build re-extracts the tree, so export before running it.
- **Still to test on the iPad:** GNOME and iosc; keyboard and text input. `+ios3` is
  installed and plays YouTube with GPU WebRender (benchmark below).

### Patches

| Patch | What |
|---|---|
| 0001 | configure: offer `cairo-gtk3-wayland-only` on iOS (UIKit stays upstream's default); VA-API, Vulkan video and V4L2 decode only on Linux (they were on for any GTK build). |
| 0002 | build: Darwin platform code (IOSurface, `gfxMacUtils`, `ProcInfo.mm`) for every toolkit; the Mac font classes, `gfxPlatformMac`, geolocation's AppKit UI, EAGL and WebRender's Metal/ANGLE/CGL contexts only for Cocoa/UIKit. |
| 0003 | ipc: the Linux (posix_spawn) launcher; ExtensionKit, BrowserEngineKit and `be_kevent64` only for UIKit; `dom.ipc.backend.mach` off for GTK. |
| 0004 | js: Apple fast W^X (and BrowserEngineCore) only for iOS 17.4 and later. |
| 0005 | wayland-proxy: `SOCK_CLOEXEC`/`SOCK_NONBLOCK`/`accept4` through `fcntl` on Darwin. |
| 0006 | webrender: FreeType/fontconfig fonts (`--cfg xios_gtk` in Rust, `MOZ_WIDGET_GTK` in C++ and IPDL). |
| 0007 | ffmpeg: `IsLinuxHDR` guard matches its declaration. |
| 0008 | desktop runtime: Linux desktop user agent (not iPhone), profile in `~/.mozilla`, GRE next to the binary, no ExtensionKit sandbox, moz-icon; libxul exports no UIKit bootstrap hooks and links CoreGraphics. |
| 0009 | toolkit/library: link libwayland-client, libwayland-egl and `MOZ_WAYLAND_LIBS` on Darwin instead of the `mozwayland` stubs (two-level namespace kept the stubs). Device-checked 2026-12-01. |
| 0010 | ipc: shared memory as descriptors (`SharedMemoryPlatform_posix.cpp`), macOS's `posix_spawn` `LaunchApp` (iOS's is a stub), the parent gets each child's task port with `task_for_pid` for the Mach-rights broker, crash reporter thread id as a plain id (thread ports are immovable). |
| 0011 | webrender: GTK on iOS takes the Wayland compositors (the CoreAnimation path crashed in `NativeLayerRootWayland::AppendLayer`). |
| 0012 | js: JIT memory without `MAP_JIT` (reserve read/execute, `mprotect` flips, `MADV_FREE_REUSABLE` on writable pages), W^X kept in content processes. From `+ios6` wasm keeps Darwin's Mach exception-port traps, which work on iOS 16.6 (probe `machtrap.c`); earlier versions turned wasm off on an A10/17.6.1 EXC_GUARD result. |
| 0013 | nss-rs: `libfreebl3.dylib` on every Apple target. |
| 0015 | media: VideoToolbox decoders (`applemedia`) for GTK on iOS: planar software images as on UIKit (decoded in hardware, copied into YCbCr images); the decoder specification enables hardware as on macOS, using the keys the 27.2 SDK dates iOS 17 (they exist on iOS 16.6, so the SDK is patched instead: `ios-sdk` 0001, `x11/docs/ios-wiki/sdk-availability.md`); iOS 16 sessions answer -12900 to the "using hardware" query, so a codec then counts as hardware when `VTIsHardwareDecodeSupported` says so; no supplemental decoders to register on iOS; hardware gated by `media.hardware-video-decoding.enabled` instead of gfxVars (DMABUF on GTK); links IOSurface. Device-checked 2026-12-01. |
| 0014 | gl: on Darwin, the Wayland EGL display through `eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR)` (the shim refuses `eglGetDisplay(wl_display)`); `gfxtest` doesn't print an empty DRM render node (ANGLE reports `""`; the empty line made GfxInfo read `TEST_TYPE` as the device path, so the probe counted as failed and every GPU feature was blocklisted with `FEATURE_FAILURE_GLXTEST_FAILED`). Device-checked 2026-12-01. |
| 0019 | widget/gtk: `BufferSurface.cpp` includes `WidgetUtilsGtk.h` (162 calls `GdkIsWaylandDisplay` there and only got the declaration from Linux's unified build). |
| 0020 | uniffi: build the desktop app-services components (search, suggest, logins, autofill, tabs) for GTK on iOS; 162 left them out on every iOS target, and the search service failed to start. |
| 0021 | widget: the GTK pinch delta, not the macOS one `XP_DARWIN` picked: every update of a trackpad pinch came out as 0 and was dropped, so nothing zoomed. |

## Audio (2026-12-04, `+ios9`)

- **Through PulseAudio** (patch 0018, `--enable-audio-backends=pulseaudio` in the mozconfig).
  Upstream picks cubeb's AudioUnit backend for any Darwin target. In `+ios8` and earlier the
  parent process opened RemoteIO itself: no sound (RemoteIO from a plain process is silent,
  guide section 9), and its audio session interrupted `xios-audiod`'s, whose unit then stopped
  rendering while still "running". Mixxx, which streams without a pause, stayed silent until the
  desktop restarted. Reproduced with `xios-audiod`'s `render_calls` frozen once Firefox started.
- **Verified on `+ios9`:** Firefox shows as PulseAudio sink input `firefox`. Its 660 Hz test file
  and a 440 Hz PortAudio tone (256 frames, 10 ms, as Mixxx) were both recorded on `xios.monitor`.
  `xios-audiod` kept rendering, with no silent run in the mix. Two partial 10 ms dips in the
  440 Hz tone line up with Firefox's own stream restarting (loop) and being killed; probably the
  edge click of that stream, not a dropout (not proven).
- **Not tested yet:** YouTube by ear, Mixxx itself alongside Firefox, the stutter the owner heard
  in Mixxx while searching Google. With `+ios8` and a light PortAudio client, loading a Google
  search gave no glitch; one 5 ms gap came when Firefox exited (its session going away).
- `xios-audio-server 0.1.9-1` also restarts `xios-audiod`'s unit when it stops rendering while
  clients send (500 ms, backoff 1-30 s), so any other RemoteIO user can only cause a short gap.

## Decisions

- **Desktop Firefox on GTK/Wayland, not upstream's iOS target** (owner, 2026-11-30). Upstream's
  `mobile/ios` uses the UIKit widget and needs its own native shell (tabs, address bar), and it
  runs outside the Wayland desktops. With GTK we get the real Firefox UI, extensions and
  profiles, at the cost of porting GTK code that nobody has built for a Darwin target.
- **Target iOS 16.0, SDK 27.2.** Upstream's minimum is iOS 18.4; the iPad runs 16.6. The C and
  C++ compilers get `-Werror=unguarded-availability-new`, so upstream code that calls an API
  newer than 16.0 without an availability check fails to compile instead of crashing on the
  iPad. The SDK is the patched 27.2 that `x11/tools/install-swift-toolchain.sh` installs.
- **Multi-process from the start, no single-process step.** Reynard (below) runs single
  process because iOS apps can't start helper processes without BrowserEngineKit. That doesn't
  apply here: Firefox runs from `/var/jb`, unsandboxed, and WebKitGTK's web processes already
  run on the iPad. Upstream's iOS child launch can't be used: `IosProcessLauncher` goes through
  ExtensionKit/BrowserEngineKit (`ipc/glue/ExtensionKitUtils.mm`, iOS 17.4 and later, app
  extensions only). macOS's launch checks in a Mach service with `bootstrap_check_in`, which
  launchd refuses for names without a plist. The plan is the plain POSIX launcher Linux uses
  (spawn, socketpair, inherited descriptors). Still to check: which handle and shared-memory
  transport `XP_DARWIN` selects in `ipc/chromium` (Mach ports on macOS), and patch it to the
  descriptor path where needed. Single process (`MOZ_FORCE_DISABLE_E10S=1`) stays available
  for debugging.
- **No content sandbox** (`--disable-sandbox`): macOS's seatbelt profiles don't apply to a
  GTK build, and the iPad runs it unsandboxed.
- **For now:** system allocator (`--disable-jemalloc`), no RLBox wasm sandboxing
  (`--without-wasm-sandboxed-libraries`, it needs a wasm-capable clang and a WASI sysroot), no
  LTO (23 GB of RAM), no crash reporter or updater.

## Build notes

- **build_base headers (guide 8.75).** GLib, GTK, Pango and DBus report
  `-I<build_base>/var/jb/usr/include` in their cflags, and that directory's macOS libc headers
  (`AvailabilityInternal.h`, `sys/*`) shadowed the 27.2 SDK's: the first build failed in
  `malloc/_malloc_type.h` (`use of undeclared identifier 'macos'`). The recipe's pkg-config is
  `build_info/firefox-pkg-config.sh`, which turns that one flag into `-idirafter`, so the SDK's
  headers win and the ones only build_base has (`libintl.h`, `ffi.h`) are still found.

- **Where the tree lives.** `build_work/.../firefox` (on disk; `/tmp` is a 12 GB tmpfs and a
  build needs well over that), objdir `obj/` inside it, as the recipe lays it out.
- **compiler-rt.** The host clang has no Darwin runtime, so `@available` checks
  (`___isPlatformVersionAtLeast`, first seen in llama.cpp's Metal code in `libmozinference`)
  didn't link. The mozconfig links the Swift toolchain's `libclang_rt.ios.a`, as Apple's clang
  does by itself. Procursus's vendored copy (`build_tools/lib`) lacks that symbol.
- **Build cycles.** About an hour on 8 cores from clean. `mach build --keep-going` doesn't
  collect much: make stops at the first failing directory of a tier, so it takes one cycle per
  batch of errors.
- **Libraries.** Procursus libraries have `@rpath` install names; the mozconfig adds
  `-Wl,-rpath,/var/jb/usr/lib` (as other packages do). The firefox binaries find their own
  libraries through `@executable_path`, which comes after that rpath: a system library with
  the name of a bundled one (`libnss3`, `libmozglue`, ...) would win. None exists today.
- **No iOS 17.4 frameworks.** BrowserEngineKit/BrowserEngineCore were hard-linked for any iOS
  target, which dyld refuses on 16.6. Check `otool -L libxul.dylib` after a build.

### How Darwin and GTK code are split

GTK on iOS defines both `XP_DARWIN`/`XP_IOS` and `MOZ_WIDGET_GTK`, a combination upstream
never builds. The rule used so far:

- **Darwin platform code stays:** Mach, kqueue, IOSurface (`MacIOSurface`,
  `MacIOSurfaceImage`, built for any Darwin target instead of only Cocoa/UIKit), `ProcInfo.mm`
  (Linux's reads `/proc`), CoreAudio.
- **Runtime behaviour follows the desktop:** `XP_IOS` branches that act as the UIKit app (iPhone
  user agent, UIKitDirProvider, GRE inside `GeckoView.framework`) are guarded with
  `!MOZ_WIDGET_GTK` (patch 0008).
- **Toolkit code follows GTK:** the gfx platform (`gfxPlatformGtk`, `Factory`'s font types) and
  fonts are fontconfig and FreeType everywhere, Gecko and
  WebRender (`SystemFontListEntry` in `PContent.ipdl`, `Moz2DImageRenderer.cpp`). WebRender's
  Rust crates choose CoreText with `cfg(target_os = "ios")`; those cfgs now read
  `all(target_os = "ios", not(xios_gtk))` and the mozconfig passes `--cfg xios_gtk`, so they
  take the generic Unix path. Core Animation layers stay Cocoa/UIKit only.
- **UIKit-only iOS code is guarded by `MOZ_WIDGET_UIKIT`, not `XP_IOS`:** the ExtensionKit
  launcher and its XPC/BrowserEngineKit state (`GeckoChildProcessHost`, `ExtensionKitUtils.mm`),
  `be_kevent64`.
- **Linux-only code gets a Darwin fallback where it's small:** the Wayland proxy's
  `SOCK_CLOEXEC`/`SOCK_NONBLOCK`/`accept4` through `fcntl`.
- **IPC transport:** `dom.ipc.backend.mach` defaults to false with GTK, so channels are
  socketpairs (posix_spawn can't hand a Mach port to the child).
- **Shared memory and Mach rights (patch 0010).** Darwin's shared memory is Mach memory entries
  and its socket channels move Mach rights with the parent as broker, using each child's task
  port (macOS gets it through `bootstrap_check_in`, which iOS launchd refuses). GTK on iOS uses
  descriptors for shared memory (Wayland's `wl_shm` needs them; names
  `/org.mozilla.ipc.<pid>.<n>` fit Darwin's 31 characters) and keeps the broker for the other
  Mach rights: the parent calls `task_for_pid` after `posix_spawn`, which works because every
  Firefox process has `get-task-allow` (`linux-build/probes-ios-platform/`; no new entitlement).
  Rights that can't move on iOS 15+ must not be sent: thread and task control ports (the crash
  reporter sent the main thread's port and every content process died at startup).
- **JIT memory on iOS 16 (patch 0012):** see `x11/docs/ios-wiki/jit-memory.md`. `MAP_JIT` is
  EINVAL; `mprotect` flips work whatever the pages' starting protection (this doc said "only if
  mapped executable first" until 2026-12-02: wrong); `mmap(MAP_FIXED)` over pages that were
  executable fails with ENOMEM; `MADV_FREE_REUSABLE` is EINVAL unless the pages are writable;
  RWX pages fault on the first instruction fetch, so W^X must stay on (Firefox turns it off in
  content processes elsewhere).
- **WebAssembly (`+ios6`):** checked on a signed test copy of the tree, 2026-12-02: a module
  validates and runs, 1000 of 1000 out-of-bounds loads become catchable `RuntimeError`s
  (Mach exception handler), a memory grows to 1 GiB and is writable, and 8 separate 1 GiB
  memories fit before "out of memory" (a catchable error, no crash).
- **Debugging crashes on the iPad:** reports land in `/var/mobile/Library/Logs/CrashReporter`
  (delete them after reading). Symbolize libxul offsets with
  `llvm-symbolizer --obj=obj/dist/bin/libxul.dylib`. A `MOZ_CRASH` stores its line number at
  address 0 and leaves its reason string's address in `x0`: subtract libxul's load address
  and read the string from the file.
- **Cargo and vendored crates:** cargo doesn't notice edits to `third_party/rust` crates (it
  treats them as immutable, and `libgkrust.d` doesn't list them). After editing one, delete
  its `obj/aarch64-apple-ios/release/.fingerprint/<crate>-*` and `libgkrust.a`, and update its
  `.cargo-checksum.json` entry.
- **JIT write protection:** `JS_USE_APPLE_FAST_WX` (MAP_JIT with
  `be_memory_inline_jit_restrict_*`, iOS 17.4 and later) is off for iOS targets below 17.4, so
  SpiderMonkey uses its generic `mprotect` W^X, the scheme `mozjs-jit-plan.md` found working.
- **Fixed upstream inconsistencies** that only show with this combination: `IsLinuxHDR`'s
  definition guard didn't match its declaration (needs `MOZ_USE_HWDECODE`), and
  `ImageContainer.h` declared `DMABUFSurfaceImage` in an `#elif` after `XP_DARWIN`.

## Configure results worth knowing

Where iOS and GTK overlap, configure picked: the GTK widget (`MOZ_WIDGET_GTK`), Wayland,
`XP_IOS`/`XP_DARWIN`/`XP_UNIX`, CoreAudio for audio (`MOZ_AUDIOUNIT_RUST`; may be fine on iOS,
or switch to cubeb's PulseAudio backend for the desktop's mixer), DBus (`dbus-1` is in
build_base), `MOZ_FFMPEG` (dlopen of a system FFmpeg) and WebDriver.

## Video

- **YouTube.** Ladybird already plays YouTube on the iPad, so playing it is a question of
  decoders and the media pipeline, not of the sites.
- **Software decoders.** Firefox ships its own (ffvpx: VP8, VP9, Opus, Vorbis, FLAC; dav1d:
  AV1). They decode on the CPU, so they make the codecs work but they don't give hardware
  decode.
- **What the M1 iPad decodes in hardware on iOS 16.6, through VideoToolbox:**
  - **H.264 and HEVC:** yes.
  - **AV1:** no. The M1 has no AV1 decoder; it arrived with M3/A17 Pro.
  - **VP9:** yes, but only for a process signed with
    `com.apple.coremedia.allow-alternate-video-decoder-selection` (owner-approved for Firefox;
    `build_info/firefox-ent.xml`). macOS's `VTRegisterSupplementalVideoDecoderIfAvailable`
    doesn't exist on iOS 16. Details: `x11/docs/ios-wiki/videotoolbox.md`.
- **Hardware decode in Firefox (patch 0015, `+ios5`).** Firefox's VideoToolbox decoder
  (`AppleDecoderModule`, `AppleVTDecoder`) was built only for Cocoa and UIKit. With 0015 it is
  built for GTK on iOS and comes before ffvpx in the content process (Firefox decodes media
  there; no RDD process here). Frames are copied into ordinary YCbCr images, as UIKit does;
  macOS hands the IOSurfaces to the compositor instead (`MacIOSurfaceImage`), which our GTK
  WebRender path can't show yet. That copy and its upload are most of what Firefox still
  spends on video. `MOZ_LOG=PlatformDecoderModule:4` shows `AppleVTDecoder` callbacks when it
  is used; its "Failed to copy image data" lines are logged on success too
  (`MediaResult::Logged`).
- **Getting hardware decode on YouTube.** YouTube prefers AV1, then VP9. AV1 is off from `+ios4`
  (`media.av1.enabled=false` in `xios-prefs.js`), so YouTube serves VP9, which the signed
  build decodes in hardware. No h264ify-style prefs are needed.

### YouTube benchmark: YouTube app, Ladybird, Firefox (2026-12-01)

Same video (Big Buck Bunny 60fps 4K, `aqz-KE-bpKQ`), full screen, system volume 0, a fixed
quality per run, 60 s windows starting between 1:10 and 2:30 into the video. CPU from
`proc_pid_rusage` over the window (`ps` can't read the YouTube app or KWin on iOS), as % of
one core; "total" is every process on the iPad. Idle: 16% (app paused), 20% (KDE desktop).

- **YouTube app:** frames from its "Stats for nerds" (a drop rate), read on screenshots.
- **Ladybird `+ios8` and Firefox `+ios3`, in KDE:** `getVideoPlaybackQuality()` read through
  each browser's DevTools server (Firefox `--start-debugger-server` with
  `devtools.debugger.remote-enabled`; Ladybird's Inspect > Enable DevTools), which leaves
  `navigator.webdriver` false. Under Marionette it is true, and YouTube stops serving
  segments after about a minute ("Something went wrong").
- **Don't measure with `IOSC_EGL_DEBUG=1`:** the shim then locks every frame's IOSurface after
  the fence, which waits for the GPU. A first Firefox run with it dropped about 21% at every
  resolution (about 48 fps shown).

| Quality | YouTube app | Ladybird | Firefox, AV1 on | Firefox, AV1 off (`+ios4`) | Firefox, VideoToolbox (0015) |
|---|---|---|---|---|---|
| 720p60 | | | | VP9: 0.2% dropped; 77%, total 148% | |
| 1080p60 | VP9 (hardware): 0 dropped; app 20% + mediaserverd 22%, total 87% | AV1 (dav1d in its MediaServer, 74%): 0 dropped; total 188% | AV1 (dav1d): 4%, 26%, 24% dropped in three runs (16-23% with 8 dav1d threads); Firefox 117-127%, total 176-190% | VP9: 0% and 4% dropped; 71-75%, total 129-131% | VP9: 2.5% dropped; Firefox 65% + mediaserverd 16%, total 155% |
| 1440p60 | VP9: 0; 19% + 24%, total 91% | VP9 (VideoToolbox, VideoDecoderServer 10%): 0; total 193% | VP9: 3.8% and 0% dropped; 70-72%, total 142-147% | same as AV1 on | VP9: 0 dropped; 67% + 18%, total 150% |
| 2160p60 | VP9 (stepped down to 1440p60 part of the time): 0; 21% + 24%, total 91% | VP9 (VideoToolbox): 0; total 192% | VP9: 0 dropped; 81%, total 169% | same | VP9: 0 dropped; 58% + 23%, total 167% |

- Firefox's AV1 path is the weak one, and not for lack of CPU: in the content process
  (Firefox decodes media there, there is no RDD process) dav1d's four worker threads ran at
  about 20% each, all at normal priority 31, and the NEON routines are in libxul (537
  `dav1d_*_neon` symbols). `media.av1.force-thread-count=8` didn't help. Cause not found.
- YouTube serves AV1 whenever the browser says it supports it, up to 1080p (Ladybird reports
  AV1 as not smooth and still gets it). So `+ios4` turns AV1 off by default
  (`defaults/pref/xios-prefs.js`); YouTube then serves VP9, which Firefox plays smoothly.
  Video offered only in AV1 won't play; `media.av1.enabled` turns it back on.
- With VideoToolbox (0015, a signed test copy of the tree), Firefox's content process
  falls from about 52-60% to about 31% of a core and 1440p/2160p play with no drops, but
  mediaserverd takes 16-23% (as for the YouTube app), so the total barely moves. What Firefox
  still spends is mostly copying each decoded frame into a YCbCr image and uploading it;
  showing the decoder's IOSurfaces directly (through `EGL_ANGLE_iosurface_client_buffer`, as
  iosc's clients do) would remove that. Not started.
- The VideoToolbox column varies from run to run. The build against the patched SDK (same
  decoder code) dropped 4.3%, 7.2% and 0.2% at 1080p/1440p/2160p with the YouTube app playing
  in the background, then 5.4%, 0.4% and 4.8% with it closed (Firefox 61-67%, mediaserverd
  14-22%, total 143-185%). So expect 0-7% dropped at 60 fps, not a steady 0; the YouTube app
  and Ladybird stay at 0.
- backboardd (iOS display and input) uses 18-32% of a core during playback in every client
  (4% with the app paused), so part of each total is the system's own display work.

## JIT

Comparisons already in the repo:

- **SpiderMonkey 115:** `x11/docs/mozjs-jit-plan.md`. W^X by `mprotect` works; MAP_JIT and
  persistent RWX don't on the A10.
- **JavaScriptCore in bun:** `x11/docs/opencode-bun-spike.md`.
- **OpenJDK:** `x11/docs/handoff/openjdk.md`, with narrow JIT entitlements.

Another to compare against: Reynard, Gecko about 155, on iOS 12 (below). For Firefox 161:

- **Pref on `XP_IOS`:** `javascript.options.main_process_disable_jit` defaults to true.
- **Startup:** `nsXPConnect::InitJSEngine` calls `JS::DisableJitBackend()` on `XP_IOS`.
- **Executable memory:** check what `js/src/jit/ProcessExecutableMemory.cpp` does on iOS
  (MAP_JIT, `pthread_jit_write_protect_np`) against what this iPad (M1, iOS 16.6) allows.
- **Code size:** `MaxCodeBytesPerProcess`. Reynard cut it to 140 MB for the iOS 12 address
  space.

## Prior art: Reynard

[Bemly/firefox-ios12](https://github.com/Bemly/firefox-ios12) is a fork of
minh-ton/reynard-browser. It runs Gecko (about Fx 155) on jailbroken iOS 12 with `mobile/ios`
and the UIKit widget, under a Swift shell.

- **Single process:** forced parent-process loads (`nsDocShell::CanLoadInParentProcess`),
  `dom.ipc.processPrelaunch.enabled=false`, compositor in-process,
  `layers.gpu-process.enabled=false`.
- **JIT:** both iOS defaults above patched; MAP_JIT dropped (EINVAL on their kernel), with a
  retry at hint 0; W^X by `mprotect`. It works because the binary is signed as a platform
  binary (AppSync and ldid); `dynamic-codesigning` made no difference. Ion runs about 18x
  faster than the interpreter.
- **Rendering:** software WebRender by default. GL WebRender crashed in AGXGLDriver on heavy
  pages.
- **Video:** H.264 720p through VideoToolbox.
- **Build:** RLBox needs a wasm clang and a WASI sysroot; they use WASI SDK 33.

## Video calls and screen sharing (owner, 2026-12-10; not started)

Owner request: Firefox can't join a Google Meet call. The owner wants calls to work with the
**iPad camera and microphone**, and **screen sharing in every desktop, starting with niri**,
then KDE and GNOME (iosc too where it makes sense). Not started: **postponed to the port-review
task** (owner, 2026-12-10).

What is known before any investigation:
- **WebRTC is not built** (found 2026-12-23: `RTCPeerConnection is not defined`): `webrtc_default` in
  `toolkit/moz.configure` turns it off for targets it doesn't know, iOS included. The first step is
  `--enable-webrtc` in `build_info/firefox.mozconfig` and fixing what doesn't compile (Ladybird's
  WebRTC was cut for wrong iOS gates in a Rust crate, ROADMAP R22). Then check `about:webrtc`.
- Microphone: Firefox uses PulseAudio. KDE and GNOME have `xios_mic` (xios-mediad); niri has
  PipeWire's `xios_mic` through pipewire-pulse.
- Camera: Firefox on Linux finds cameras through V4L2, or the camera portal plus PipeWire. The iPad
  has neither. Needed: a camera source that passes the iPad camera through to Linux apps. The Xios
  app already has `CameraBroker.swift`; check what it serves. The likely shape is a PipeWire video
  source node fed by the app or xios-mediad, plus the xdg-desktop-portal Camera interface, or a
  V4L2 emulation if Firefox needs one.
- Screen sharing on Wayland: Firefox asks `xdg-desktop-portal` (ScreenCast), and the compositor's
  portal backend streams frames through **PipeWire**.
  - **niri** (first): niri has its own ScreenCast support (xdg-desktop-portal-gnome style D-Bus
    plus PipeWire), and PipeWire already runs in the niri session. Check that niri's screencast
    feature was built, the portal frontend, and which portal backend niri uses. Noctalia's own
    screen-sharing helpers are a different thing and stay off (niri-noctalia.md, answer 15).
  - **KDE**: `xdg-desktop-portal-kde +ios2` (built, not installed) plus KWin's screencast plugin.
    It needs a PipeWire daemon in the KDE session for video only, beside PulseAudio, which keeps
    handling sound.
  - **GNOME**: xdg-desktop-portal-gnome plus Mutter's ScreenCast (Mutter's PipeWire support), with
    PipeWire in the GNOME session.
  - Frames: our compositors hold IOSurfaces, so the PipeWire streams start as shared-memory copies;
    zero-copy is a later step.
- Related open item: the xdg-desktop-portal frontend itself (PORT_REVIEW work queue, earlier items).

Plan when started: (1) find why Meet fails and fix joining with the microphone only; (2) camera
source; (3) screen sharing in niri; (4) KDE; (5) GNOME. Test with a real Meet call joined from the iPad
alone (Meet works with one participant; owner, 2026-12-10): no second device needed. The self view
shows the camera, and Meet's own presenting view shows the shared screen.

## Plan

1. Compile: fix GTK code that assumes Linux (`XP_LINUX`, `/proc`, the Linux sandbox, DRM),
   choosing per subsystem whether GTK or Darwin code wins. Fonts through fontconfig and
   FreeType (GTK's platform), not CoreText.
2. Link, package (`/var/jb/usr/lib/firefox`, `/usr/bin/firefox`, `.desktop` file,
   entitlements), sign.
3. Run on the iPad, multi-process: child launch through the POSIX launcher, handle and
   shared-memory transport.
4. JIT (see above).
5. Video: VideoToolbox for H.264/HEVC, ffvpx/dav1d for the rest. Audio: CoreAudio or
   PulseAudio. GPU WebRender over ANGLE/EGL (as iosc's clients), software WebRender first.
6. Later: RLBox (WASI SDK), jemalloc, LTO, follow each release (every four weeks).
