// ent-egl-wayland: reproduce KWin's "two displays in one process" through the iosc EGL shim.
// KWin's backend and Qt's QPA each call eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR, wl_display, NULL)
// on the shim (/var/jb/lib/angle/libEGL.dylib, source x11/wayland/iosc_egl_shim.c), which maps it to ONE
// cached ANGLE-Metal display. This probe opens N wl_display connections to the running compositor
// (connect, roundtrip, disconnect; no registry, no windows) and asks the shim for displays.
// Everything is declared by hand and dlopen'ed (no EGL/wayland headers). Libraries: wayland from
// /var/jb/usr/lib, EGL from the path in argv[1].
// Usage: ent-egl-wayland <libEGL path> <mode>
//   wlwl       - two wl_displays -> two eglGetPlatformDisplay(WAYLAND_KHR) -> init both -> pbuffer ctx on each
//   wlwl-ext   - the same through eglGetPlatformDisplayEXT
//   wlangle    - one wl_display (Wayland) first, then ANGLE/Metal via eglGetPlatformDisplay(ANGLE_ANGLE)
//   anglewl    - ANGLE/Metal first, then Wayland
//   wlangle-ext- like wlangle, via eglGetPlatformDisplayEXT with EGLint attribs
// Env: XDG_RUNTIME_DIR=/var/jb/tmp/xios-kde-runtime WAYLAND_DISPLAY=kwin-ios-test (set by the caller),
//      IOSC_EGL_DEBUG=1 traces the shim, DYLD_LIBRARY_PATH=/var/jb/lib/angle:/var/jb/usr/lib.
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//          -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk ent-egl-wayland.c -o ent-egl-wayland
// Sign:  ldid -S<kwin_wayland's entitlements, from `ldid -e` on the device> ent-egl-wayland
// Run:   as mobile from /var/jb/var/mobile/tmp/ent/
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void *EGLDisplay; typedef int32_t EGLint; typedef intptr_t EGLAttrib; typedef unsigned EGLBoolean;
typedef unsigned EGLenum; typedef void *EGLConfig, *EGLContext, *EGLSurface;
static EGLDisplay (*GetPD)(EGLenum, void *, const EGLAttrib *);
static EGLDisplay (*GetPDEXT)(EGLenum, void *, const EGLint *);
static EGLBoolean (*Initialize)(EGLDisplay, EGLint *, EGLint *);
static EGLint (*GetError)(void);
static EGLBoolean (*BindAPI)(EGLenum);
static EGLBoolean (*ChooseConfig)(EGLDisplay, const EGLint *, EGLConfig *, EGLint, EGLint *);
static EGLContext (*CreateContext)(EGLDisplay, EGLConfig, EGLContext, const EGLint *);
static EGLSurface (*CreatePbuffer)(EGLDisplay, EGLConfig, const EGLint *);
static EGLBoolean (*MakeCurrent)(EGLDisplay, EGLSurface, EGLSurface, EGLContext);
static const unsigned char *(*glGetString_)(unsigned);
static void *(*wl_connect)(const char *);
static int (*wl_roundtrip)(void *);
static int (*wl_get_error)(void *);
static int (*wl_get_fd)(void *);
static void (*wl_disconnect)(void *);

#define PLAT_WAYLAND_KHR 0x31D8
#define PLAT_ANGLE 0x3202
#define TYPE_ANGLE 0x3203
#define TYPE_METAL 0x3489

static void *wl_open(const char *tag) {
  void *d = wl_connect(NULL);  // honours WAYLAND_DISPLAY and XDG_RUNTIME_DIR
  printf("  %s: wl_display_connect -> %p", tag, d);
  if (d) printf(" fd=%d roundtrip=%d error=%d", wl_get_fd(d), wl_roundtrip(d), wl_get_error(d));
  printf("\n");
  return d;
}
static int init(const char *tag, EGLDisplay d) {
  if (!d) { printf("  %s: no display, eglGetError 0x%x\n", tag, GetError()); return 0; }
  EGLint M = 0, m = 0; EGLBoolean ok = Initialize(d, &M, &m);
  printf("  %s: eglInitialize(%p) -> %u version %d.%d, eglGetError 0x%x\n", tag, d, ok, M, m, GetError());
  return ok;
}
static void ctx(const char *tag, EGLDisplay d) {
  BindAPI(0x30A0);
  EGLint ca[] = {0x3033, 1, 0x3038}, cn = 0; EGLConfig c;
  EGLint cx[] = {0x3098, 3, 0x3038};
  if (!ChooseConfig(d, ca, &c, 1, &cn) || !cn) { printf("  %s: eglChooseConfig failed (0x%x)\n", tag, GetError()); return; }
  EGLContext x = CreateContext(d, c, 0, cx);
  EGLint pa[] = {0x3057, 16, 0x3056, 16, 0x3038};
  EGLSurface s = CreatePbuffer(d, c, pa);
  EGLBoolean ok = MakeCurrent(d, s, s, x);
  printf("  %s: context %p pbuffer %p makeCurrent %u err 0x%x", tag, x, s, ok, GetError());
  if (ok && glGetString_) printf(" GL_RENDERER \"%s\"", glGetString_(0x1F01));
  printf("\n");
}

int main(int argc, char **argv) {
  if (argc < 3) return 2;
  setvbuf(stdout, NULL, _IONBF, 0);
  void *h = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
  if (!h) { printf("dlopen %s: %s\n", argv[1], dlerror()); return 1; }
  void *w = dlopen("/var/jb/usr/lib/libwayland-client.0.dylib", RTLD_NOW | RTLD_GLOBAL);
  if (!w) { printf("dlopen wayland: %s\n", dlerror()); return 1; }
  void *g = dlopen("/var/jb/lib/angle/libGLESv2.dylib", RTLD_NOW | RTLD_GLOBAL);
  if (g) *(void **)&glGetString_ = dlsym(g, "glGetString");
#define L(lib, v, n) *(void **)&v = dlsym(lib, n); if (!v) printf("  missing %s\n", n);
  L(h, GetPD, "eglGetPlatformDisplay"); L(h, GetPDEXT, "eglGetPlatformDisplayEXT"); L(h, Initialize, "eglInitialize");
  L(h, GetError, "eglGetError"); L(h, BindAPI, "eglBindAPI"); L(h, ChooseConfig, "eglChooseConfig");
  L(h, CreateContext, "eglCreateContext"); L(h, CreatePbuffer, "eglCreatePbufferSurface"); L(h, MakeCurrent, "eglMakeCurrent");
  L(w, wl_connect, "wl_display_connect"); L(w, wl_roundtrip, "wl_display_roundtrip"); L(w, wl_get_error, "wl_display_get_error");
  L(w, wl_get_fd, "wl_display_get_fd"); L(w, wl_disconnect, "wl_display_disconnect");
  const char *mode = argv[2];
  printf("%s lib=%s mode=%s\n", argv[0], argv[1], mode);
  const EGLAttrib aa[] = {TYPE_ANGLE, TYPE_METAL, 0x3038};
  const EGLint ae[] = {TYPE_ANGLE, TYPE_METAL, 0x3038};
  void *c1 = NULL, *c2 = NULL; EGLDisplay d1 = 0, d2 = 0;
  if (!strncmp(mode, "wlwl", 4)) {
    int ext = !strcmp(mode, "wlwl-ext");
    c1 = wl_open("wl 1"); c2 = wl_open("wl 2");
    d1 = ext ? GetPDEXT(PLAT_WAYLAND_KHR, c1, NULL) : GetPD(PLAT_WAYLAND_KHR, c1, NULL);
    printf("  display 1 (Wayland, wl 1): -> %p eglGetError 0x%x\n", d1, GetError());
    d2 = ext ? GetPDEXT(PLAT_WAYLAND_KHR, c2, NULL) : GetPD(PLAT_WAYLAND_KHR, c2, NULL);
    printf("  display 2 (Wayland, wl 2): -> %p eglGetError 0x%x\n", d2, GetError());
  } else if (!strcmp(mode, "wlangle") || !strcmp(mode, "wlangle-ext")) {
    int ext = !strcmp(mode, "wlangle-ext");
    c1 = wl_open("wl 1");
    d1 = ext ? GetPDEXT(PLAT_WAYLAND_KHR, c1, NULL) : GetPD(PLAT_WAYLAND_KHR, c1, NULL);
    printf("  display 1 (Wayland): -> %p eglGetError 0x%x\n", d1, GetError());
    d2 = ext ? GetPDEXT(PLAT_ANGLE, 0, ae) : GetPD(PLAT_ANGLE, 0, aa);
    printf("  display 2 (ANGLE/Metal): -> %p eglGetError 0x%x\n", d2, GetError());
  } else if (!strcmp(mode, "anglewl")) {
    c1 = wl_open("wl 1");
    d1 = GetPD(PLAT_ANGLE, 0, aa);
    printf("  display 1 (ANGLE/Metal): -> %p eglGetError 0x%x\n", d1, GetError());
    d2 = GetPD(PLAT_WAYLAND_KHR, c1, NULL);
    printf("  display 2 (Wayland): -> %p eglGetError 0x%x\n", d2, GetError());
  } else return 2;
  printf("  same pointer: %s\n", d1 == d2 ? "yes" : "no");
  if (init("display 1", d1)) ctx("display 1", d1);
  if (init("display 2", d2)) ctx("display 2", d2);
  if (c2) wl_disconnect(c2);
  if (c1) wl_disconnect(c1);
  printf("  disconnected\n");
  return 0;
}
