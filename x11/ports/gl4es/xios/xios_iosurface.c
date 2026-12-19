/*
 * gl4es on Xios: GLX window frames through XIOS-IOSURFACE + Present (see
 * xios_iosurface.h and x11/apps/shared/XiosIOSurfaceProto.h).
 *
 * Per window: three BGRA IOSurfaces, each an ANGLE pbuffer bound to a texture
 * behind a framebuffer object, and an X pixmap made of it. A swap:
 *   1. takes an idle buffer (Present's IdleNotify); its GPU waits for the
 *      server's idle fence, when the server returned one;
 *   2. blits the window's PBuffer into it, flipped (GL rows go bottom-up,
 *      X pixmaps top-down);
 *   3. signals our brokered Metal event and sends its value as the acquire
 *      fence, then PresentPixmap.
 * No CPU waits on the GPU, and at most two frames are queued in the server.
 *
 * GL calls go straight to ANGLE (gl4es's own entry points would see them as
 * the program's); the bindings they change are restored.
 *
 * MIT, as gl4es.
 */
#include "xios_iosurface.h"

#include <X11/Xlib-xcb.h>
#include <xcb/xcb.h>
#include <xcb/xcbext.h>
#include <xcb/present.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>

#include <IOSurface/IOSurfaceRef.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>

#include <dlfcn.h>
#include <pthread.h>
#include <time.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "XiosIOSurfaceProto.h"
#include "xios_metal_sync.h"

extern void *gles, *egl;   /* gl4es's loader handles (ANGLE) */

#define XS_NBUF 3
#define XS_MAX_QUEUED 2

#ifndef EGL_IOSURFACE_ANGLE
#define EGL_IOSURFACE_ANGLE                 0x3454
#define EGL_IOSURFACE_PLANE_ANGLE           0x345A
#define EGL_TEXTURE_TYPE_ANGLE              0x345C
#define EGL_TEXTURE_INTERNAL_FORMAT_ANGLE   0x345D
#endif
#ifndef GL_BGRA_EXT
#define GL_BGRA_EXT                         0x80E1
#endif
#define XS_GL_READ_FRAMEBUFFER              0x8CA8
#define XS_GL_DRAW_FRAMEBUFFER              0x8CA9
#define XS_GL_DRAW_FRAMEBUFFER_BINDING      0x8CA6
#define XS_GL_READ_FRAMEBUFFER_BINDING      0x8CAA

struct xs_buf {
    IOSurfaceRef surface;
    EGLSurface pbuffer;
    GLuint texture, fbo;
    xcb_pixmap_t pixmap;
    int busy;                       /* presented, no IdleNotify yet */
    int idle_cookie_pending;
    unsigned int idle_seq;          /* GetIdleFence request */
};

struct xs_win {
    struct xs_win *next;
    Display *dpy;
    Window win;
    EGLDisplay edpy;                /* the pbuffers' display */
    EGLContext ctx;                 /* the context that owns the textures and FBOs */
    int width, height, depth;
    uint32_t eid;
    xcb_special_event_t *special;
    uint32_t serial, completed;
    struct xs_buf buf[XS_NBUF];
};

/* ---- process state ------------------------------------------------------- */

static int s_state;                 /* 0 untried, 1 on, -1 off */
static int s_debug;                 /* LIBGL_XIOS_DEBUG=1: where swaps wait */
static int s_no_vsync;              /* vblank_mode=0, as with Mesa: async presents */

static double xs_now_ms(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1e3 + ts.tv_nsec / 1e6;
}
static xcb_extension_t s_ext = { XIOS_IOSURFACE_NAME, 0 };
static struct xs_win *s_wins;

/* Textures and FBOs of forgotten windows whose context was not current then.
 * They are deleted at the next swap with that context current, or dropped when
 * the context is destroyed (they go with it: gl4es gives each window's PBuffer
 * its own unshared context). */
struct xs_dead {
    struct xs_dead *next;
    EGLContext ctx;
    int n;
    GLuint texture[XS_NBUF], fbo[XS_NBUF];
};
static struct xs_dead *s_dead;
/* s_wins and s_dead: a window may be forgotten on another thread than the one
 * that swaps. */
static pthread_mutex_t s_lock = PTHREAD_MUTEX_INITIALIZER;
static EGLConfig s_config;
static void *s_server_event;        /* the server's idle timeline */
static unsigned char s_server_token[XIOS_IOSURFACE_TOKEN_SIZE];

static struct {
    PFNEGLCHOOSECONFIGPROC ChooseConfig;
    PFNEGLCREATEPBUFFERFROMCLIENTBUFFERPROC CreatePbufferFromClientBuffer;
    PFNEGLDESTROYSURFACEPROC DestroySurface;
    PFNEGLBINDTEXIMAGEPROC BindTexImage;
    PFNEGLRELEASETEXIMAGEPROC ReleaseTexImage;
    PFNEGLGETERRORPROC GetError;
    PFNEGLQUERYSTRINGPROC QueryString;
    PFNEGLGETPROCADDRESSPROC GetProcAddress;
    PFNEGLCREATESYNCPROC CreateSync;
    PFNEGLDESTROYSYNCPROC DestroySync;
    PFNEGLWAITSYNCPROC WaitSync;
    PFNEGLGETCURRENTCONTEXTPROC GetCurrentContext;
} E;

static struct {
    void (*GenTextures)(GLsizei, GLuint *);
    void (*DeleteTextures)(GLsizei, const GLuint *);
    void (*BindTexture)(GLenum, GLuint);
    void (*TexParameteri)(GLenum, GLenum, GLint);
    void (*ActiveTexture)(GLenum);
    void (*GenFramebuffers)(GLsizei, GLuint *);
    void (*DeleteFramebuffers)(GLsizei, const GLuint *);
    void (*BindFramebuffer)(GLenum, GLuint);
    void (*FramebufferTexture2D)(GLenum, GLenum, GLenum, GLuint, GLint);
    GLenum (*CheckFramebufferStatus)(GLenum);
    void (*GetIntegerv)(GLenum, GLint *);
    GLboolean (*IsEnabled)(GLenum);
    void (*Enable)(GLenum);
    void (*Disable)(GLenum);
    void (*Flush)(void);
    void (*ColorMask)(GLboolean, GLboolean, GLboolean, GLboolean);
    void (*ClearColor)(GLfloat, GLfloat, GLfloat, GLfloat);
    void (*Clear)(GLbitfield);
    void (*GetBooleanv)(GLenum, GLboolean *);
    void (*GetFloatv)(GLenum, GLfloat *);
    const GLubyte *(*GetString)(GLenum);
    void (*BlitFramebuffer)(GLint, GLint, GLint, GLint, GLint, GLint, GLint, GLint,
                            GLbitfield, GLenum);
} G;

static void xs_disable(const char *why)
{
    if (s_state != -1)
        fprintf(stderr, "LIBGL: XIOS-IOSURFACE off (%s); using the PBuffer copy\n", why);
    s_state = -1;
}

/* xios_metal_sync.m calls EGL and glFlush by name; in this library those names
 * would be gl4es's own, so the build maps them here (xios_egl_shim.h). */
const char *xios_shim_eglQueryString(EGLDisplay d, EGLint n) { return E.QueryString(d, n); }
__eglMustCastToProperFunctionPointerType xios_shim_eglGetProcAddress(const char *p) { return E.GetProcAddress(p); }
EGLSync xios_shim_eglCreateSync(EGLDisplay d, EGLenum t, const EGLAttrib *a) { return E.CreateSync(d, t, a); }
EGLBoolean xios_shim_eglDestroySync(EGLDisplay d, EGLSync s) { return E.DestroySync(d, s); }
EGLBoolean xios_shim_eglWaitSync(EGLDisplay d, EGLSync s, EGLint f) { return E.WaitSync(d, s, f); }
EGLint xios_shim_eglGetError(void) { return E.GetError(); }
void xios_shim_glFlush(void) { G.Flush(); }

static int xs_load(void)
{
    if (!egl || !gles)
        return 0;
#define LE(n) if (!(E.n = (void *) dlsym(egl, "egl" #n))) { fprintf(stderr, "LIBGL: no egl" #n "\n"); return 0; }
#define LG(n) if (!(G.n = (void *) dlsym(gles, "gl" #n))) { fprintf(stderr, "LIBGL: no gl" #n "\n"); return 0; }
    LE(ChooseConfig) LE(CreatePbufferFromClientBuffer) LE(DestroySurface)
    LE(BindTexImage) LE(ReleaseTexImage) LE(GetError) LE(QueryString)
    LE(GetProcAddress) LE(CreateSync) LE(DestroySync) LE(WaitSync)
    LE(GetCurrentContext)
    LG(GenTextures) LG(DeleteTextures) LG(BindTexture) LG(TexParameteri)
    LG(ActiveTexture) LG(GenFramebuffers) LG(DeleteFramebuffers) LG(BindFramebuffer)
    LG(FramebufferTexture2D) LG(CheckFramebufferStatus) LG(GetIntegerv)
    LG(IsEnabled) LG(Enable) LG(Disable) LG(Flush) LG(GetString)
    LG(ColorMask) LG(ClearColor) LG(Clear) LG(GetBooleanv) LG(GetFloatv)
#undef LE
#undef LG
    /* A flipped blit: ES 3's, or NV_framebuffer_blit on ES 2 (ANGLE's own
     * ANGLE_framebuffer_blit refuses flips). */
    const char *ext = (const char *) G.GetString(GL_EXTENSIONS);
    const char *ver = (const char *) G.GetString(GL_VERSION);
    if (ext && strstr(ext, "GL_NV_framebuffer_blit"))
        G.BlitFramebuffer = (void *) E.GetProcAddress("glBlitFramebufferNV");
    if (!G.BlitFramebuffer && ver && strncmp(ver, "OpenGL ES 3", 11) == 0)
        G.BlitFramebuffer = (void *) dlsym(gles, "glBlitFramebuffer");
    if (!G.BlitFramebuffer) {
        fprintf(stderr, "LIBGL: no flipping framebuffer blit (%s)\n", ver ? ver : "?");
        return 0;
    }
    return 1;
}

/* ---- the X side ------------------------------------------------------------ */

static int xs_query(xcb_connection_t *c)
{
    const xcb_query_extension_reply_t *ext = xcb_get_extension_data(c, &s_ext);
    const xcb_query_extension_reply_t *pres = xcb_get_extension_data(c, &xcb_present_id);
    if (!ext || !ext->present) {
        xs_disable("the X server has no XIOS-IOSURFACE");
        return 0;
    }
    if (!pres || !pres->present) {
        xs_disable("the X server has no Present");
        return 0;
    }

    xXiosIOSurfaceQueryVersionReq req = {
        .majorVersion = XIOS_IOSURFACE_MAJOR, .minorVersion = XIOS_IOSURFACE_MINOR,
    };
    struct iovec parts[4] = { { 0 }, { 0 }, { &req, sizeof(req) }, { 0 } };
    xcb_protocol_request_t pr = { 1, &s_ext, X_XiosIOSurfaceQueryVersion, 0 };
    unsigned int seq = xcb_send_request(c, XCB_REQUEST_CHECKED, parts + 2, &pr);
    xcb_generic_error_t *err = NULL;
    xXiosIOSurfaceQueryVersionReply *rep = xcb_wait_for_reply(c, seq, &err);
    if (!rep) {
        free(err);
        xs_disable("QueryVersion failed");
        return 0;
    }
    int ok = rep->majorVersion == XIOS_IOSURFACE_MAJOR &&
             (rep->flags & XIOS_IOSURFACE_FLAG_GPU);
    free(rep);
    if (!ok)
        xs_disable("the X server can't import IOSurfaces (no glamor?)");
    return ok;
}

static int xs_send_void(xcb_connection_t *c, int opcode, void *req, size_t size,
                        int checked)
{
    struct iovec parts[4] = { { 0 }, { 0 }, { req, size }, { 0 } };
    xcb_protocol_request_t pr = { 1, &s_ext, opcode, 1 };
    unsigned int seq = xcb_send_request(c, checked ? XCB_REQUEST_CHECKED : 0,
                                        parts + 2, &pr);
    if (!checked)
        return 1;
    xcb_void_cookie_t cookie = { seq };
    xcb_generic_error_t *err = xcb_request_check(c, cookie);
    if (err) {
        fprintf(stderr, "LIBGL: XIOS-IOSURFACE request %d failed: X error %d\n",
                opcode, err->error_code);
        free(err);
        return 0;
    }
    return 1;
}

static unsigned int xs_send_get_idle(xcb_connection_t *c, xcb_pixmap_t pixmap)
{
    xXiosIOSurfaceGetIdleFenceReq req = { .pixmap = pixmap };
    struct iovec parts[4] = { { 0 }, { 0 }, { &req, sizeof(req) }, { 0 } };
    xcb_protocol_request_t pr = { 1, &s_ext, X_XiosIOSurfaceGetIdleFence, 0 };
    return xcb_send_request(c, XCB_REQUEST_CHECKED, parts + 2, &pr);
}

/* ---- buffers ------------------------------------------------------------- */

static IOSurfaceRef xs_surface_create(int w, int h)
{
    size_t bpr = IOSurfaceAlignProperty(kIOSurfaceBytesPerRow, (size_t) w * 4);
    size_t alloc = IOSurfaceAlignProperty(kIOSurfaceAllocSize, bpr * (size_t) h);
    int32_t v[6] = { w, h, 4, (int32_t) bpr, (int32_t) alloc, 0x42475241 /* BGRA */ };
    CFStringRef k[6] = { kIOSurfaceWidth, kIOSurfaceHeight, kIOSurfaceBytesPerElement,
                         kIOSurfaceBytesPerRow, kIOSurfaceAllocSize, kIOSurfacePixelFormat };
    CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (!d)
        return NULL;
    for (int i = 0; i < 6; i++) {
        CFNumberRef n = CFNumberCreate(NULL, kCFNumberSInt32Type, &v[i]);
        CFDictionarySetValue(d, k[i], n);
        CFRelease(n);
    }
    IOSurfaceRef s = IOSurfaceCreate(d);
    CFRelease(d);
    return s;
}

static void xs_buf_free(xcb_connection_t *c, EGLDisplay d, struct xs_buf *b)
{
    if (b->pixmap)
        xcb_free_pixmap(c, b->pixmap);
    if (b->fbo)
        G.DeleteFramebuffers(1, &b->fbo);
    if (b->pbuffer) {
        if (b->texture)
            E.ReleaseTexImage(d, b->pbuffer, EGL_BACK_BUFFER);
        E.DestroySurface(d, b->pbuffer);
    }
    if (b->texture)
        G.DeleteTextures(1, &b->texture);
    if (b->surface)
        CFRelease(b->surface);
    memset(b, 0, sizeof(*b));
}

static int xs_buf_create(xcb_connection_t *c, EGLDisplay d, struct xs_win *w,
                         struct xs_buf *b)
{
    EGLint pb_attribs[] = {
        EGL_WIDTH, w->width, EGL_HEIGHT, w->height,
        EGL_IOSURFACE_PLANE_ANGLE, 0,
        EGL_TEXTURE_TARGET, EGL_TEXTURE_2D,
        EGL_TEXTURE_INTERNAL_FORMAT_ANGLE, GL_BGRA_EXT,
        EGL_TEXTURE_FORMAT, EGL_TEXTURE_RGBA,
        EGL_TEXTURE_TYPE_ANGLE, GL_UNSIGNED_BYTE,
        EGL_NONE
    };
    GLint old_tex = 0, old_active = 0, old_fb = 0;
    int ok = 0;

    memset(b, 0, sizeof(*b));
    b->surface = xs_surface_create(w->width, w->height);
    if (!b->surface)
        return 0;
    b->pbuffer = E.CreatePbufferFromClientBuffer(d, EGL_IOSURFACE_ANGLE,
                                                 (EGLClientBuffer) b->surface,
                                                 s_config, pb_attribs);
    if (b->pbuffer == EGL_NO_SURFACE) {
        fprintf(stderr, "LIBGL: IOSurface pbuffer failed 0x%x\n", E.GetError());
        b->pbuffer = NULL;
        return 0;
    }

    G.GetIntegerv(GL_ACTIVE_TEXTURE, &old_active);
    G.ActiveTexture(GL_TEXTURE0);
    G.GetIntegerv(GL_TEXTURE_BINDING_2D, &old_tex);
    G.GetIntegerv(GL_FRAMEBUFFER_BINDING, &old_fb);
    G.GenTextures(1, &b->texture);
    G.BindTexture(GL_TEXTURE_2D, b->texture);
    G.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    G.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    if (E.BindTexImage(d, b->pbuffer, EGL_BACK_BUFFER)) {
        G.GenFramebuffers(1, &b->fbo);
        G.BindFramebuffer(GL_FRAMEBUFFER, b->fbo);
        G.FramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                               b->texture, 0);
        ok = G.CheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
        if (!ok)
            fprintf(stderr, "LIBGL: IOSurface framebuffer incomplete\n");
    } else {
        fprintf(stderr, "LIBGL: eglBindTexImage on the IOSurface failed 0x%x\n",
                E.GetError());
    }
    G.BindFramebuffer(GL_FRAMEBUFFER, old_fb);
    G.BindTexture(GL_TEXTURE_2D, old_tex);
    G.ActiveTexture(old_active);
    if (!ok)
        return 0;

    /* The server takes its own right from our task while it handles the
     * request; the checked round trip tells us it is done with ours. */
    mach_port_t port = IOSurfaceCreateMachPort(b->surface);
    if (port == MACH_PORT_NULL)
        return 0;
    b->pixmap = xcb_generate_id(c);
    xXiosIOSurfacePixmapFromIOSurfaceReq req = {
        .pixmap = b->pixmap, .drawable = (uint32_t) w->win,
        .machPortName = port, .width = w->width, .height = w->height,
        .depth = w->depth,
    };
    ok = xs_send_void(c, X_XiosIOSurfacePixmapFromIOSurface, &req, sizeof(req), 1);
    mach_port_deallocate(mach_task_self(), port);
    if (!ok)
        b->pixmap = 0;
    return ok;
}

/* ---- windows ------------------------------------------------------------- */

static struct xs_win *xs_win_find(Display *dpy, Window win)
{
    for (struct xs_win *w = s_wins; w; w = w->next)
        if (w->dpy == dpy && w->win == win)
            return w;
    return NULL;
}

/* Delete the queued textures and FBOs of context cur, which is current. */
static void xs_flush_dead(EGLContext cur)
{
    struct xs_dead **pp = &s_dead, *dd;
    while ((dd = *pp)) {
        if (dd->ctx != cur) {
            pp = &dd->next;
            continue;
        }
        *pp = dd->next;
        for (int i = 0; i < dd->n; i++) {
            if (dd->fbo[i])
                G.DeleteFramebuffers(1, &dd->fbo[i]);
            if (dd->texture[i])
                G.DeleteTextures(1, &dd->texture[i]);
        }
        free(dd);
    }
}

/* Free a window's buffers. The pixmaps go with the connection, the pbuffers
 * belong to the EGL display and go now. The textures and FBOs belong to w->ctx:
 * deleted now when it is current (cur), else queued for the next swap with it
 * current. A pbuffer still bound to a texture is freed by EGL when the texture
 * releases it. Called with s_lock held. */
static void xs_win_release_buffers(xcb_connection_t *c, struct xs_win *w, EGLContext cur)
{
    int now = w->ctx != EGL_NO_CONTEXT && w->ctx == cur;
    struct xs_dead *dd = NULL;
    for (int i = 0; i < XS_NBUF; i++) {
        struct xs_buf *b = &w->buf[i];
        if (b->idle_cookie_pending)
            xcb_discard_reply(c, b->idle_seq);
        if (now) {
            xs_buf_free(c, w->edpy, b);
            continue;
        }
        if (b->pixmap)
            xcb_free_pixmap(c, b->pixmap);
        if (b->pbuffer)
            E.DestroySurface(w->edpy, b->pbuffer);
        if ((b->texture || b->fbo) && w->ctx != EGL_NO_CONTEXT) {
            if (!dd)
                dd = calloc(1, sizeof(*dd));
            if (dd) {
                dd->texture[dd->n] = b->texture;
                dd->fbo[dd->n] = b->fbo;
                dd->n++;
            }
        }
        if (b->surface)
            CFRelease(b->surface);
        memset(b, 0, sizeof(*b));
    }
    if (dd) {
        dd->ctx = w->ctx;
        dd->next = s_dead;
        s_dead = dd;
    }
    w->width = w->height = 0;
    w->ctx = EGL_NO_CONTEXT;
}

static void xs_handle_event(struct xs_win *w, xcb_connection_t *c,
                            xcb_generic_event_t *ev)
{
    xcb_present_generic_event_t *ge = (void *) ev;
    if (ge->evtype == XCB_PRESENT_EVENT_IDLE_NOTIFY) {
        xcb_present_idle_notify_event_t *ie = (void *) ev;
        for (int i = 0; i < XS_NBUF; i++) {
            struct xs_buf *b = &w->buf[i];
            if (b->pixmap && b->pixmap == ie->pixmap && b->busy) {
                b->busy = 0;
                b->idle_seq = xs_send_get_idle(c, b->pixmap);
                b->idle_cookie_pending = 1;
            }
        }
    } else if (ge->evtype == XCB_PRESENT_EVENT_COMPLETE_NOTIFY) {
        xcb_present_complete_notify_event_t *ce = (void *) ev;
        if (ce->kind == XCB_PRESENT_COMPLETE_KIND_PIXMAP &&
            (int32_t) (ce->serial - w->completed) > 0)
            w->completed = ce->serial;
    }
}

/* Handle the window's queued Present events; with block, wait for one first.
 * Returns 0, or -1 when the X connection is broken: no event will ever come,
 * and xcb_wait_for_special_event returns at once, so a caller that waits must
 * give up instead of calling again. */
static int xs_pump(struct xs_win *w, xcb_connection_t *c, int block)
{
    xcb_generic_event_t *ev;
    while ((ev = block ? xcb_wait_for_special_event(c, w->special)
                       : xcb_poll_for_special_event(c, w->special))) {
        xs_handle_event(w, c, ev);
        free(ev);
        block = 0;
    }
    return xcb_connection_has_error(c) ? -1 : 0;
}

static struct xs_win *xs_win_get(Display *dpy, xcb_connection_t *c, Window win)
{
    pthread_mutex_lock(&s_lock);
    struct xs_win *w = xs_win_find(dpy, win);
    if (!w && (w = calloc(1, sizeof(*w)))) {
        w->dpy = dpy;
        w->win = win;
        w->eid = xcb_generate_id(c);
        w->special = xcb_register_for_special_xge(c, &xcb_present_id, w->eid, NULL);
        xcb_present_select_input(c, w->eid, win,
                                 XCB_PRESENT_EVENT_MASK_COMPLETE_NOTIFY |
                                 XCB_PRESENT_EVENT_MASK_IDLE_NOTIFY);
        w->next = s_wins;
        s_wins = w;
    }
    pthread_mutex_unlock(&s_lock);
    return w;
}

static void xs_win_destroy(struct xs_win *w, EGLContext cur)
{
    xcb_connection_t *c = XGetXCBConnection(w->dpy);
    xs_win_release_buffers(c, w, cur);
    if (w->special)
        xcb_unregister_for_special_event(c, w->special);
    free(w);
}

void xios_iosurface_forget(Display *dpy, Window win)
{
    if (!E.GetCurrentContext)
        return;                     /* never presented */
    pthread_mutex_lock(&s_lock);
    struct xs_win **pp = &s_wins, *w;
    while ((w = *pp) && !(w->dpy == dpy && w->win == win))
        pp = &w->next;
    if (w) {
        *pp = w->next;
        xs_win_destroy(w, E.GetCurrentContext());
    }
    pthread_mutex_unlock(&s_lock);
}

void xios_iosurface_context_gone(EGLContext ctx)
{
    if (!E.GetCurrentContext || ctx == EGL_NO_CONTEXT)
        return;
    EGLContext cur = E.GetCurrentContext();
    pthread_mutex_lock(&s_lock);
    struct xs_win **pp = &s_wins, *w;
    while ((w = *pp)) {
        if (w->ctx == ctx) {
            *pp = w->next;
            xs_win_destroy(w, cur);
        } else {
            pp = &w->next;
        }
    }
    /* Delete what is queued for ctx if it is current; otherwise its
     * destruction deletes them. Either way the names must not outlive it: a
     * later context may get the same handle. */
    if (cur == ctx) {
        xs_flush_dead(ctx);
    } else {
        struct xs_dead **dp = &s_dead, *dd;
        while ((dd = *dp)) {
            if (dd->ctx == ctx) {
                *dp = dd->next;
                free(dd);
            } else {
                dp = &dd->next;
            }
        }
    }
    pthread_mutex_unlock(&s_lock);
}

/* ---- the swap ------------------------------------------------------------ */

int xios_iosurface_enabled(void)
{
    if (s_state == 0) {
        const char *e = getenv("LIBGL_XIOS");
        if (e && strcmp(e, "0") == 0)
            s_state = -1;
        e = getenv("LIBGL_XIOS_DEBUG");
        s_debug = e && *e && strcmp(e, "0") != 0;
        e = getenv("vblank_mode");
        s_no_vsync = e && strcmp(e, "0") == 0;
    }
    return s_state >= 0;
}

static int xs_init(Display *dpy, EGLDisplay d)
{
    static const EGLint cfg[] = {
        EGL_SURFACE_TYPE, EGL_PBUFFER_BIT,
        EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
        EGL_BIND_TO_TEXTURE_RGBA, EGL_TRUE,
        EGL_NONE
    };
    EGLint n = 0;

    if (!xs_load()) {
        xs_disable("ANGLE entry points missing");
        return 0;
    }
    const char *exts = E.QueryString(d, EGL_EXTENSIONS);
    if (!exts || !strstr(exts, "EGL_ANGLE_iosurface_client_buffer")) {
        xs_disable("no EGL_ANGLE_iosurface_client_buffer");
        return 0;
    }
    if (!E.ChooseConfig(d, cfg, &s_config, 1, &n) || n < 1) {
        xs_disable("no bind-to-texture pbuffer config");
        return 0;
    }
    if (!xs_query(XGetXCBConnection(dpy)))
        return 0;
    s_state = 1;
    fprintf(stderr, "LIBGL: presenting through XIOS-IOSURFACE and Present\n");
    return 1;
}

int xios_iosurface_present(Display *dpy, Window win, EGLDisplay d,
                           int width, int height, int depth, int swap_interval)
{
    if (!xios_iosurface_enabled() || !dpy || !win || width <= 0 || height <= 0)
        return 0;
    if (s_state == 0 && !xs_init(dpy, d))
        return 0;

    xcb_connection_t *c = XGetXCBConnection(dpy);
    /* A broken connection: fail the swap; the caller's next Xlib call runs the
     * program's IO error handler. */
    if (xcb_connection_has_error(c))
        return 0;
    EGLContext cur = E.GetCurrentContext();
    pthread_mutex_lock(&s_lock);
    xs_flush_dead(cur);
    pthread_mutex_unlock(&s_lock);

    struct xs_win *w = xs_win_get(dpy, c, win);
    if (!w)
        return 0;
    int pdepth = (depth == 32) ? 32 : 24;

    if (xs_pump(w, c, 0) < 0)
        return 0;

    if (w->width != width || w->height != height || w->depth != pdepth ||
        w->ctx != cur) {
        pthread_mutex_lock(&s_lock);
        xs_win_release_buffers(c, w, cur);
        pthread_mutex_unlock(&s_lock);
        w->width = width;
        w->height = height;
        w->depth = pdepth;
        w->edpy = d;
        w->ctx = cur;
        for (int i = 0; i < XS_NBUF; i++) {
            if (!xs_buf_create(c, d, w, &w->buf[i])) {
                pthread_mutex_lock(&s_lock);
                xs_win_release_buffers(c, w, cur);
                pthread_mutex_unlock(&s_lock);
                xs_disable("could not make IOSurface pixmaps");
                return 0;
            }
        }
    }

    double t0 = s_debug ? xs_now_ms() : 0, t1 = 0, t2 = 0;

    /* Throttle: at most XS_MAX_QUEUED frames the server hasn't completed. */
    while ((int32_t) (w->serial - w->completed) >= XS_MAX_QUEUED)
        if (xs_pump(w, c, 1) < 0)
            return 0;
    if (s_debug)
        t1 = xs_now_ms();

    struct xs_buf *b = NULL;
    for (;;) {
        for (int i = 0; i < XS_NBUF && !b; i++)
            if (!w->buf[i].busy)
                b = &w->buf[i];
        if (b)
            break;
        if (xs_pump(w, c, 1) < 0)
            return 0;
    }
    if (s_debug)
        t2 = xs_now_ms();

    /* The server may still read this IOSurface on its GPU: wait there for it. */
    if (b->idle_cookie_pending) {
        xcb_generic_error_t *err = NULL;
        xXiosIOSurfaceGetIdleFenceReply *rep = xcb_wait_for_reply(c, b->idle_seq, &err);
        b->idle_cookie_pending = 0;
        free(err);
        if (rep) {
            uint64_t value = ((uint64_t) rep->valueHi << 32) | rep->valueLo;
            if (value) {
                if (!s_server_event ||
                    memcmp(s_server_token, rep->token, sizeof(s_server_token)) != 0) {
                    if (s_server_event)
                        xios_metal_sync_release_event(s_server_event);
                    s_server_event = xios_metal_sync_import_event(rep->token,
                                                                  sizeof(rep->token));
                    memcpy(s_server_token, rep->token, sizeof(s_server_token));
                }
                if (!s_server_event || !xios_metal_sync_wait(d, s_server_event, value))
                    fprintf(stderr, "LIBGL: GPU wait on the X server's idle fence failed\n");
            }
            free(rep);
        }
    }

    /* Blit the window's PBuffer (framebuffer 0) into the IOSurface, flipped. */
    GLint old_draw = 0, old_read = 0;
    GLboolean scissor = G.IsEnabled(GL_SCISSOR_TEST);
    G.GetIntegerv(XS_GL_DRAW_FRAMEBUFFER_BINDING, &old_draw);
    G.GetIntegerv(XS_GL_READ_FRAMEBUFFER_BINDING, &old_read);
    if (scissor)
        G.Disable(GL_SCISSOR_TEST);
    G.BindFramebuffer(XS_GL_READ_FRAMEBUFFER, 0);
    G.BindFramebuffer(XS_GL_DRAW_FRAMEBUFFER, b->fbo);
    G.BlitFramebuffer(0, 0, width, height, 0, height, width, 0,
                      GL_COLOR_BUFFER_BIT, GL_NEAREST);
    if (w->depth != 32) {
        /* A depth-24 window has no alpha, but the IOSurface is BGRA and a
         * compositor may blend with it (KWin did: glxgears, which clears with
         * alpha 0, showed the desktop through). Make it opaque. */
        GLboolean mask[4];
        GLfloat clear[4];
        G.GetBooleanv(GL_COLOR_WRITEMASK, mask);
        G.GetFloatv(GL_COLOR_CLEAR_VALUE, clear);
        G.ColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_TRUE);
        G.ClearColor(0, 0, 0, 1);
        G.Clear(GL_COLOR_BUFFER_BIT);
        G.ColorMask(mask[0], mask[1], mask[2], mask[3]);
        G.ClearColor(clear[0], clear[1], clear[2], clear[3]);
    }
    G.BindFramebuffer(XS_GL_READ_FRAMEBUFFER, old_read);
    G.BindFramebuffer(XS_GL_DRAW_FRAMEBUFFER, old_draw);
    if (scissor)
        G.Enable(GL_SCISSOR_TEST);

    /* Our GPU signals when the blit is done; the server waits for that. */
    const void *token = NULL;
    size_t token_size = 0;
    uint64_t value = 0;
    if (!xios_metal_sync_signal(d, &token, &token_size, &value) ||
        token_size != XIOS_IOSURFACE_TOKEN_SIZE) {
        xs_disable("no brokered Metal fence");
        return 0;
    }
    xXiosIOSurfaceSetAcquireFenceReq fence = {
        .pixmap = b->pixmap,
        .valueLo = (uint32_t) (value & 0xffffffffu),
        .valueHi = (uint32_t) (value >> 32),
    };
    memcpy(fence.token, token, XIOS_IOSURFACE_TOKEN_SIZE);
    xs_send_void(c, X_XiosIOSurfaceSetAcquireFence, &fence, sizeof(fence), 0);

    w->serial++;
    xcb_present_pixmap(c, win, b->pixmap, w->serial, 0, 0, 0, 0, 0, 0, 0,
                       (swap_interval == 0 || s_no_vsync) ? XCB_PRESENT_OPTION_ASYNC
                                          : XCB_PRESENT_OPTION_NONE,
                       0, 0, 0, 0, NULL);
    b->busy = 1;
    xcb_flush(c);
    if (s_debug)
        fprintf(stderr, "LIBGL: xios swap %u: complete-wait %.1f ms, idle-wait %.1f ms, "
                "rest %.1f ms (completed %u)\n", w->serial, t1 - t0, t2 - t1,
                xs_now_ms() - t2, w->completed);
    return 1;
}
