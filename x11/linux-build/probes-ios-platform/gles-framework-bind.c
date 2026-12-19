// gles-framework-bind: what happens to a GL call that a program bound to Apple's OpenGLES.framework
// while its current context is ANGLE's? Qt's installed FindGLESv2.cmake finds OpenGLES.framework in
// the SDK before ANGLE's libGLESv2 (which lives in /var/jb/lib/angle), so every Qt6::Gui consumer links
// the framework, and a program that calls gl* directly binds those calls to it (mixxx.real binds
// glClear and glClearColor there; port review O3, 2026-12-06).
// Usage: gles-framework-bind            (no arguments; prints one RESULT line per step)
//   Makes an ANGLE-Metal GLES 2 pbuffer context current (16x16), then:
//     1. glClearColor(1,0,0,1) + glClear through ANGLE's libGLESv2, glReadPixels through ANGLE (control);
//     2. glClearColor(0,1,0,1) + glClear through OpenGLES.framework, glReadPixels through ANGLE;
//     3. glGetString(GL_RENDERER) and glGetError through OpenGLES.framework.
//   If step 2 still reads red, the framework's calls did not reach the ANGLE context.
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -O2 \
//          -isysroot ~/cctools/SDK/iPhoneOS.sdk gles-framework-bind.c -o gles-framework-bind
// Sign:  ldid -Sjg-egl-ent-iokit-only.xml gles-framework-bind
// Run as mobile from /var/jb/var/mobile/tmp/. Results: gles-framework-bind-results-2026-12-06.txt.
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

typedef void *EGLDisplay; typedef int EGLint; typedef unsigned EGLBoolean; typedef unsigned EGLenum;
typedef void *EGLConfig, *EGLContext, *EGLSurface;

struct gl {
    void (*ClearColor)(float, float, float, float);
    void (*Clear)(unsigned);
    void (*ReadPixels)(int, int, int, int, unsigned, unsigned, void *);
    const unsigned char *(*GetString)(unsigned);
    unsigned (*GetError)(void);
    void (*Finish)(void);
};

static int load_gl(void *h, struct gl *g, const char *what)
{
    g->ClearColor = (void *)dlsym(h, "glClearColor");
    g->Clear = (void *)dlsym(h, "glClear");
    g->ReadPixels = (void *)dlsym(h, "glReadPixels");
    g->GetString = (void *)dlsym(h, "glGetString");
    g->GetError = (void *)dlsym(h, "glGetError");
    g->Finish = (void *)dlsym(h, "glFinish");
    if (!g->ClearColor || !g->Clear || !g->ReadPixels || !g->GetString || !g->GetError || !g->Finish) {
        printf("RESULT: %s is missing a GL entry point\n", what);
        return 0;
    }
    return 1;
}

static void read_pixel(struct gl *angle, const char *step)
{
    unsigned char px[4] = { 0, 0, 0, 0 };
    angle->Finish();
    angle->ReadPixels(8, 8, 1, 1, 0x1908 /* GL_RGBA */, 0x1401 /* GL_UNSIGNED_BYTE */, px);
    printf("RESULT: %s pixel=%u,%u,%u,%u angle_err=0x%x\n", step, px[0], px[1], px[2], px[3], angle->GetError());
}

int main(void)
{
    void *egl = dlopen("/var/jb/lib/angle/libEGL.angle.dylib", RTLD_NOW | RTLD_LOCAL);
    void *gles = dlopen("/var/jb/lib/angle/libGLESv2.dylib", RTLD_NOW | RTLD_LOCAL);
    void *fw = dlopen("/System/Library/Frameworks/OpenGLES.framework/OpenGLES", RTLD_NOW | RTLD_LOCAL);
    if (!egl || !gles || !fw) { printf("RESULT: dlopen failed: %s\n", dlerror()); return 1; }

    EGLDisplay (*GetPDEXT)(EGLenum, void *, const EGLint *) = (void *)dlsym(egl, "eglGetPlatformDisplayEXT");
    EGLBoolean (*Initialize)(EGLDisplay, EGLint *, EGLint *) = (void *)dlsym(egl, "eglInitialize");
    EGLBoolean (*ChooseConfig)(EGLDisplay, const EGLint *, EGLConfig *, EGLint, EGLint *) = (void *)dlsym(egl, "eglChooseConfig");
    EGLContext (*CreateContext)(EGLDisplay, EGLConfig, EGLContext, const EGLint *) = (void *)dlsym(egl, "eglCreateContext");
    EGLSurface (*CreatePbuffer)(EGLDisplay, EGLConfig, const EGLint *) = (void *)dlsym(egl, "eglCreatePbufferSurface");
    EGLBoolean (*MakeCurrent)(EGLDisplay, EGLSurface, EGLSurface, EGLContext) = (void *)dlsym(egl, "eglMakeCurrent");
    EGLBoolean (*BindAPI)(EGLenum) = (void *)dlsym(egl, "eglBindAPI");
    EGLint (*GetError)(void) = (void *)dlsym(egl, "eglGetError");
    if (!GetPDEXT || !Initialize || !ChooseConfig || !CreateContext || !CreatePbuffer || !MakeCurrent || !BindAPI || !GetError) {
        printf("RESULT: EGL entry point missing\n");
        return 1;
    }

    struct gl angle, apple;
    if (!load_gl(gles, &angle, "ANGLE libGLESv2") || !load_gl(fw, &apple, "OpenGLES.framework"))
        return 1;

    const EGLint metal[] = { 0x3203, 0x3489, 0x3038 };   // TYPE_ANGLE = METAL_ANGLE, EGL_NONE
    EGLDisplay d = GetPDEXT(0x3202 /* EGL_PLATFORM_ANGLE_ANGLE */, (void *)0, metal);
    EGLint maj = 0, min = 0;
    if (!d || !Initialize(d, &maj, &min)) { printf("RESULT: no ANGLE display err=0x%x\n", GetError()); return 1; }
    BindAPI(0x30A0 /* EGL_OPENGL_ES_API */);
    const EGLint ca[] = { 0x3033, 0x0001, 0x3040, 0x0004, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3021, 8, 0x3038 };
    EGLConfig cfg; EGLint n = 0;
    if (!ChooseConfig(d, ca, &cfg, 1, &n) || n < 1) { printf("RESULT: no config\n"); return 1; }
    const EGLint xa[] = { 0x3098, 2, 0x3038 };
    const EGLint pa[] = { 0x3057, 16, 0x3056, 16, 0x3038 };
    EGLContext c = CreateContext(d, cfg, (EGLContext)0, xa);
    EGLSurface s = CreatePbuffer(d, cfg, pa);
    if (!c || !s || !MakeCurrent(d, s, s, c)) { printf("RESULT: context failed err=0x%x\n", GetError()); return 1; }
    printf("ANGLE renderer=%s\n", (const char *)angle.GetString(0x1F01));

    angle.ClearColor(1, 0, 0, 1);
    angle.Clear(0x4000 /* GL_COLOR_BUFFER_BIT */);
    read_pixel(&angle, "1 ANGLE clear red");

    apple.ClearColor(0, 1, 0, 1);
    apple.Clear(0x4000);
    read_pixel(&angle, "2 OpenGLES.framework clear green");

    const unsigned char *r = apple.GetString(0x1F01);
    printf("RESULT: 3 OpenGLES.framework glGetString(GL_RENDERER)=%s glGetError=0x%x\n",
           r ? (const char *)r : "NULL", apple.GetError());
    return 0;
}
