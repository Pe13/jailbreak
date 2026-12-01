/*
 * Forced into xios_metal_sync.m and XiosMetalEventBroker.m when they are built
 * into gl4es: their EGL and glFlush calls go to ANGLE through gl4es's loader
 * (xios_iosurface.c) instead of binding to gl4es's own exports of those names
 * (or to Mesa's libEGL, which an @rpath link could find first).
 */
#ifndef GL4ES_XIOS_EGL_SHIM_H
#define GL4ES_XIOS_EGL_SHIM_H
#define eglQueryString     xios_shim_eglQueryString
#define eglGetProcAddress  xios_shim_eglGetProcAddress
#define eglCreateSync      xios_shim_eglCreateSync
#define eglDestroySync     xios_shim_eglDestroySync
#define eglWaitSync        xios_shim_eglWaitSync
#define eglGetError        xios_shim_eglGetError
#define glFlush            xios_shim_glFlush
#endif
