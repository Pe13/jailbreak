// The default libGL.1.dylib: every call goes to gl4es (OpenGL 2.1 on the GPU) to WineMetalGL (4.1 on the
// GPU) or to Mesa (software).
//
// The library is picked at the first call that needs one: gl4es when this process can use the GPU
// (ANGLE needs the entitlements of iosc-gpu-client-ent.xml), Mesa otherwise. XIOS_GL=gl4es,
// metalgl or mesa decides by hand; the commands of those names set it.
//
// gl4es stops at OpenGL 2.1. When a program asks for a newer context (glXCreateContextAttribsARB),
// that context comes from WineMetalGL (the metalgl package, up to 4.1 on the GPU), or from Mesa if it
// can't make one. From then on calls follow the current context's library. The program may hold
// GLXFBConfigs of gl4es by then, so configs always come from the first library and are matched to the
// other's by their attributes. One table serves all threads: two threads with contexts of different
// libraries don't work.
#include <GL/glx.h>
#include <GL/glxext.h>
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define EXPORT __attribute__((visibility("default")))
#define LIBDIR PREFIX "/usr/lib"

enum { GL4ES, METALGL, MESA, NONE };
static const char *const lib_name[] = {"gl4es", "metalgl", "mesa"};
static const char *const lib_path[] = {LIBDIR "/gl4es/libGL.1.dylib", PREFIX "/lib/metalgl/libGL.1.dylib",
                                       LIBDIR "/mesa/libGL.1.dylib"};

extern const char *const gl_names[];
extern void *const gl_stubs[];
extern const int gl_count;
extern void *gl_table[];

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static void *lib[NONE];
static int base = NONE;    // the library picked first; configs and visuals come from it
static int active = NONE;  // the one gl_table points to
static bool forced;
static unsigned char *asked;  // functions the program got from glXGetProcAddress
static struct { GLXContext c; int lib; } others[256];  // contexts that are not of the first library
static int other_count;
static _Thread_local GLXContext current;

typedef __GLXextFuncPtr (*getproc_fn)(const GLubyte *);
// The function in one library; `ask` also asks its glXGetProcAddress, which knows more names.
static void *find(int l, const char *name, bool ask) {
    void *p = lib[l] ? dlsym(lib[l], name) : NULL;
    // glWindowPos2iARB and the like: the same function without the suffix, if the library has it.
    size_t n = strlen(name);
    if (!p && lib[l] && !strncmp(name, "gl", 2) && name[2] != 'X' && n > 5 && n < 80 &&
        (!strcmp(name + n - 3, "ARB") || !strcmp(name + n - 3, "EXT"))) {
        char core[80];
        memcpy(core, name, n - 3);
        core[n - 3] = 0;
        p = dlsym(lib[l], core);
    }
    if (!p && ask && lib[l])
        p = (void *)((getproc_fn)dlsym(lib[l], "glXGetProcAddressARB"))((const GLubyte *)name);
    return p;
}
#define CALL(l, name) ((__typeof__(&name))find(l, #name, false))

static bool open_lib(int l) {
    static bool tried[NONE];
    if (tried[l])
        return lib[l];
    tried[l] = true;
    if (!(lib[l] = dlopen(lib_path[l], RTLD_LAZY | RTLD_LOCAL)))
        fprintf(stderr, "libGL: %s\n", dlerror());
    // Mesa calls shmdt when a context goes; iOS has no such call and would kill the program.
    struct sigaction sa;
    if (l == MESA && !sigaction(SIGSYS, NULL, &sa) && sa.sa_handler == SIG_DFL)
        signal(SIGSYS, SIG_IGN);
    return lib[l];
}

// Whether ANGLE gives this process a display, which is what gl4es needs.
static bool gpu_works(void) {
    void *egl = dlopen(PREFIX "/lib/angle/libEGL.dylib", RTLD_LAZY | RTLD_LOCAL);
    if (!egl)
        return false;
    void *(*get)(void *) = (void *(*)(void *))dlsym(egl, "eglGetDisplay");
    unsigned (*init)(void *, int *, int *) = (unsigned (*)(void *, int *, int *))dlsym(egl, "eglInitialize");
    void *d = get && init ? get(NULL) : NULL;
    return d && init(d, NULL, NULL);
}

static void activate(int l) {  // under lock
    if (l == active)
        return;
    for (int i = 0; i < gl_count; i++)
        gl_table[i] = find(l, gl_names[i], asked[i]);
    active = l;
}

static void pick(void) {
    if (__atomic_load_n(&base, __ATOMIC_ACQUIRE) != NONE)
        return;
    pthread_mutex_lock(&lock);
    if (base == NONE) {
        const char *e = getenv("XIOS_GL");
        int l = NONE;
        for (int i = 0; e && i < NONE; i++)
            if (!strcmp(e, lib_name[i]))
                l = i;
        forced = l != NONE;
        if (!forced)
            l = gpu_works() ? GL4ES : MESA;
        if (!open_lib(l) && !open_lib(l = l == MESA ? GL4ES : MESA))
            abort();
        asked = calloc(gl_count, 1);
        activate(l);
        if (getenv("XIOS_GL_DEBUG"))
            fprintf(stderr, "libGL: using %s\n", lib_path[l]);
        __atomic_store_n(&base, l, __ATOMIC_RELEASE);
    }
    pthread_mutex_unlock(&lock);
}

static long nothing(void) { return 0; }

// From a stub whose table slot is empty: nothing picked yet, or the library lacks the function.
__attribute__((visibility("hidden"))) void *gl_slow(int i) {
    pick();
    if (gl_table[i])
        return gl_table[i];
    static unsigned char *told;
    pthread_mutex_lock(&lock);
    if (!told)
        told = calloc(gl_count, 1);
    if (!told[i]) {
        told[i] = 1;
        fprintf(stderr, "libGL: %s is missing in %s%s\n", gl_names[i], lib_name[active],
                active == GL4ES ? "; try: metalgl <program>" : "");
    }
    pthread_mutex_unlock(&lock);
    return (void *)nothing;
}

static int owner(GLXContext c) {
    int l = base;
    pthread_mutex_lock(&lock);
    for (int i = 0; i < other_count; i++)
        if (others[i].c == c)
            l = others[i].lib;
    pthread_mutex_unlock(&lock);
    return l;
}

static int cmp(const void *k, const void *e) { return strcmp(k, *(const char *const *)e); }

EXPORT __GLXextFuncPtr glXGetProcAddressARB(const GLubyte *n) {
    const char *name = (const char *)n;
    pick();
    // The functions defined here: found in this library itself.
    if (!strncmp(name, "glX", 3)) {
        Dl_info me;
        void *self = dladdr((void *)gl_slow, &me) ? dlopen(me.dli_fname, RTLD_LAZY | RTLD_NOLOAD) : NULL;
        void *p = self ? dlsym(self, name) : NULL;
        if (p && dladdr(p, &me) && !bsearch(name, gl_names, gl_count, sizeof *gl_names, cmp))
            return (__GLXextFuncPtr)p;
    }
    const char *const *e = bsearch(name, gl_names, gl_count, sizeof *gl_names, cmp);
    if (!e)
        return (__GLXextFuncPtr)find(active, name, true);
    int i = (int)(e - gl_names);
    pthread_mutex_lock(&lock);
    asked[i] = 1;
    if (!gl_table[i])
        gl_table[i] = find(active, name, true);
    void *p = gl_table[i] ? gl_stubs[i] : NULL;
    pthread_mutex_unlock(&lock);
    return (__GLXextFuncPtr)p;
}
EXPORT __GLXextFuncPtr glXGetProcAddress(const GLubyte *n) { return glXGetProcAddressARB(n); }

// Library l's config closest to one of the first library's, with the same X visual if there is one.
static GLXFBConfig config_in(int l, Display *d, GLXFBConfig c) {
    if (base == l || !c)
        return c;
    static const int same[] = {GLX_RED_SIZE, GLX_GREEN_SIZE, GLX_BLUE_SIZE, GLX_DEPTH_SIZE, GLX_STENCIL_SIZE, GLX_DOUBLEBUFFER};
    int a[2 * (sizeof same / sizeof *same) + 1], n = 0, count = 0;
    for (unsigned i = 0; i < sizeof same / sizeof *same; i++) {
        int v = 0;
        CALL(base, glXGetFBConfigAttrib)(d, c, same[i], &v);
        a[n++] = same[i];
        a[n++] = v;
    }
    a[n] = None;
    GLXFBConfig *list = CALL(l, glXChooseFBConfig)(d, DefaultScreen(d), a, &count), found = NULL;
    XVisualInfo *want = CALL(base, glXGetVisualFromFBConfig)(d, c);
    for (int i = 0; list && i < count; i++) {
        XVisualInfo *v = CALL(l, glXGetVisualFromFBConfig)(d, list[i]);
        if (!found || (v && want && v->visualid == want->visualid)) {
            bool match = v && want && v->visualid == want->visualid;
            found = list[i];
            if (match)
                i = count;
        }
        if (v)
            XFree(v);
    }
    if (want)
        XFree(want);
    if (list)
        XFree(list);
    return found;
}

EXPORT GLXContext glXCreateContextAttribsARB(Display *d, GLXFBConfig c, GLXContext share, Bool direct, const int *attribs) {
    pick();
    int major = 1, minor = 0;
    for (const int *a = attribs; a && *a; a += 2) {
        if (*a == GLX_CONTEXT_MAJOR_VERSION_ARB) major = a[1];
        if (*a == GLX_CONTEXT_MINOR_VERSION_ARB) minor = a[1];
    }
    PFNGLXCREATECONTEXTATTRIBSARBPROC make = (PFNGLXCREATECONTEXTATTRIBSARBPROC)find(base, "glXCreateContextAttribsARB", true);
    if (base != GL4ES || forced || major * 10 + minor <= 21)
        return make ? make(d, c, share && owner(share) == base ? share : NULL, direct, attribs) : NULL;
    for (int l = METALGL; l <= MESA; l++) {
        pthread_mutex_lock(&lock);
        bool ok = other_count < (int)(sizeof others / sizeof *others) && open_lib(l);
        pthread_mutex_unlock(&lock);
        if (!ok)
            continue;
        make = (PFNGLXCREATECONTEXTATTRIBSARBPROC)find(l, "glXCreateContextAttribsARB", true);
        GLXContext ctx = make(d, config_in(l, d, c), share && owner(share) == l ? share : NULL, direct, attribs);
        if (getenv("XIOS_GL_DEBUG"))
            fprintf(stderr, "libGL: OpenGL %d.%d context from %s: %s\n", major, minor, lib_name[l], ctx ? "yes" : "no");
        if (!ctx)
            continue;
        pthread_mutex_lock(&lock);
        others[other_count].c = ctx;
        others[other_count++].lib = l;
        if (!current)
            activate(l);
        pthread_mutex_unlock(&lock);
        return ctx;
    }
    return NULL;
}
EXPORT GLXContext glXCreateContextAttribs(Display *d, GLXFBConfig c, GLXContext s, Bool direct, const int *a) {
    return glXCreateContextAttribsARB(d, c, s, direct, a);
}

EXPORT GLXContext glXCreateContext(Display *d, XVisualInfo *v, GLXContext share, Bool direct) {
    pick();
    return CALL(base, glXCreateContext)(d, v, share && owner(share) == base ? share : NULL, direct);
}
EXPORT GLXContext glXCreateNewContext(Display *d, GLXFBConfig c, int type, GLXContext share, Bool direct) {
    pick();
    return CALL(base, glXCreateNewContext)(d, c, type, share && owner(share) == base ? share : NULL, direct);
}
EXPORT void glXDestroyContext(Display *d, GLXContext c) {
    pick();
    CALL(owner(c), glXDestroyContext)(d, c);
    pthread_mutex_lock(&lock);
    for (int i = 0; i < other_count; i++)
        if (others[i].c == c)
            others[i] = others[--other_count];
    pthread_mutex_unlock(&lock);
}

static Bool make_current(Display *d, GLXDrawable draw, GLXDrawable read, GLXContext c, bool two) {
    pick();
    int was = current ? owner(current) : active, l = c ? owner(c) : was;
    if (current && was != l)
        CALL(was, glXMakeCurrent)(d, None, NULL);
    Bool ok = two ? CALL(l, glXMakeContextCurrent)(d, draw, read, c) : CALL(l, glXMakeCurrent)(d, draw, c);
    if (ok) {
        current = c;
        if (c && l != active) {
            pthread_mutex_lock(&lock);
            activate(l);
            pthread_mutex_unlock(&lock);
        }
    }
    return ok;
}
EXPORT Bool glXMakeCurrent(Display *d, GLXDrawable w, GLXContext c) { return make_current(d, w, w, c, false); }
EXPORT Bool glXMakeContextCurrent(Display *d, GLXDrawable w, GLXDrawable r, GLXContext c) { return make_current(d, w, r, c, true); }
// Asked by libepoxy in programs without any GLX: must not pick a library.
EXPORT GLXContext glXGetCurrentContext(void) { return current; }
EXPORT Bool glXIsDirect(Display *d, GLXContext c) {
    pick();
    return CALL(owner(c), glXIsDirect)(d, c);
}
EXPORT int glXQueryContext(Display *d, GLXContext c, int a, int *v) {
    pick();
    return CALL(owner(c), glXQueryContext)(d, c, a, v);
}

// Configs and visuals: always the first library's.
EXPORT GLXFBConfig *glXGetFBConfigs(Display *d, int s, int *n) { pick(); return CALL(base, glXGetFBConfigs)(d, s, n); }
EXPORT GLXFBConfig *glXChooseFBConfig(Display *d, int s, const int *a, int *n) { pick(); return CALL(base, glXChooseFBConfig)(d, s, a, n); }
EXPORT int glXGetFBConfigAttrib(Display *d, GLXFBConfig c, int a, int *v) { pick(); return CALL(base, glXGetFBConfigAttrib)(d, c, a, v); }
EXPORT XVisualInfo *glXGetVisualFromFBConfig(Display *d, GLXFBConfig c) { pick(); return CALL(base, glXGetVisualFromFBConfig)(d, c); }
EXPORT XVisualInfo *glXChooseVisual(Display *d, int s, int *a) { pick(); return CALL(base, glXChooseVisual)(d, s, a); }
EXPORT int glXGetConfig(Display *d, XVisualInfo *v, int a, int *r) { pick(); return CALL(base, glXGetConfig)(d, v, a, r); }

// Drawables made from a config belong to the active library.
EXPORT GLXWindow glXCreateWindow(Display *d, GLXFBConfig c, Window w, const int *a) { pick(); return CALL(active, glXCreateWindow)(d, config_in(active, d, c), w, a); }
EXPORT GLXPixmap glXCreatePixmap(Display *d, GLXFBConfig c, Pixmap p, const int *a) { pick(); return CALL(active, glXCreatePixmap)(d, config_in(active, d, c), p, a); }
EXPORT GLXPbuffer glXCreatePbuffer(Display *d, GLXFBConfig c, const int *a) { pick(); return CALL(active, glXCreatePbuffer)(d, config_in(active, d, c), a); }

// gl4es doesn't list the extensions that lead to a newer context, so programs wouldn't ask.
static const char *extensions(const char *s) {
    static char text[4096];
    if (base != GL4ES || forced || !s)
        return s;
    pthread_mutex_lock(&lock);
    if (!*text) {
        snprintf(text, sizeof text - 80, "%s", s);
        if (!strstr(text, "GLX_ARB_create_context_profile"))
            strcat(text, " GLX_ARB_create_context_profile");
        if (!strstr(text, "GLX_ARB_create_context "))
            strcat(text, " GLX_ARB_create_context ");
    }
    pthread_mutex_unlock(&lock);
    return text;
}
EXPORT const char *glXQueryExtensionsString(Display *d, int s) { pick(); return extensions(CALL(base, glXQueryExtensionsString)(d, s)); }
EXPORT const char *glXGetClientString(Display *d, int n) {
    pick();
    const char *s = CALL(base, glXGetClientString)(d, n);
    return n == GLX_EXTENSIONS ? extensions(s) : s;
}
EXPORT const char *glXQueryServerString(Display *d, int s, int n) {
    pick();
    const char *r = CALL(base, glXQueryServerString)(d, s, n);
    return n == GLX_EXTENSIONS ? extensions(r) : r;
}
