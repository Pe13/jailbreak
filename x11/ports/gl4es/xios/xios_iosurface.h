/*
 * gl4es on Xios: present GLX window frames through Xwayland's XIOS-IOSURFACE
 * extension (x11/apps/shared/XiosIOSurfaceProto.h) and Present, instead of
 * LIBGL_FB=3's glReadPixels + XPutImage. The frame stays on the GPU: it is
 * blitted from the window's PBuffer into one of three IOSurfaces, which
 * Xwayland copies on its GPU or flips to the compositor.
 *
 * On by default when the server offers the extension; LIBGL_XIOS=0 turns it
 * off. Any failure turns it off for the process and the PBuffer path takes over.
 * vblank_mode=0 (as with Mesa) presents asynchronously; LIBGL_XIOS_DEBUG=1 logs
 * how long each swap waited for Present's Complete and Idle events.
 */
#ifndef GL4ES_XIOS_IOSURFACE_H
#define GL4ES_XIOS_IOSURFACE_H

#include <X11/Xlib.h>
#include <EGL/egl.h>

/* Whether the IOSurface path may be used (the swap skips its glFinish then). */
int xios_iosurface_enabled(void);

/* Present the current PBuffer (width x height, the window's size) to window
 * win. Returns 1 when presented, 0 when the caller must use the PBuffer copy. */
int xios_iosurface_present(Display *dpy, Window win, EGLDisplay egl_display,
                           int width, int height, int depth, int swap_interval);

/* The window or its GLX drawable is going away. */
void xios_iosurface_forget(Display *dpy, Window win);

#endif
