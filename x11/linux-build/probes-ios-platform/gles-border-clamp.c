// gles-border-clamp: does ANGLE-Metal offer texture border clamp (GL_CLAMP_TO_BORDER)?
// Xwayland's glamor requires GL_OES_texture_border_clamp on GLES for Render's RepeatNone;
// xwayland patch 0002 turns that into a warning ("no texture_border_clamp; continuing").
// This prints the context's version and whether OES/EXT border clamp is advertised, then sets
// GL_TEXTURE_WRAP_S to GL_CLAMP_TO_BORDER and reports glGetError and the wrap mode that stuck.
// Usage: gles-border-clamp [libEGL path] [es major]   (defaults: real ANGLE, ES 2 and ES 3)
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 \
//          -isysroot ~/cctools/SDK/iPhoneOS.sdk gles-border-clamp.c -o gles-border-clamp
// Sign:  ldid -Sjg-egl-ent-iokit-only.xml gles-border-clamp
// Run as mobile from /var/jb/var/mobile/tmp/ with DYLD_LIBRARY_PATH=/var/jb/lib/angle.
// Results: gles-border-clamp-results-2026-12-06.txt.
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void *EGLDisplay; typedef int EGLint; typedef unsigned EGLBoolean; typedef unsigned EGLenum;
typedef void *EGLConfig, *EGLContext, *EGLSurface;
typedef unsigned GLenum; typedef unsigned GLuint; typedef int GLint;

#define GL_TEXTURE_2D 0x0DE1
#define GL_TEXTURE_WRAP_S 0x2802
#define GL_CLAMP_TO_BORDER 0x812D
#define GL_REPEAT 0x2901

static void *sym(void *h, const char *n)
{
    void *p = dlsym(h, n);
    if (!p) { printf("missing %s\n", n); exit(2); }
    return p;
}

static int run(void *egl, void *gles, int major)
{
    EGLDisplay (*GetPDEXT)(EGLenum, void *, const EGLint *) = sym(egl, "eglGetPlatformDisplayEXT");
    EGLBoolean (*Initialize)(EGLDisplay, EGLint *, EGLint *) = sym(egl, "eglInitialize");
    EGLint (*GetError)(void) = sym(egl, "eglGetError");
    EGLBoolean (*ChooseConfig)(EGLDisplay, const EGLint *, EGLConfig *, EGLint, EGLint *) = sym(egl, "eglChooseConfig");
    EGLContext (*CreateContext)(EGLDisplay, EGLConfig, EGLContext, const EGLint *) = sym(egl, "eglCreateContext");
    EGLSurface (*CreatePbuffer)(EGLDisplay, EGLConfig, const EGLint *) = sym(egl, "eglCreatePbufferSurface");
    EGLBoolean (*MakeCurrent)(EGLDisplay, EGLSurface, EGLSurface, EGLContext) = sym(egl, "eglMakeCurrent");
    EGLBoolean (*BindAPI)(EGLenum) = sym(egl, "eglBindAPI");
    const unsigned char *(*GetString)(GLenum) = sym(gles, "glGetString");
    GLenum (*GetErr)(void) = sym(gles, "glGetError");
    void (*GenTex)(int, GLuint *) = sym(gles, "glGenTextures");
    void (*BindTex)(GLenum, GLuint) = sym(gles, "glBindTexture");
    void (*TexParami)(GLenum, GLenum, GLint) = sym(gles, "glTexParameteri");
    void (*GetTexParamiv)(GLenum, GLenum, GLint *) = sym(gles, "glGetTexParameteriv");

    const EGLint dattr[] = { 0x3203 /* EGL_PLATFORM_ANGLE_TYPE_ANGLE */, 0x3489 /* METAL */, 0x3038 };
    EGLDisplay d = GetPDEXT(0x3202 /* EGL_PLATFORM_ANGLE_ANGLE */, (void *)0, dattr);
    if (!d || !Initialize(d, NULL, NULL)) { printf("display failed err=0x%x\n", GetError()); return 1; }
    BindAPI(0x30A0 /* EGL_OPENGL_ES_API */);
    const EGLint cattr[] = { 0x3033, 0x0001 /* PBUFFER */, 0x3040, major >= 3 ? 0x0040 : 0x0004, 0x3038 };
    EGLConfig cfg; EGLint n = 0;
    if (!ChooseConfig(d, cattr, &cfg, 1, &n) || n < 1) { printf("no config\n"); return 1; }
    const EGLint ctx_attr[] = { 0x3098 /* EGL_CONTEXT_MAJOR_VERSION */, major, 0x3038 };
    EGLContext c = CreateContext(d, cfg, (EGLContext)0, ctx_attr);
    const EGLint pb[] = { 0x3057, 16, 0x3056, 16, 0x3038 };
    EGLSurface s = CreatePbuffer(d, cfg, pb);
    if (!c || !s || !MakeCurrent(d, s, s, c)) { printf("context ES%d failed err=0x%x\n", major, GetError()); return 1; }

    const char *ext = (const char *)GetString(0x1F03 /* GL_EXTENSIONS */);
    printf("ES%d: GL_VERSION=%s\n", major, GetString(0x1F02));
    printf("ES%d: GL_RENDERER=%s\n", major, GetString(0x1F01));
    printf("ES%d: GL_OES_texture_border_clamp=%s GL_EXT_texture_border_clamp=%s GL_NV_texture_border_clamp=%s\n", major,
           ext && strstr(ext, "GL_OES_texture_border_clamp") ? "yes" : "no",
           ext && strstr(ext, "GL_EXT_texture_border_clamp") ? "yes" : "no",
           ext && strstr(ext, "GL_NV_texture_border_clamp") ? "yes" : "no");

    GLuint tex; GenTex(1, &tex); BindTex(GL_TEXTURE_2D, tex);
    while (GetErr()) {}
    TexParami(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_BORDER);
    GLenum e = GetErr();
    GLint wrap = 0; GetTexParamiv(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, &wrap);
    printf("ES%d: glTexParameteri(WRAP_S, CLAMP_TO_BORDER) -> glGetError 0x%x, WRAP_S now 0x%x (%s)\n", major, e,
           wrap, wrap == GL_CLAMP_TO_BORDER ? "CLAMP_TO_BORDER" : wrap == GL_REPEAT ? "REPEAT, the default" : "other");
    return 0;
}

int main(int argc, char **argv)
{
    const char *eglpath = argc > 1 ? argv[1] : "/var/jb/lib/angle/libEGL.angle.dylib";
    void *egl = dlopen(eglpath, RTLD_NOW);
    void *gles = dlopen("/var/jb/lib/angle/libGLESv2.dylib", RTLD_NOW);
    if (!egl || !gles) { printf("dlopen: %s\n", dlerror()); return 2; }
    printf("libEGL=%s\n", eglpath);
    if (argc > 2) return run(egl, gles, atoi(argv[2]));
    int r = run(egl, gles, 2);
    return r | run(egl, gles, 3);
}
