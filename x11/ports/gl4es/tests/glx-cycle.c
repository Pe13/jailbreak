/* glx-cycle: device test for gl4es's XIOS-IOSURFACE presenter (port review O7, question 41).
 *
 *   glx-cycle leak N [W H]   create, draw 3 frames in, and destroy a GLX window and context N
 *                            times in one process; print the phys footprint (proc_pid_rusage
 *                            ri_phys_footprint) after 2 warm-up cycles and after the N cycles.
 *   glx-cycle queue N        the same with two windows per cycle; window A is destroyed with
 *                            glXDestroyWindow while B's context is current, so A's GL objects
 *                            are queued for A's context (deleted when it is destroyed).
 *   glx-cycle spin S         draw frames in one GLX window; after S seconds a second thread
 *                            shuts the X socket down. Prints when the cut happens and when Xlib's
 *                            IO error handler runs (it exits 3). Measure the CPU afterwards with
 *                            probes-ios-platform/proc-rusage.c.
 *
 * Run through the gl4es wrapper (`gl4es ./glx-cycle ...`) with DISPLAY set, as mobile.
 * Build (sysroot = Procursus build_base/iphoneos-arm64-rootless/1900):
 *   aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0 -O2 \
 *     -I<sysroot>/var/jb/usr/include glx-cycle.c -L<sysroot>/var/jb/usr/lib -lGL -lX11 \
 *     -Wl,-rpath,/var/jb/usr/lib -o glx-cycle
 *   ldid -S<x11>/linux-build/build_info/iosc-gpu-client-ent.xml glx-cycle
 */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <GL/gl.h>
#include <GL/glx.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

int proc_pid_rusage(int pid, int flavor, void *buffer);

static double now_s(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static double footprint_mb(void)
{
    struct rusage_info_v2 ri;
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V2, &ri) != 0)
        return -1;
    return ri.ri_phys_footprint / (1024.0 * 1024.0);
}

static Display *dpy;
static XVisualInfo *vi;
static double t0;

static Window make_window(int w, int h)
{
    XSetWindowAttributes a = { 0 };
    a.colormap = XCreateColormap(dpy, RootWindow(dpy, vi->screen), vi->visual, AllocNone);
    a.event_mask = StructureNotifyMask | ExposureMask;
    Window win = XCreateWindow(dpy, RootWindow(dpy, vi->screen), 0, 0, w, h, 0, vi->depth,
                               InputOutput, vi->visual, CWColormap | CWEventMask, &a);
    XStoreName(dpy, win, "glx-cycle");
    XMapWindow(dpy, win);
    XSync(dpy, False);
    return win;
}

static void frame(int i)
{
    glClearColor((i & 1) ? 1.0f : 0.2f, 0.4f, (i & 2) ? 0.8f : 0.1f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
}

static int io_error(Display *d)
{
    (void) d;
    printf("t=%.2f Xlib IO error handler: the X connection is gone, exiting\n", now_s() - t0);
    fflush(stdout);
    exit(3);
}

static double cut_after;
static void *cutter(void *arg)
{
    (void) arg;
    usleep((useconds_t) (cut_after * 1e6));
    printf("t=%.2f shutting the X socket down (pid %d)\n", now_s() - t0, getpid());
    fflush(stdout);
    shutdown(ConnectionNumber(dpy), SHUT_RDWR);
    return NULL;
}

int main(int argc, char **argv)
{
    static int attrs[] = { GLX_RGBA, GLX_DOUBLEBUFFER, GLX_RED_SIZE, 8, GLX_GREEN_SIZE, 8,
                           GLX_BLUE_SIZE, 8, GLX_DEPTH_SIZE, 16, None };
    if (argc < 3) {
        fprintf(stderr, "usage: %s leak N [W H] | spin SECONDS\n", argv[0]);
        return 2;
    }
    setvbuf(stdout, NULL, _IOLBF, 0);
    t0 = now_s();
    dpy = XOpenDisplay(NULL);
    if (!dpy) {
        fprintf(stderr, "no X display\n");
        return 1;
    }
    XSetIOErrorHandler(io_error);
    vi = glXChooseVisual(dpy, DefaultScreen(dpy), attrs);
    if (!vi) {
        fprintf(stderr, "no GLX visual\n");
        return 1;
    }

    if (strcmp(argv[1], "leak") == 0) {
        int n = atoi(argv[2]);
        int w = argc > 4 ? atoi(argv[3]) : 512, h = argc > 4 ? atoi(argv[4]) : 512;
        double before = 0;
        for (int i = 0; i < n + 2; i++) {
            if (i == 2) {
                before = footprint_mb();
                printf("footprint after 2 warm-up cycles: %.1f MB\n", before);
            }
            Window win = make_window(w, h);
            GLXContext ctx = glXCreateContext(dpy, vi, NULL, True);
            if (!ctx || !glXMakeCurrent(dpy, win, ctx)) {
                fprintf(stderr, "cycle %d: no context\n", i);
                return 1;
            }
            for (int f = 0; f < 3; f++) {
                frame(f);
                glXSwapBuffers(dpy, win);
            }
            glXMakeCurrent(dpy, None, NULL);
            glXDestroyContext(dpy, ctx);
            XDestroyWindow(dpy, win);
            XSync(dpy, False);
            if (i >= 2 && (i - 1) % 10 == 0)
                printf("  after %d cycles: %.1f MB\n", i - 1, footprint_mb());
        }
        double after = footprint_mb();
        printf("footprint after %d more cycles (%dx%d): %.1f MB, +%.1f MB, %.2f MB per cycle\n",
               n, w, h, after, after - before, (after - before) / n);
        XCloseDisplay(dpy);
        return 0;
    }

    if (strcmp(argv[1], "queue") == 0) {
        int n = atoi(argv[2]);
        double before = 0;
        for (int i = 0; i < n + 2; i++) {
            if (i == 2) {
                before = footprint_mb();
                printf("footprint after 2 warm-up cycles: %.1f MB\n", before);
            }
            Window a = make_window(512, 512), b = make_window(512, 512);
            GLXContext ca = glXCreateContext(dpy, vi, NULL, True);
            GLXContext cb = glXCreateContext(dpy, vi, NULL, True);
            if (!ca || !cb || !glXMakeCurrent(dpy, a, ca)) {
                fprintf(stderr, "cycle %d: no context\n", i);
                return 1;
            }
            for (int f = 0; f < 3; f++) {
                frame(f);
                glXSwapBuffers(dpy, a);
            }
            glXMakeCurrent(dpy, b, cb);
            for (int f = 0; f < 3; f++) {
                frame(f);
                glXSwapBuffers(dpy, b);
            }
            glXDestroyWindow(dpy, a);
            XDestroyWindow(dpy, a);
            for (int f = 0; f < 3; f++) {
                frame(f);
                glXSwapBuffers(dpy, b);
            }
            glXMakeCurrent(dpy, None, NULL);
            glXDestroyContext(dpy, ca);
            glXDestroyContext(dpy, cb);
            XDestroyWindow(dpy, b);
            XSync(dpy, False);
            if (i >= 2 && (i - 1) % 10 == 0)
                printf("  after %d cycles: %.1f MB\n", i - 1, footprint_mb());
        }
        double after = footprint_mb();
        printf("footprint after %d more two-window cycles: %.1f MB, +%.1f MB, %.2f MB per cycle\n",
               n, after, after - before, (after - before) / n);
        XCloseDisplay(dpy);
        return 0;
    }

    if (strcmp(argv[1], "spin") == 0) {
        cut_after = atof(argv[2]);
        Window win = make_window(512, 512);
        GLXContext ctx = glXCreateContext(dpy, vi, NULL, True);
        if (!ctx || !glXMakeCurrent(dpy, win, ctx)) {
            fprintf(stderr, "no context\n");
            return 1;
        }
        pthread_t th;
        pthread_create(&th, NULL, cutter, NULL);
        unsigned long frames = 0;
        double last = now_s();
        for (;;) {
            while (XPending(dpy)) {
                XEvent ev;
                XNextEvent(dpy, &ev);
            }
            frame((int) frames);
            glXSwapBuffers(dpy, win);
            frames++;
            if (now_s() - last >= 1.0) {
                printf("t=%.2f %lu frames\n", now_s() - t0, frames);
                last = now_s();
            }
        }
    }
    fprintf(stderr, "unknown mode %s\n", argv[1]);
    return 2;
}
