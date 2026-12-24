/* A turning triangle through libxios-metal: xios-metal-smoke wayland|x11 [seconds] [interval].
 * Resizes halfway, prints the frame rate. Red is up, so a flipped image shows. */
#import "xios_metal_layer.h"
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <wayland-client.h>
#include <xcb/xcb.h>
#include "xdg-shell-client-protocol.h"

static struct wl_compositor *comp; static struct xdg_wm_base *wm; static int configured;
static void ping(void *d, struct xdg_wm_base *b, uint32_t s) { xdg_wm_base_pong(b, s); }
static const struct xdg_wm_base_listener wml = { ping };
static void glob(void *d, struct wl_registry *r, uint32_t n, const char *i, uint32_t v) {
    if (!strcmp(i, "wl_compositor")) comp = wl_registry_bind(r, n, &wl_compositor_interface, 4);
    if (!strcmp(i, "xdg_wm_base")) { wm = wl_registry_bind(r, n, &xdg_wm_base_interface, 1); xdg_wm_base_add_listener(wm, &wml, 0); } }
static void globr(void *d, struct wl_registry *r, uint32_t n) { }
static const struct wl_registry_listener rl = { glob, globr };
static void conf(void *d, struct xdg_surface *s, uint32_t n) { xdg_surface_ack_configure(s, n); configured = 1; }
static const struct xdg_surface_listener xsl = { conf };
static void tconf(void *d, struct xdg_toplevel *t, int32_t w, int32_t h, struct wl_array *a) { }
static void tclose(void *d, struct xdg_toplevel *t) { }
static const struct xdg_toplevel_listener tl = { tconf, tclose };
static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }

int main(int argc, char **argv) { @autoreleasepool {
    const bool x11 = argc > 1 && !strcmp(argv[1], "x11"); const double secs = argc > 2 ? atof(argv[2]) : 5; const int interval = argc > 3 ? atoi(argv[3]) : 1;
    CAMetalLayer *layer; void *raw; struct wl_display *dpy = NULL; xcb_connection_t *c = NULL; xcb_window_t win = 0;
    if (x11) {
        c = xcb_connect(NULL, NULL); if (xcb_connection_has_error(c)) return puts("no X server"), 1;
        xcb_screen_t *s = xcb_setup_roots_iterator(xcb_get_setup(c)).data; win = xcb_generate_id(c);
        xcb_create_window(c, s->root_depth, win, s->root, 100, 100, 800, 600, 0, XCB_WINDOW_CLASS_INPUT_OUTPUT, s->root_visual, 0, NULL);
        xcb_change_property(c, XCB_PROP_MODE_REPLACE, win, XCB_ATOM_WM_NAME, XCB_ATOM_STRING, 8, 16, "xios-metal-smoke");
        xcb_map_window(c, win); xcb_flush(c); raw = xios_metal_layer_create_x11(c, win, s->root_depth);
    } else {
        dpy = wl_display_connect(NULL); if (!dpy) return puts("no Wayland display"), 1;
        struct wl_registry *r = wl_display_get_registry(dpy); wl_registry_add_listener(r, &rl, 0); wl_display_roundtrip(dpy);
        struct wl_surface *s = wl_compositor_create_surface(comp); struct xdg_surface *xs = xdg_wm_base_get_xdg_surface(wm, s); xdg_surface_add_listener(xs, &xsl, 0);
        struct xdg_toplevel *t = xdg_surface_get_toplevel(xs); xdg_toplevel_add_listener(t, &tl, 0); xdg_toplevel_set_title(t, "xios-metal-smoke"); wl_surface_commit(s);
        while (!configured) if (wl_display_dispatch(dpy) < 0) return 1;
        raw = xios_metal_layer_create_wayland(dpy, s);
    }
    if (!raw) return puts("no layer"), 1;
    layer = (__bridge CAMetalLayer *)raw; id<MTLDevice> dev = MTLCreateSystemDefaultDevice(); layer.device = dev; layer.drawableSize = CGSizeMake(800, 600);
    xios_metal_layer_set_interval(raw, interval);
    id<MTLCommandQueue> q = [dev newCommandQueue]; NSError *e = nil;
    id<MTLLibrary> l = [dev newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal; struct V{float4 p [[position]];float3 c;};\n"
        "vertex V v(uint i [[vertex_id]], constant float &a [[buffer(0)]]){float t=1.5708+a+i*2.0944;V o;o.p=float4(.8*cos(t),.8*sin(t),0,1);o.c=float3(i==0,i==1,i==2);return o;}\n"
        "fragment float4 f(V i [[stage_in]]){return float4(i.c,1);}" options:nil error:&e];
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new]; d.vertexFunction = [l newFunctionWithName:@"v"]; d.fragmentFunction = [l newFunctionWithName:@"f"]; d.colorAttachments[0].pixelFormat = layer.pixelFormat;
    id<MTLRenderPipelineState> p = [dev newRenderPipelineStateWithDescriptor:d error:&e];
    int n = 0, nils = 0; __block int handled = 0, failed = 0; const double t0 = now(); bool resized = false;
    while (now() - t0 < secs) { @autoreleasepool {
        if (!resized && now() - t0 > secs / 2) { resized = true; layer.drawableSize = CGSizeMake(1000, 700); if (x11) { uint32_t v[2] = { 1000, 700 }; xcb_configure_window(c, win, XCB_CONFIG_WINDOW_WIDTH | XCB_CONFIG_WINDOW_HEIGHT, v); xcb_flush(c); } }
        if (dpy) { wl_display_dispatch_pending(dpy); }
        id<CAMetalDrawable> dr = [layer nextDrawable]; if (!dr) { if (++nils > 100) return puts("nextDrawable keeps returning nil"), 1; usleep(1000); continue; }
        [dr addPresentedHandler:^(id<MTLDrawable> x) { handled++; }];
        id<MTLCommandBuffer> cb = [q commandBuffer]; MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor new]; rp.colorAttachments[0].texture = dr.texture; rp.colorAttachments[0].loadAction = MTLLoadActionClear; rp.colorAttachments[0].clearColor = MTLClearColorMake(.1, .1, .2, 0); rp.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> en = [cb renderCommandEncoderWithDescriptor:rp]; float a = .2 * sin(now()); [en setRenderPipelineState:p]; [en setVertexBytes:&a length:4 atIndex:0]; [en drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; [en endEncoding];
        [(id<XiosMetalPresenting>)dr xiosPresentWithCommandBuffer:cb]; [cb addCompletedHandler:^(id<MTLCommandBuffer> b) { if (b.error) failed++; }]; [cb commit]; n++; } }
    const double dt = now() - t0; usleep(100000);
    printf("%s interval %d: %d frames, %.1f fps, handlers %d, GPU errors %d, nil drawables %d\n", x11 ? "x11" : "wayland", interval, n, n / dt, handled, failed, nils);
    layer = nil; xios_metal_layer_destroy(raw); if (c) xcb_disconnect(c); if (dpy) wl_display_disconnect(dpy); return failed != 0; } }
