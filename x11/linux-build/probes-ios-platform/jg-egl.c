// jg-egl: ANGLE's Metal display on iOS: does it need the GPU entitlements, and can one process
// open a second display? (gpu-and-egl.md: "The display needs entitlements and the right library",
// "One Metal display per process (ANGLE)").
// Usage: jg-egl <libEGL path> <mode>      EGL declared by hand (no headers); the library is dlopen'ed.
//   libEGL path: /var/jb/lib/angle/libEGL.angle.dylib (real ANGLE) or /var/jb/lib/angle/libEGL.dylib (iosc shim)
//   modes: basic   - eglGetPlatformDisplayEXT(ANGLE, DEFAULT_DISPLAY, {TYPE_ANGLE=METAL}) + eglInitialize
//                    + pbuffer context + glGetString(GL_RENDERER)
//          twice   - the same call twice (same attribs), then eglGetDisplay(DEFAULT) twice
//          second  - first display initialised and a context current, then a 2nd display with
//                    different attribs (adds EGL_PLATFORM_ANGLE_DEBUG_LAYERS_ENABLED_ANGLE=0), and eglGetDisplay
//          second2 - second display differing in max GLES version / in the native display pointer
//          termin  - first display initialised then eglTerminate, then asks for a display again
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk jg-egl.c -o jg-egl
// Sign:  ldid -S jg-egl (none) | ldid -S<x11/linux-build/build_info/iosc-gpu-client-ent.xml> jg-egl (gpu)
// JG_UIKIT=1 in the environment dlopens UIKit before anything else (a QtGui executable links it).
// Run as mobile from /var/jb/var/mobile/tmp/jg/ with DYLD_LIBRARY_PATH=/var/jb/lib/angle.
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void *EGLDisplay; typedef int EGLint; typedef unsigned EGLBoolean; typedef unsigned EGLenum;
typedef void *EGLConfig, *EGLContext, *EGLSurface;
#define NODISP ((EGLDisplay)0)
static EGLDisplay (*GetPlatformDisplayEXT)(EGLenum, void *, const EGLint *);
static EGLDisplay (*GetDisplay)(void *);
static EGLBoolean (*Initialize)(EGLDisplay, EGLint *, EGLint *);
static EGLBoolean (*Terminate)(EGLDisplay);
static EGLint (*GetError)(void);
static const char *(*QueryString)(EGLDisplay, EGLint);
static EGLBoolean (*BindAPI)(EGLenum);
static EGLBoolean (*ChooseConfig)(EGLDisplay, const EGLint *, EGLConfig *, EGLint, EGLint *);
static EGLContext (*CreateContext)(EGLDisplay, EGLConfig, EGLContext, const EGLint *);
static EGLSurface (*CreatePbuffer)(EGLDisplay, EGLConfig, const EGLint *);
static EGLBoolean (*MakeCurrent)(EGLDisplay, EGLSurface, EGLSurface, EGLContext);
static const unsigned char *(*glGetString_)(unsigned);

#define ANGLE_PLAT 0x3202
#define TYPE_ANGLE 0x3203
#define TYPE_METAL 0x3489
#define DEBUG_LAYERS 0x3451

static EGLDisplay get(const char *tag, const EGLint *attr)
{
    EGLDisplay d = GetPlatformDisplayEXT(ANGLE_PLAT, (void *)0, attr);
    printf("  %s: eglGetPlatformDisplayEXT -> %p, eglGetError 0x%x\n", tag, d, GetError());
    return d;
}
static int init(const char *tag, EGLDisplay d)
{
    if (!d) return 0;
    EGLint M = 0, m = 0;
    EGLBoolean ok = Initialize(d, &M, &m);
    printf("  %s: eglInitialize(%p) -> %u version %d.%d, eglGetError 0x%x\n", tag, d, ok, M, m, GetError());
    return ok;
}
static void ctx(const char *tag, EGLDisplay d)
{
    BindAPI(0x30A0);
    EGLint ca[] = {0x3033, 1, 0x3038}, cn = 0; EGLConfig c;  // SURFACE_TYPE=PBUFFER
    EGLint ctxa[] = {0x3098, 3, 0x3038};
    if (!ChooseConfig(d, ca, &c, 1, &cn) || !cn) { printf("  %s: eglChooseConfig failed (0x%x)\n", tag, GetError()); return; }
    EGLContext x = CreateContext(d, c, 0, ctxa);
    EGLint pa[] = {0x3057, 16, 0x3056, 16, 0x3038};
    EGLSurface s = CreatePbuffer(d, c, pa);
    EGLBoolean ok = MakeCurrent(d, s, s, x);
    printf("  %s: context %p pbuffer %p makeCurrent %u err 0x%x\n", tag, x, s, ok, GetError());
    if (ok && glGetString_) printf("  %s: GL_RENDERER \"%s\" GL_VERSION \"%s\"\n", tag, glGetString_(0x1F01), glGetString_(0x1F02));
}

int main(int argc, char **argv)
{
    if (argc < 3) return 2;
    setvbuf(stdout, NULL, _IONBF, 0);
    void *h = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
    if (!h) { printf("dlopen %s: %s\n", argv[1], dlerror()); return 1; }
    printf("%s mode=%s lib=%s\n", argv[0], argv[2], argv[1]);
    if (getenv("JG_UIKIT")) {  // a QtGui executable links UIKit: load it first, as dyld would at launch
        void *u = dlopen("/System/Library/Frameworks/UIKit.framework/UIKit", RTLD_NOW);
        printf("  dlopen UIKit: %s\n", u ? "ok" : dlerror());
    }
#define L(v, n) *(void **)&v = dlsym(h, n); if (!v) printf("  missing %s\n", n);
    L(GetPlatformDisplayEXT, "eglGetPlatformDisplayEXT"); L(GetDisplay, "eglGetDisplay"); L(Initialize, "eglInitialize");
    L(Terminate, "eglTerminate"); L(GetError, "eglGetError"); L(QueryString, "eglQueryString"); L(BindAPI, "eglBindAPI");
    L(ChooseConfig, "eglChooseConfig"); L(CreateContext, "eglCreateContext"); L(CreatePbuffer, "eglCreatePbufferSurface");
    L(MakeCurrent, "eglMakeCurrent");
    void *g = dlopen("/var/jb/lib/angle/libGLESv2.dylib", RTLD_NOW | RTLD_GLOBAL);
    if (g) *(void **)&glGetString_ = dlsym(g, "glGetString");
    EGLint a1[] = {TYPE_ANGLE, TYPE_METAL, 0x3038};
    EGLint a2[] = {TYPE_ANGLE, TYPE_METAL, DEBUG_LAYERS, 0, 0x3038};
    const char *mode = argv[2];
    if (!strcmp(mode, "basic")) {
        EGLDisplay d = get("display 1", a1);
        if (init("display 1", d)) { printf("  EGL_VENDOR \"%s\" EGL_VERSION \"%s\"\n", QueryString(d, 0x3053), QueryString(d, 0x3054)); ctx("display 1", d); }
    } else if (!strcmp(mode, "twice")) {
        EGLDisplay d1 = get("display 1", a1); init("display 1", d1);
        EGLDisplay d2 = get("display 2 (same attribs)", a1); init("display 2", d2);
        printf("  same pointer: %s\n", d1 == d2 ? "yes" : "no");
        EGLDisplay e1 = GetDisplay((void *)0); printf("  eglGetDisplay(DEFAULT) #1 -> %p err 0x%x\n", e1, GetError());
        EGLDisplay e2 = GetDisplay((void *)0); printf("  eglGetDisplay(DEFAULT) #2 -> %p err 0x%x\n", e2, GetError());
    } else if (!strcmp(mode, "second")) {
        EGLDisplay d1 = get("display 1", a1);
        if (init("display 1", d1)) ctx("display 1", d1);
        EGLDisplay d2 = get("display 2 (other attribs)", a2); init("display 2", d2);
        if (d2) ctx("display 2", d2);
        printf("  distinct: %s\n", d1 != d2 ? "yes" : "no");
    } else if (!strcmp(mode, "second2")) {
        // displays that differ in attributes ANGLE does key on: max GLES version, and a non-default native display
        EGLint b2[] = {TYPE_ANGLE, TYPE_METAL, 0x3204, 2, 0x3205, 0, 0x3038};
        EGLDisplay d1 = get("display 1", a1); if (init("display 1", d1)) ctx("display 1", d1);
        EGLDisplay d2 = get("display 2 (max GLES 2.0)", b2); init("display 2", d2);
        EGLDisplay d3 = GetPlatformDisplayEXT(ANGLE_PLAT, (void *)0x1234, a1);
        printf("  display 3 (native display 0x1234): -> %p err 0x%x\n", d3, GetError()); if (init("display 3", d3)) ctx("display 3", d3);
        if (init("display 1 again", d1)) ctx("display 1 again", d1);
        printf("  distinct 1/2: %s, 1/3: %s\n", d1 != d2 ? "yes" : "no", d1 != d3 ? "yes" : "no");
    } else if (!strcmp(mode, "termin")) {
        EGLDisplay d1 = get("display 1", a1); init("display 1", d1);
        if (d1) printf("  eglTerminate -> %u\n", Terminate(d1));
        EGLDisplay d2 = get("display again", a1); init("display again", d2);
    }
    return 0;
}
