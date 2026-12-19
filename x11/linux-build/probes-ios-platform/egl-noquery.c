// egl-noquery: does eglQueryString(EGL_NO_DISPLAY, ...) before the first display spoil ANGLE's
// Metal display? SDL2/SDL3 patch 0007 and the iosc EGL shim's eglQueryString say it does
// ("Querying EGL_VERSION with EGL_NO_DISPLAY poisons ANGLE-Metal display creation on iOS").
// Usage: egl-noquery <libEGL path> <mode>      EGL declared by hand (no headers); the library is dlopen'ed.
//   libEGL path: /var/jb/lib/angle/libEGL.angle.dylib (real ANGLE) or /var/jb/lib/angle/libEGL.dylib (iosc shim)
//   modes: plain   - no query first
//          version - eglQueryString(EGL_NO_DISPLAY, EGL_VERSION) first (what upstream SDL does)
//          ext     - eglQueryString(EGL_NO_DISPLAY, EGL_EXTENSIONS) first (GTK, Qt)
//          both    - EGL_EXTENSIONS then EGL_VERSION
//          sdl     - upstream SDL's exact sequence through the shim: EGL_VERSION with EGL_NO_DISPLAY,
//                    then core eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_EXT, wl_display, NULL), the
//                    wl_display from wl_display_connect(NULL) (needs XDG_RUNTIME_DIR/WAYLAND_DISPLAY)
//          wl      - the same without the query first (what SDL patch 0007 does)
//   then (other modes): eglGetPlatformDisplayEXT(ANGLE, DEFAULT_DISPLAY, {TYPE=METAL}); all modes then
//   eglInitialize, a GLES 2 pbuffer context made current, glGetString(GL_RENDERER).
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//          -isysroot ~/cctools/SDK/iPhoneOS.sdk egl-noquery.c -o egl-noquery
// Sign:  ldid -Sjg-egl-ent-iokit-only.xml egl-noquery
// Run as mobile from /var/jb/var/mobile/tmp/ with DYLD_LIBRARY_PATH=/var/jb/lib/angle, one mode per process.
// Results: egl-noquery-results-2026-12-06.txt.
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

typedef void *EGLDisplay; typedef int EGLint; typedef unsigned EGLBoolean; typedef unsigned EGLenum;
typedef void *EGLConfig, *EGLContext, *EGLSurface;
static EGLDisplay (*GetPDEXT)(EGLenum, void *, const EGLint *);
static EGLDisplay (*GetPD)(EGLenum, void *, const long *);   // EGLAttrib is intptr_t
static EGLBoolean (*Initialize)(EGLDisplay, EGLint *, EGLint *);
static EGLint (*GetError)(void);
static const char *(*QueryString)(EGLDisplay, EGLint);
static EGLBoolean (*ChooseConfig)(EGLDisplay, const EGLint *, EGLConfig *, EGLint, EGLint *);
static EGLContext (*CreateContext)(EGLDisplay, EGLConfig, EGLContext, const EGLint *);
static EGLSurface (*CreatePbuffer)(EGLDisplay, EGLConfig, const EGLint *);
static EGLBoolean (*MakeCurrent)(EGLDisplay, EGLSurface, EGLSurface, EGLContext);
static EGLBoolean (*BindAPI)(EGLenum);

static void query(EGLint name, const char *label)
{
    const char *s = QueryString((EGLDisplay)0, name);
    printf("query(NO_DISPLAY, %s) = %s%.60s%s err=0x%x\n", label, s ? "\"" : "NULL", s ? s : "",
           s ? "\"" : "", GetError());
}

int main(int argc, char **argv)
{
    if (argc < 3) { fprintf(stderr, "usage: %s <libEGL> plain|version|ext|both|sdl|wl\n", argv[0]); return 2; }
    void *h = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
    if (!h) { printf("dlopen %s: %s\n", argv[1], dlerror()); return 1; }
    void *(*gpa)(const char *) = (void *(*)(const char *))dlsym(h, "eglGetProcAddress");
#define L(v, n) v = (void *)dlsym(h, n); if (!v && gpa) v = gpa(n); if (!v) { printf("no %s\n", n); return 1; }
    L(GetPDEXT, "eglGetPlatformDisplayEXT") L(Initialize, "eglInitialize") L(GetError, "eglGetError")
    L(QueryString, "eglQueryString") L(ChooseConfig, "eglChooseConfig") L(CreateContext, "eglCreateContext")
    L(CreatePbuffer, "eglCreatePbufferSurface") L(MakeCurrent, "eglMakeCurrent") L(BindAPI, "eglBindAPI")
    L(GetPD, "eglGetPlatformDisplay")
    printf("mode=%s lib=%s\n", argv[2], argv[1]);

    const char *mode = argv[2];
    if (!strcmp(mode, "ext") || !strcmp(mode, "both")) query(0x3055 /* EGL_EXTENSIONS */, "EGL_EXTENSIONS");
    if (!strcmp(mode, "version") || !strcmp(mode, "both") || !strcmp(mode, "sdl"))
        query(0x3054 /* EGL_VERSION */, "EGL_VERSION");

    EGLDisplay d;
    if (!strcmp(mode, "sdl") || !strcmp(mode, "wl")) {
        void *wl = dlopen("/var/jb/usr/lib/libwayland-client.0.dylib", RTLD_NOW);
        void *(*connect)(const char *) = wl ? (void *(*)(const char *))dlsym(wl, "wl_display_connect") : 0;
        void *wld = connect ? connect(0) : 0;
        printf("wl_display=%p\n", wld);
        if (!wld) { printf("RESULT: no wayland connection\n"); return 1; }
        d = GetPD(0x31D8 /* EGL_PLATFORM_WAYLAND_EXT */, wld, 0);
    } else {
        const EGLint metal[] = { 0x3203, 0x3489, 0x3038 };  // TYPE_ANGLE = METAL_ANGLE, EGL_NONE
        d = GetPDEXT(0x3202 /* EGL_PLATFORM_ANGLE_ANGLE */, (void *)0, metal);
    }
    printf("display=%p err=0x%x\n", d, GetError());
    if (!d) { printf("RESULT: no display\n"); return 1; }
    EGLint maj = 0, min = 0;
    if (!Initialize(d, &maj, &min)) { printf("RESULT: eglInitialize failed err=0x%x\n", GetError()); return 1; }
    BindAPI(0x30A0 /* EGL_OPENGL_ES_API */);
    const EGLint ca[] = { 0x3033, 0x0001, 0x3040, 0x0004, 0x3038 };  // SURFACE_TYPE=PBUFFER, RENDERABLE=ES2
    EGLConfig cfg; EGLint n = 0;
    if (!ChooseConfig(d, ca, &cfg, 1, &n) || n < 1) { printf("RESULT: no config\n"); return 1; }
    const EGLint xa[] = { 0x3098, 2, 0x3038 };          // CONTEXT_CLIENT_VERSION 2
    EGLContext c = CreateContext(d, cfg, (EGLContext)0, xa);
    const EGLint pa[] = { 0x3057, 16, 0x3056, 16, 0x3038 };
    EGLSurface s = CreatePbuffer(d, cfg, pa);
    if (!c || !s || !MakeCurrent(d, s, s, c)) { printf("RESULT: context failed err=0x%x\n", GetError()); return 1; }
    const unsigned char *(*gs)(unsigned) = (void *)dlsym(RTLD_DEFAULT, "glGetString");
    if (!gs && gpa) gs = gpa("glGetString");
    printf("RESULT: ok EGL %d.%d renderer=%s\n", maj, min, gs ? (const char *)gs(0x1F01) : "?");
    return 0;
}
