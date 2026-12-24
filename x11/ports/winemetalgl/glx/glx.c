/*
 * libGL.1.dylib of the `metalgl` package: desktop OpenGL and GLX on WineMetalGL's core (Metal).
 *
 * The gl* functions are stubs from gen-stubs.py. This file is GLX 1.4 on the client side only: the X
 * server never hears of it, as nothing here is shared with the server but the frames, which
 * libxios-metal presents (XIOS-IOSURFACE and Present).
 *
 * Not supported: rendering to X pixmaps (GLXPixmap, GLX_EXT_texture_from_pixmap), indirect contexts,
 * overlays, stereo, color index visuals. A swap interval above 1 counts as 1.
 *
 * MIT.
 */
#define GLX_GLXEXT_PROTOTYPES
#include <GL/glx.h>
#include <GL/glxext.h>
#include <X11/Xlib-xcb.h>
#include <X11/Xutil.h>
#include <xcb/present.h>
#include <xcb/xcb.h>

#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "winemetalgl/driver.h"
#include "xios_metal_layer.h"

#define EXPORT __attribute__((visibility("default")))

/* ---- the gl* table ---------------------------------------------------------------------------- */

extern const char *const metalgl_names[];
extern void *metalgl_table[];

static long gl_missing(void) { return 0; }

__attribute__((constructor)) static void metalgl_load(void)
{
    /* Meant for Windows games: a log file per process, and handlers for the program's signals. */
    setenv("WINEMETALGL_LOG_FILE", "0", 0);
    setenv("WINEMETALGL_CRASH_HANDLER", "0", 0);
    const int bad = wmgl_initialize(WMGL_DRIVER_ABI_VERSION);
    if (bad) fprintf(stderr, "metalgl: WineMetalGL refused to start (%d)\n", bad);
    for (int i = 0; metalgl_names[i]; i++) {
        void *f = bad ? NULL : wmgl_get_proc_address(metalgl_names[i]);
        metalgl_table[i] = f ? f : (void *)gl_missing;
    }
}

#define GL(ret, name, args) ((ret (*) args) wmgl_get_proc_address(#name))

/* ---- configurations --------------------------------------------------------------------------- */

struct __GLXFBConfigRec {
    int id;                             /* GLX_FBCONFIG_ID */
    int format;                         /* the core's format number, from 1 */
    int screen, depth;                  /* the visual's; 0: no window */
    VisualID visual;
    struct wmgl_pixel_format f;
};

struct configs {
    struct configs *next;
    Display *dpy;
    int screen, count;
    struct __GLXFBConfigRec *list;
};

static pthread_mutex_t s_lock = PTHREAD_MUTEX_INITIALIZER;
static struct configs *s_configs;

static VisualID visual_of_depth(Display *dpy, int screen, int depth)
{
    Visual *def = DefaultVisual(dpy, screen);
    XVisualInfo t = { .screen = screen, .depth = depth, .class = TrueColor }, *v;
    int n = 0;
    VisualID id = 0;
    v = XGetVisualInfo(dpy, VisualScreenMask | VisualDepthMask | VisualClassMask, &t, &n);
    for (int i = 0; i < n; i++)
        if (!id || v[i].visual == def) id = v[i].visualid;
    if (v) XFree(v);
    return id;
}

static struct configs *configs_of(Display *dpy, int screen)
{
    if (!dpy) return NULL;
    if (screen < 0 || screen >= ScreenCount(dpy)) return NULL;
    pthread_mutex_lock(&s_lock);
    struct configs *c = s_configs;
    while (c && !(c->dpy == dpy && c->screen == screen)) c = c->next;
    if (!c && (c = calloc(1, sizeof(*c)))) {
        const unsigned total = wmgl_get_pixel_formats(NULL, 0, NULL);
        struct wmgl_pixel_format *f = calloc(total, sizeof(*f));
        const VisualID v24 = visual_of_depth(dpy, screen, 24), v32 = visual_of_depth(dpy, screen, 32);
        c->dpy = dpy;
        c->screen = screen;
        c->list = calloc(total * 2, sizeof(*c->list));
        wmgl_get_pixel_formats(f, total, NULL);
        /* Opaque visuals first, so that a program that doesn't care gets one. */
        for (int pass = 0; pass < 2; pass++)
            for (unsigned i = 0; i < total; i++) {
                if (pass && (!v32 || !f[i].draw_to_window || !f[i].alpha_bits)) continue;
                struct __GLXFBConfigRec *r = &c->list[c->count++];
                r->id = c->count;
                r->format = (int)i + 1;
                r->screen = screen;
                r->f = f[i];
                r->depth = !f[i].draw_to_window ? 0 : pass ? 32 : 24;
                r->visual = !f[i].draw_to_window ? 0 : pass ? v32 : v24;
            }
        free(f);
        c->next = s_configs;
        s_configs = c;
    }
    pthread_mutex_unlock(&s_lock);
    return c;
}

static int config_get(const struct __GLXFBConfigRec *c, int attribute, int *value)
{
    const struct wmgl_pixel_format *f = &c->f;
    switch (attribute) {
    case GLX_FBCONFIG_ID: *value = c->id; break;
    case GLX_USE_GL: *value = True; break;
    case GLX_BUFFER_SIZE: *value = f->red_bits + f->green_bits + f->blue_bits + f->alpha_bits; break;
    case GLX_LEVEL: *value = 0; break;
    case GLX_RGBA: *value = True; break;
    case GLX_DOUBLEBUFFER: *value = f->double_buffer; break;
    case GLX_STEREO: *value = False; break;
    case GLX_AUX_BUFFERS: *value = f->aux_buffers; break;
    case GLX_RED_SIZE: *value = f->red_bits; break;
    case GLX_GREEN_SIZE: *value = f->green_bits; break;
    case GLX_BLUE_SIZE: *value = f->blue_bits; break;
    case GLX_ALPHA_SIZE: *value = f->alpha_bits; break;
    case GLX_DEPTH_SIZE: *value = f->depth_bits; break;
    case GLX_STENCIL_SIZE: *value = f->stencil_bits; break;
    case GLX_ACCUM_RED_SIZE: case GLX_ACCUM_GREEN_SIZE: case GLX_ACCUM_BLUE_SIZE: case GLX_ACCUM_ALPHA_SIZE:
        *value = f->accum_bits / 4; break;
    case GLX_RENDER_TYPE: *value = f->float_components ? GLX_RGBA_FLOAT_BIT_ARB : GLX_RGBA_BIT; break;
    case GLX_DRAWABLE_TYPE:
        *value = (f->draw_to_window ? GLX_WINDOW_BIT : 0) | (f->accum_bits || f->double_buffer ? 0 : GLX_PBUFFER_BIT);
        if (!f->draw_to_window) *value = GLX_PBUFFER_BIT;
        break;
    case GLX_X_RENDERABLE: *value = f->draw_to_window ? True : False; break;
    case GLX_VISUAL_ID: *value = (int)c->visual; break;
    case GLX_X_VISUAL_TYPE: *value = c->visual ? GLX_TRUE_COLOR : GLX_NONE; break;
    case GLX_CONFIG_CAVEAT: *value = GLX_NONE; break;
    case GLX_TRANSPARENT_TYPE: *value = GLX_NONE; break;
    case GLX_TRANSPARENT_INDEX_VALUE: case GLX_TRANSPARENT_RED_VALUE: case GLX_TRANSPARENT_GREEN_VALUE:
    case GLX_TRANSPARENT_BLUE_VALUE: case GLX_TRANSPARENT_ALPHA_VALUE: *value = 0; break;
    case GLX_MAX_PBUFFER_WIDTH: *value = f->max_pbuffer_width; break;
    case GLX_MAX_PBUFFER_HEIGHT: *value = f->max_pbuffer_height; break;
    case GLX_MAX_PBUFFER_PIXELS: *value = f->max_pbuffer_pixels; break;
    case GLX_SAMPLE_BUFFERS: *value = f->sample_buffers; break;
    case GLX_SAMPLES: *value = f->samples; break;
    case GLX_SCREEN: *value = c->screen; break;
    case GLX_FRAMEBUFFER_SRGB_CAPABLE_ARB: *value = f->srgb_capable; break;
    default: *value = 0; return GLX_BAD_ATTRIBUTE;
    }
    return Success;
}

/* What the caller asked for: attribute/value pairs, GLX_DONT_CARE left out. */
struct wants { int n, a[64][2]; };

static void want(struct wants *w, int attribute, int value)
{
    for (int i = 0; i < w->n; i++)
        if (w->a[i][0] == attribute) {
            w->a[i][1] = value;
            return;
        }
    if (w->n < 64) {
        w->a[w->n][0] = attribute;
        w->a[w->n++][1] = value;
    }
}

static int wanted(const struct wants *w, int attribute, int otherwise)
{
    for (int i = 0; i < w->n; i++)
        if (w->a[i][0] == attribute) return w->a[i][1];
    return otherwise;
}

static int matches(const struct __GLXFBConfigRec *c, const struct wants *w)
{
    for (int i = 0; i < w->n; i++) {
        const int a = w->a[i][0], v = w->a[i][1];
        int have;
        if (v == (int)GLX_DONT_CARE) continue;
        if (config_get(c, a, &have) != Success) return 0;
        switch (a) {
        case GLX_BUFFER_SIZE: case GLX_AUX_BUFFERS: case GLX_RED_SIZE: case GLX_GREEN_SIZE: case GLX_BLUE_SIZE:
        case GLX_ALPHA_SIZE: case GLX_DEPTH_SIZE: case GLX_STENCIL_SIZE: case GLX_ACCUM_RED_SIZE:
        case GLX_ACCUM_GREEN_SIZE: case GLX_ACCUM_BLUE_SIZE: case GLX_ACCUM_ALPHA_SIZE: case GLX_SAMPLE_BUFFERS:
        case GLX_SAMPLES:
            if (have < v) return 0;
            break;
        case GLX_RENDER_TYPE: case GLX_DRAWABLE_TYPE:
            if ((have & v) != v) return 0;
            break;
        case GLX_MAX_PBUFFER_WIDTH: case GLX_MAX_PBUFFER_HEIGHT: case GLX_MAX_PBUFFER_PIXELS:
        case GLX_TRANSPARENT_INDEX_VALUE: case GLX_TRANSPARENT_RED_VALUE: case GLX_TRANSPARENT_GREEN_VALUE:
        case GLX_TRANSPARENT_BLUE_VALUE: case GLX_TRANSPARENT_ALPHA_VALUE:
            break;
        default:
            if (have != v) return 0;
        }
    }
    return 1;
}

/* GLX 1.4 table 3.4, for what differs between our configurations. Lower is better. */
static long long rank(const struct __GLXFBConfigRec *c, const struct wants *w)
{
    const struct wmgl_pixel_format *f = &c->f;
    int color = 0;
    if (wanted(w, GLX_RED_SIZE, 0) > 0) color += f->red_bits;
    if (wanted(w, GLX_GREEN_SIZE, 0) > 0) color += f->green_bits;
    if (wanted(w, GLX_BLUE_SIZE, 0) > 0) color += f->blue_bits;
    if (wanted(w, GLX_ALPHA_SIZE, 0) > 0) color += f->alpha_bits;
    long long r = 255 - color;
    r = r << 8 | (f->red_bits + f->green_bits + f->blue_bits + f->alpha_bits);
    r = r << 1 | f->double_buffer;
    r = r << 6 | f->samples;
    r = r << 6 | (63 - f->depth_bits);
    r = r << 6 | f->stencil_bits;
    r = r << 1 | (f->srgb_capable != 0);
    r = r << 1 | (c->depth == 32);
    return r << 10 | c->id;
}

static GLXFBConfig *choose(Display *dpy, int screen, const struct wants *w, int *count)
{
    struct configs *all = configs_of(dpy, screen);
    *count = 0;
    if (!all) return NULL;
    GLXFBConfig *out = malloc(sizeof(*out) * (all->count + 1));
    const int id = wanted(w, GLX_FBCONFIG_ID, GLX_DONT_CARE);
    int n = 0;
    for (int i = 0; i < all->count; i++) {
        struct __GLXFBConfigRec *c = &all->list[i];
        if (id != (int)GLX_DONT_CARE ? c->id != id : !matches(c, w)) continue;
        int at = n++;
        for (; at > 0 && rank(out[at - 1], w) > rank(c, w); at--) out[at] = out[at - 1];
        out[at] = c;
    }
    if (!n) {
        XFree(out);
        return NULL;
    }
    *count = n;
    return out;
}

EXPORT GLXFBConfig *glXChooseFBConfig(Display *dpy, int screen, const int *attribs, int *count)
{
    struct wants w = { 0 };
    int n = 0;
    want(&w, GLX_LEVEL, 0);
    want(&w, GLX_STEREO, False);
    want(&w, GLX_DRAWABLE_TYPE, GLX_WINDOW_BIT);
    want(&w, GLX_RENDER_TYPE, GLX_RGBA_BIT);
    for (; attribs && attribs[0] != None; attribs += 2) want(&w, attribs[0], attribs[1]);
    GLXFBConfig *r = choose(dpy, screen, &w, &n);
    if (count) *count = n;
    return r;
}

EXPORT GLXFBConfig *glXGetFBConfigs(Display *dpy, int screen, int *count)
{
    struct configs *all = configs_of(dpy, screen);
    if (count) *count = 0;
    if (!all) return NULL;
    GLXFBConfig *out = malloc(sizeof(*out) * all->count);
    for (int i = 0; i < all->count; i++) out[i] = &all->list[i];
    if (count) *count = all->count;
    return out;
}

EXPORT int glXGetFBConfigAttrib(Display *dpy, GLXFBConfig c, int attribute, int *value)
{
    (void)dpy;
    if (!c) return GLX_BAD_VALUE;
    if (attribute == GLX_RGBA || attribute == GLX_USE_GL) return GLX_BAD_ATTRIBUTE;
    return config_get(c, attribute, value);
}

EXPORT XVisualInfo *glXGetVisualFromFBConfig(Display *dpy, GLXFBConfig c)
{
    int n;
    if (!c || !c->visual) return NULL;
    XVisualInfo t = { .visualid = c->visual, .screen = c->screen };
    return XGetVisualInfo(dpy, VisualIDMask | VisualScreenMask, &t, &n);
}

EXPORT XVisualInfo *glXChooseVisual(Display *dpy, int screen, int *attribs)
{
    struct wants w = { 0 };
    int rgba = 0, n = 0;
    want(&w, GLX_DOUBLEBUFFER, False);
    want(&w, GLX_DRAWABLE_TYPE, GLX_WINDOW_BIT);
    for (const int *a = attribs; a && *a != None; a++) {
        switch (*a) {
        case GLX_USE_GL: break;
        case GLX_RGBA: rgba = 1; break;
        case GLX_DOUBLEBUFFER: case GLX_STEREO: case GLX_FRAMEBUFFER_SRGB_CAPABLE_ARB: want(&w, *a, True); break;
        default: want(&w, a[0], a[1]); a++;
        }
    }
    if (!rgba) return NULL;
    GLXFBConfig *c = choose(dpy, screen, &w, &n);
    XVisualInfo *v = c ? glXGetVisualFromFBConfig(dpy, c[0]) : NULL;
    if (c) XFree(c);
    return v;
}

/* A visual says less than a configuration: the one for programs that know only visuals has
 * everything (double buffering, 24-bit depth, stencil). */
static GLXFBConfig config_of_visual(Display *dpy, int screen, VisualID visual)
{
    struct configs *all = configs_of(dpy, screen);
    for (int i = 0; all && i < all->count; i++) {
        struct __GLXFBConfigRec *c = &all->list[i];
        if (c->visual == visual && c->f.double_buffer && c->f.depth_bits == 24 && c->f.stencil_bits && !c->f.samples)
            return c;
    }
    return NULL;
}

EXPORT int glXGetConfig(Display *dpy, XVisualInfo *v, int attribute, int *value)
{
    GLXFBConfig c = v ? config_of_visual(dpy, v->screen, v->visualid) : NULL;
    if (!c) {
        *value = 0;
        return attribute == GLX_USE_GL ? Success : GLX_BAD_VISUAL;
    }
    return config_get(c, attribute, value);
}

/* ---- drawables -------------------------------------------------------------------------------- */

struct drawable {
    struct drawable *next;
    Display *dpy;
    GLXDrawable id;                     /* what the program calls it */
    Window window;                      /* 0: a pbuffer */
    GLXFBConfig config;
    wmgl_surface *surface;
    void *layer;
    int width, height, interval;
    unsigned long events;
    uint32_t eid;
    xcb_special_event_t *special;       /* the window's size, without asking at every swap */
    int gone;
};

struct __GLXcontextRec {
    wmgl_context *core;
    Display *dpy;
    GLXFBConfig config;
    int screen, type;
};

static struct drawable *s_drawables;
static __thread struct {
    GLXContext context;
    struct drawable *draw, *read;
} t;

static int no_vsync(void)
{
    static int v = -1;
    if (v < 0) {
        const char *e = getenv("vblank_mode");
        v = e && !strcmp(e, "0");
    }
    return v;
}

static struct drawable *drawable_find(Display *dpy, GLXDrawable id)
{
    struct drawable *d = s_drawables;
    while (d && !(d->dpy == dpy && d->id == id)) d = d->next;
    return d;
}

static void drawable_free(struct drawable *d)
{
    if (d->surface) wmgl_surface_destroy(d->surface);
    if (d->layer) xios_metal_layer_destroy(d->layer);
    if (d->special) xcb_unregister_for_special_event(XGetXCBConnection(d->dpy), d->special);
    free(d);
}

static void drawable_destroy(Display *dpy, GLXDrawable id)
{
    pthread_mutex_lock(&s_lock);
    struct drawable **p = &s_drawables, *d;
    while ((d = *p) && !(d->dpy == dpy && d->id == id)) p = &d->next;
    if (d) *p = d->next;
    pthread_mutex_unlock(&s_lock);
    if (!d) return;
    if (t.draw == d || t.read == d) {
        wmgl_make_current(t.context ? t.context->core : NULL, NULL, NULL);
        t.draw = t.read = NULL;
    }
    drawable_free(d);
}

static void drawable_add(struct drawable *d)
{
    pthread_mutex_lock(&s_lock);
    d->next = s_drawables;
    s_drawables = d;
    pthread_mutex_unlock(&s_lock);
}

static struct drawable *window_create(Display *dpy, GLXDrawable id, Window window, GLXFBConfig config)
{
    xcb_connection_t *c = XGetXCBConnection(dpy);
    XFlush(dpy);                        /* the window may be in Xlib's queue still */
    xcb_get_geometry_reply_t *g = xcb_get_geometry_reply(c, xcb_get_geometry(c, (xcb_window_t)window), NULL);
    if (!g) return NULL;
    struct drawable *d = calloc(1, sizeof(*d));
    d->dpy = dpy;
    d->id = id;
    d->window = window;
    d->config = config;
    d->width = g->width;
    d->height = g->height;
    d->layer = xios_metal_layer_create_x11(c, (uint32_t)window, g->depth);
    free(g);
    if (!d->layer) {
        fprintf(stderr, "metalgl: this X server can't show Metal frames (it needs XIOS-IOSURFACE)\n");
        free(d);
        return NULL;
    }
    d->eid = xcb_generate_id(c);
    d->special = xcb_register_for_special_xge(c, &xcb_present_id, d->eid, NULL);
    xcb_present_select_input(c, d->eid, (xcb_window_t)window, XCB_PRESENT_EVENT_MASK_CONFIGURE_NOTIFY);
    d->surface = wmgl_surface_create_window(d->layer, config->format, d->width, d->height);
    /* The layer does the pacing: the core's own way for interval 0 is a copy and a thread. */
    wmgl_surface_flush(d->surface, WMGL_FLUSH_UPDATED | WMGL_FLUSH_INTERVAL, d->width, d->height, 1);
    d->interval = no_vsync() ? 0 : 1;
    xios_metal_layer_set_interval(d->layer, d->interval);
    drawable_add(d);
    return d;
}

static void drawable_update(struct drawable *d)
{
    xcb_generic_event_t *ev;
    int w = d->width, h = d->height;
    if (!d->special) return;
    while ((ev = xcb_poll_for_special_event(XGetXCBConnection(d->dpy), d->special))) {
        xcb_present_configure_notify_event_t *e = (void *)ev;
        if (e->event_type == XCB_PRESENT_EVENT_CONFIGURE_NOTIFY) {
            if (e->pixmap_flags & 1) d->gone = 1;       /* PresentWindowDestroyed */
            else w = e->width, h = e->height;
        }
        free(ev);
    }
    if (w == d->width && h == d->height) return;
    d->width = w;
    d->height = h;
    wmgl_surface_flush(d->surface, WMGL_FLUSH_UPDATED, w, h, 0);
}

/* Windows the program destroyed without telling GLX (GLX 1.2 programs can't). */
static void drawables_sweep(void)
{
    struct drawable *dead = NULL;
    pthread_mutex_lock(&s_lock);
    for (struct drawable **p = &s_drawables, *d; (d = *p);) {
        if (d->gone && d != t.draw && d != t.read) {
            *p = d->next;
            d->next = dead;
            dead = d;
        } else {
            p = &d->next;
        }
    }
    pthread_mutex_unlock(&s_lock);
    while (dead) {
        struct drawable *d = dead;
        dead = d->next;
        drawable_free(d);
    }
}

static struct drawable *drawable_get(Display *dpy, GLXDrawable id, GLXFBConfig config)
{
    if (!id) return NULL;
    pthread_mutex_lock(&s_lock);
    struct drawable *d = drawable_find(dpy, id);
    pthread_mutex_unlock(&s_lock);
    if (d) {
        drawable_update(d);
        if (!d->gone) return d;
        drawable_destroy(dpy, id);      /* its XID is in use again */
    }
    return window_create(dpy, id, (Window)id, config);
}

EXPORT GLXWindow glXCreateWindow(Display *dpy, GLXFBConfig config, Window win, const int *attribs)
{
    (void)attribs;
    if (!config || !config->visual) return None;
    const GLXWindow id = XAllocID(dpy);
    return window_create(dpy, id, win, config) ? id : None;
}
EXPORT void glXDestroyWindow(Display *dpy, GLXWindow id) { drawable_destroy(dpy, id); }

EXPORT GLXPbuffer glXCreatePbuffer(Display *dpy, GLXFBConfig config, const int *attribs)
{
    struct drawable *d = config ? calloc(1, sizeof(*d)) : NULL;
    if (!d) return None;
    for (; attribs && attribs[0] != None; attribs += 2) {
        if (attribs[0] == GLX_PBUFFER_WIDTH) d->width = attribs[1];
        if (attribs[0] == GLX_PBUFFER_HEIGHT) d->height = attribs[1];
    }
    d->dpy = dpy;
    d->id = XAllocID(dpy);
    d->config = config;
    d->surface = wmgl_surface_create_pbuffer(config->format, d->width > 0 ? d->width : 1, d->height > 0 ? d->height : 1);
    if (!d->surface) {
        free(d);
        return None;
    }
    drawable_add(d);
    return d->id;
}
EXPORT void glXDestroyPbuffer(Display *dpy, GLXPbuffer id) { drawable_destroy(dpy, id); }

static GLXPixmap no_pixmaps(void)
{
    fprintf(stderr, "metalgl: rendering to X pixmaps is not supported\n");
    return None;
}
EXPORT GLXPixmap glXCreatePixmap(Display *dpy, GLXFBConfig c, Pixmap p, const int *a)
{ (void)dpy; (void)c; (void)p; (void)a; return no_pixmaps(); }
EXPORT GLXPixmap glXCreateGLXPixmap(Display *dpy, XVisualInfo *v, Pixmap p)
{ (void)dpy; (void)v; (void)p; return no_pixmaps(); }
EXPORT void glXDestroyPixmap(Display *dpy, GLXPixmap p) { (void)dpy; (void)p; }
EXPORT void glXDestroyGLXPixmap(Display *dpy, GLXPixmap p) { (void)dpy; (void)p; }

EXPORT void glXQueryDrawable(Display *dpy, GLXDrawable id, int attribute, unsigned int *value)
{
    pthread_mutex_lock(&s_lock);
    struct drawable *d = drawable_find(dpy, id);
    pthread_mutex_unlock(&s_lock);
    *value = 0;
    if (!d) return;
    drawable_update(d);
    switch (attribute) {
    case GLX_WIDTH: *value = (unsigned)d->width; break;
    case GLX_HEIGHT: *value = (unsigned)d->height; break;
    case GLX_PRESERVED_CONTENTS: *value = True; break;
    case GLX_FBCONFIG_ID: *value = (unsigned)d->config->id; break;
    case GLX_SWAP_INTERVAL_EXT: *value = (unsigned)d->interval; break;
    case GLX_MAX_SWAP_INTERVAL_EXT: *value = 1; break;
    }
}
EXPORT void glXSelectEvent(Display *dpy, GLXDrawable id, unsigned long mask)
{
    struct drawable *d = drawable_find(dpy, id);
    if (d) d->events = mask;
}
EXPORT void glXGetSelectedEvent(Display *dpy, GLXDrawable id, unsigned long *mask)
{
    struct drawable *d = drawable_find(dpy, id);
    *mask = d ? d->events : 0;
}

/* ---- contexts --------------------------------------------------------------------------------- */

static GLXContext context_create(Display *dpy, GLXFBConfig config, GLXContext share, const int *attribs)
{
    int core[32], n = 0, error = 0, type = GLX_RGBA_TYPE;
    for (; attribs && attribs[0] != None && n < 30; attribs += 2) {
        if (attribs[0] == GLX_RENDER_TYPE) type = attribs[1];
        else {
            core[n++] = attribs[0];     /* GLX's numbers are WGL's */
            core[n++] = attribs[1];
        }
    }
    core[n] = 0;
    wmgl_context *c = config ? wmgl_context_create(config->format, share ? share->core : NULL, core, &error) : NULL;
    if (!c) {
        if (error == WMGL_ERROR_NO_DEVICE)
            fprintf(stderr, "metalgl: no Metal device; is the program signed with the GPU entitlements?\n");
        return NULL;
    }
    GLXContext ctx = calloc(1, sizeof(*ctx));
    ctx->core = c;
    ctx->dpy = dpy;
    ctx->config = config;
    ctx->screen = config->screen;
    ctx->type = type;
    return ctx;
}

EXPORT GLXContext glXCreateContextAttribsARB(Display *dpy, GLXFBConfig c, GLXContext share, Bool direct, const int *a)
{ (void)direct; return context_create(dpy, c, share, a); }
EXPORT GLXContext glXCreateNewContext(Display *dpy, GLXFBConfig c, int type, GLXContext share, Bool direct)
{ (void)direct; const int a[] = { GLX_RENDER_TYPE, type, None }; return context_create(dpy, c, share, a); }
EXPORT GLXContext glXCreateContext(Display *dpy, XVisualInfo *v, GLXContext share, Bool direct)
{ (void)direct; return context_create(dpy, v ? config_of_visual(dpy, v->screen, v->visualid) : NULL, share, NULL); }

EXPORT Bool glXMakeContextCurrent(Display *dpy, GLXDrawable draw, GLXDrawable read, GLXContext ctx)
{
    if (!ctx) {
        if (t.context) wmgl_make_current(NULL, NULL, NULL);
        t.context = NULL;
        t.draw = t.read = NULL;
        drawables_sweep();
        return True;
    }
    struct drawable *d = drawable_get(dpy, draw, ctx->config);
    struct drawable *r = read == draw ? d : drawable_get(dpy, read, ctx->config);
    if ((draw && !d) || (read && !r)) return False;
    if (!wmgl_make_current(ctx->core, d ? d->surface : NULL, r ? r->surface : NULL)) return False;
    t.context = ctx;
    t.draw = d;
    t.read = r;
    drawables_sweep();
    return True;
}
EXPORT Bool glXMakeCurrent(Display *dpy, GLXDrawable drawable, GLXContext ctx)
{ return glXMakeContextCurrent(dpy, drawable, drawable, ctx); }

EXPORT void glXDestroyContext(Display *dpy, GLXContext ctx)
{
    (void)dpy;
    if (!ctx) return;
    if (t.context == ctx) glXMakeContextCurrent(dpy, None, None, NULL);
    wmgl_context_destroy(ctx->core);
    free(ctx);
}

EXPORT GLXContext glXGetCurrentContext(void) { return t.context; }
EXPORT Display *glXGetCurrentDisplay(void) { return t.context ? t.context->dpy : NULL; }
EXPORT GLXDrawable glXGetCurrentDrawable(void) { return t.draw ? t.draw->id : None; }
EXPORT GLXDrawable glXGetCurrentReadDrawable(void) { return t.read ? t.read->id : None; }
EXPORT Bool glXIsDirect(Display *dpy, GLXContext ctx) { (void)dpy; return ctx != NULL; }
EXPORT void glXCopyContext(Display *dpy, GLXContext a, GLXContext b, unsigned long mask)
{ (void)dpy; (void)a; (void)b; (void)mask; }

EXPORT int glXQueryContext(Display *dpy, GLXContext ctx, int attribute, int *value)
{
    (void)dpy;
    if (!ctx) return GLX_BAD_CONTEXT;
    switch (attribute) {
    case GLX_FBCONFIG_ID: *value = ctx->config->id; return Success;
    case GLX_RENDER_TYPE: *value = ctx->type; return Success;
    case GLX_SCREEN: *value = ctx->screen; return Success;
    }
    return GLX_BAD_ATTRIBUTE;
}

EXPORT void glXSwapBuffers(Display *dpy, GLXDrawable id)
{
    struct drawable *d = t.draw;
    if (!d || d->id != id || d->dpy != dpy) {
        pthread_mutex_lock(&s_lock);
        d = drawable_find(dpy, id);
        pthread_mutex_unlock(&s_lock);
    }
    if (!d || !d->window) return;
    /* The program's own requests first (a resize, a map), as the frame goes past Xlib's queue. */
    XFlush(dpy);
    if (!d->gone) wmgl_surface_swap(d->surface);
    drawable_update(d);
}

EXPORT void glXWaitGL(void) { if (t.context) GL(void, glFinish, (void))(); }
EXPORT void glXWaitX(void) { if (t.context) XSync(t.context->dpy, False); }

static int swap_interval(struct drawable *d, int interval)
{
    if (!d || !d->layer) return GLX_BAD_CONTEXT;
    d->interval = interval < 0 ? 1 : interval > 1 ? 1 : interval;
    xios_metal_layer_set_interval(d->layer, d->interval);
    return 0;
}
EXPORT void glXSwapIntervalEXT(Display *dpy, GLXDrawable id, int interval)
{
    pthread_mutex_lock(&s_lock);
    struct drawable *d = drawable_find(dpy, id);
    pthread_mutex_unlock(&s_lock);
    swap_interval(d, interval);
}
EXPORT int glXSwapIntervalMESA(unsigned int interval) { return swap_interval(t.draw, (int)interval); }
EXPORT int glXGetSwapIntervalMESA(void) { return t.draw ? t.draw->interval : 0; }
EXPORT int glXSwapIntervalSGI(int interval)
{ return interval <= 0 ? GLX_BAD_VALUE : swap_interval(t.draw, interval); }

/* ---- queries ---------------------------------------------------------------------------------- */

static const char s_extensions[] =
    "GLX_ARB_create_context GLX_ARB_create_context_no_error GLX_ARB_create_context_profile "
    "GLX_ARB_create_context_robustness GLX_ARB_framebuffer_sRGB GLX_ARB_get_proc_address GLX_ARB_multisample "
    "GLX_EXT_create_context_es2_profile GLX_EXT_create_context_es_profile GLX_EXT_framebuffer_sRGB "
    "GLX_EXT_swap_control GLX_EXT_visual_info GLX_EXT_visual_rating GLX_MESA_swap_control GLX_SGIX_fbconfig "
    "GLX_SGI_make_current_read GLX_SGI_swap_control";

EXPORT Bool glXQueryExtension(Display *dpy, int *error, int *event)
{ (void)dpy; if (error) *error = 0; if (event) *event = 0; return True; }
EXPORT Bool glXQueryVersion(Display *dpy, int *major, int *minor)
{ (void)dpy; if (major) *major = 1; if (minor) *minor = 4; return True; }
static const char *info(int name)
{
    switch (name) {
    case GLX_VENDOR: return "Xios metalgl (WineMetalGL)";
    case GLX_VERSION: return "1.4";
    case GLX_EXTENSIONS: return s_extensions;
    }
    return NULL;
}
EXPORT const char *glXGetClientString(Display *dpy, int name) { (void)dpy; return info(name); }
EXPORT const char *glXQueryServerString(Display *dpy, int screen, int name) { (void)dpy; (void)screen; return info(name); }
EXPORT const char *glXQueryExtensionsString(Display *dpy, int screen) { (void)dpy; (void)screen; return s_extensions; }

/* ---- X fonts as display lists ------------------------------------------------------------------ */

EXPORT void glXUseXFont(Font font, int first, int count, int list)
{
    if (!t.context) return;
    Display *dpy = t.context->dpy;
    XFontStruct *fs = XQueryFont(dpy, font);
    if (!fs) return;
    const int w = fs->max_bounds.rbearing - fs->min_bounds.lbearing + 2, h = fs->ascent + fs->descent + 2;
    const int left = -fs->min_bounds.lbearing + 1, stride = (w + 7) / 8;
    Pixmap pix = XCreatePixmap(dpy, RootWindow(dpy, t.context->screen), (unsigned)w, (unsigned)h, 1);
    GC gc = XCreateGC(dpy, pix, 0, NULL);
    unsigned char *bits = malloc((size_t)stride * h);
    XSetFont(dpy, gc, font);
    GL(void, glPushClientAttrib, (GLbitfield))(GL_CLIENT_PIXEL_STORE_BIT);
    GL(void, glPixelStorei, (GLenum, GLint))(GL_UNPACK_ALIGNMENT, 1);
    GL(void, glPixelStorei, (GLenum, GLint))(GL_UNPACK_ROW_LENGTH, 0);
    for (int i = 0; i < count; i++) {
        const int c = first + i;
        XChar2b ch = { (unsigned char)(c >> 8), (unsigned char)c };
        int dir, asc, desc;
        XCharStruct m;
        XSetForeground(dpy, gc, 0);
        XFillRectangle(dpy, pix, gc, 0, 0, (unsigned)w, (unsigned)h);
        XSetForeground(dpy, gc, 1);
        XTextExtents16(fs, &ch, 1, &dir, &asc, &desc, &m);
        XDrawString16(dpy, pix, gc, left, fs->ascent + 1, &ch, 1);
        XImage *im = XGetImage(dpy, pix, 0, 0, (unsigned)w, (unsigned)h, 1, XYPixmap);
        memset(bits, 0, (size_t)stride * h);
        for (int y = 0; im && y < h; y++)
            for (int x = 0; x < w; x++)
                if (XGetPixel(im, x, y)) bits[(h - 1 - y) * stride + x / 8] |= 0x80 >> (x % 8);
        if (im) XDestroyImage(im);
        GL(void, glNewList, (GLuint, GLenum))((GLuint)(list + i), GL_COMPILE);
        GL(void, glBitmap, (GLsizei, GLsizei, GLfloat, GLfloat, GLfloat, GLfloat, const GLubyte *))(
            w, h, left, fs->descent + 1, m.width, 0, bits);
        GL(void, glEndList, (void))();
    }
    GL(void, glPopClientAttrib, (void))();
    free(bits);
    XFreeGC(dpy, gc);
    XFreePixmap(dpy, pix);
    XFreeFontInfo(NULL, fs, 1);
}

/* ---- older names ------------------------------------------------------------------------------ */

EXPORT Display *glXGetCurrentDisplayEXT(void) { return glXGetCurrentDisplay(); }
EXPORT Bool glXMakeCurrentReadSGI(Display *dpy, GLXDrawable d, GLXDrawable r, GLXContext c)
{ return glXMakeContextCurrent(dpy, d, r, c); }
EXPORT GLXDrawable glXGetCurrentReadDrawableSGI(void) { return glXGetCurrentReadDrawable(); }
EXPORT GLXFBConfigSGIX *glXChooseFBConfigSGIX(Display *dpy, int screen, int *a, int *n)
{ return glXChooseFBConfig(dpy, screen, a, n); }
EXPORT int glXGetFBConfigAttribSGIX(Display *dpy, GLXFBConfigSGIX c, int a, int *v) { return glXGetFBConfigAttrib(dpy, c, a, v); }
EXPORT GLXContext glXCreateContextWithConfigSGIX(Display *dpy, GLXFBConfigSGIX c, int type, GLXContext share, Bool direct)
{ return glXCreateNewContext(dpy, c, type, share, direct); }
EXPORT XVisualInfo *glXGetVisualFromFBConfigSGIX(Display *dpy, GLXFBConfigSGIX c) { return glXGetVisualFromFBConfig(dpy, c); }
EXPORT GLXFBConfigSGIX glXGetFBConfigFromVisualSGIX(Display *dpy, XVisualInfo *v)
{ return v ? config_of_visual(dpy, v->screen, v->visualid) : NULL; }

EXPORT __GLXextFuncPtr glXGetProcAddressARB(const GLubyte *name)
{
    if (!name) return NULL;
    if (!strncmp((const char *)name, "glX", 3)) {
        Dl_info self;
        static void *handle;
        if (!handle && dladdr((void *)metalgl_load, &self)) handle = dlopen(self.dli_fname, RTLD_LAZY | RTLD_NOLOAD);
        return handle ? (__GLXextFuncPtr)dlsym(handle, (const char *)name) : NULL;
    }
    return (__GLXextFuncPtr)wmgl_get_proc_address((const char *)name);
}
EXPORT __GLXextFuncPtr glXGetProcAddress(const GLubyte *name) { return glXGetProcAddressARB(name); }
