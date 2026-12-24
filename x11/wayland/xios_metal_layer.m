/* See xios_metal_layer.h. The swapchain rules (sizes, releases, budgets) are those of the EGL shim
 * (iosc_egl_shim.c) and of gl4es's X11 path (xios_iosurface.c), without EGL. ARC. MIT. */
#import "xios_metal_layer.h"
#import "XiosMetalEventBroker.h"
#import "XiosIOSurfaceProto.h"
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <IOSurface/IOSurfaceRef.h>

#include <mach/mach.h>
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wayland-client.h>
#include <xcb/present.h>
#include <xcb/xcb.h>
#include <xcb/xcbext.h>
#include "iosc-iosurface-client-protocol.h"

#define NBUF 3
#define MAX_QUEUED 2                    /* X11: frames the server has not completed */
#define RELEASE_BUDGET_MS 250           /* as the EGL shim: then the oldest buffer is reused */

static int64_t mono_ms(void)
{
    return (int64_t)(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000000);
}

/* ---- the producer's fence: one event per device, published once ------------------------------- */

static pthread_mutex_t s_fence_lock = PTHREAD_MUTEX_INITIALIZER;
static id<MTLSharedEvent> s_event;
static unsigned char s_token[XIOS_GPU_FENCE_TOKEN_SIZE];
static uint64_t s_value;

static bool fence_init(id<MTLDevice> device)
{
    pthread_mutex_lock(&s_fence_lock);
    if (!s_event && device) {
        id<MTLSharedEvent> event = [device newSharedEvent];
        if (event && xios_metal_event_broker_publish([event newSharedEventHandle], s_token))
            s_event = event;
        else
            fprintf(stderr, "xios-metal: the Metal event broker did not take our fence\n");
    }
    bool ok = s_event != nil;
    pthread_mutex_unlock(&s_fence_lock);
    return ok;
}

static uint64_t fence_signal(id<MTLCommandBuffer> commandBuffer)
{
    /* Values must reach the GPU in order, and command buffers of one window do; two windows on two
     * queues may not, which a shared event tolerates: a wait is for "at least". */
    pthread_mutex_lock(&s_fence_lock);
    uint64_t value = ++s_value;
    [commandBuffer encodeSignalEvent:s_event value:value];
    pthread_mutex_unlock(&s_fence_lock);
    return value;
}

/* ---- buffers ---------------------------------------------------------------------------------- */

@class XiosMetalWindow;

@interface XiosMetalBuffer : NSObject {
@public
    __weak XiosMetalWindow *window;
    IOSurfaceRef surface;
    id<MTLTexture> texture;
    struct wl_buffer *wl;
    xcb_pixmap_t pixmap;
    bool busy;                          /* the compositor or server has it */
    bool drawing;                       /* handed out by nextDrawable */
    bool idlePending;                   /* X11: a GetIdleFence reply is on its way */
    unsigned int idleSeq;
    uint64_t age;
}
@end
@implementation XiosMetalBuffer
- (void)dealloc
{
    if (wl) wl_buffer_destroy(wl);
    if (surface) CFRelease(surface);
}
@end

/* One window. Subclassed for the two window systems; all methods run under `lock`. */
@interface XiosMetalWindow : NSObject {
@public
    NSCondition *lock;
    int pending;                                  /* presents whose command buffer is not scheduled yet */
    NSMutableArray<XiosMetalBuffer *> *buffers;
    NSMutableArray<XiosMetalBuffer *> *retired;   /* replaced by a resize, still shown */
    int width, height;
    MTLPixelFormat format;
    int interval;
    uint64_t presents;
    bool dead, opaque;
    id<MTLRenderPipelineState> opaquePipeline;
}
- (bool)attach:(XiosMetalBuffer *)b;
- (void)detach:(XiosMetalBuffer *)b;
- (bool)attached;                                 /* after attaching all buffers of a swapchain */
- (XiosMetalBuffer *)idleBuffer;                  /* waits; nil on error */
- (void)show:(XiosMetalBuffer *)b value:(uint64_t)value;
- (void)close;
@end

static IOSurfaceRef surface_create(int w, int h)
{
    size_t row = IOSurfaceAlignProperty(kIOSurfaceBytesPerRow, (size_t)w * 4);
    size_t size = IOSurfaceAlignProperty(kIOSurfaceAllocSize, row * (size_t)h);
    return IOSurfaceCreate((__bridge CFDictionaryRef)@{
        (id)kIOSurfaceWidth: @(w), (id)kIOSurfaceHeight: @(h), (id)kIOSurfaceBytesPerElement: @4,
        (id)kIOSurfaceBytesPerRow: @(row), (id)kIOSurfaceAllocSize: @(size),
        (id)kIOSurfacePixelFormat: @(0x42475241) /* BGRA */ });
}

@implementation XiosMetalWindow
- (instancetype)init
{
    if ((self = [super init])) {
        lock = [NSCondition new];
        buffers = [NSMutableArray new];
        retired = [NSMutableArray new];
        interval = 1;
    }
    return self;
}
- (bool)attach:(XiosMetalBuffer *)b { return false; }
- (void)detach:(XiosMetalBuffer *)b { }
- (bool)attached { return true; }
- (XiosMetalBuffer *)idleBuffer { return nil; }
- (void)show:(XiosMetalBuffer *)b value:(uint64_t)value { }
- (void)close { }

/* Presents go out from Metal's thread; nothing here may wait for the compositor with the lock held
 * while one is missing. */
- (void)settle
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:RELEASE_BUDGET_MS / 1000.0];
    while (pending > 0 && [lock waitUntilDate:end]) { }
}

- (XiosMetalBuffer *)freeBuffer
{
    XiosMetalBuffer *best = nil;
    for (XiosMetalBuffer *b in buffers)
        if (!b->busy && !b->drawing && (!best || b->age < best->age)) best = b;
    return best;
}

/* A whole new swapchain first, then the swap: when that fails the old one stays usable. */
- (bool)resizeTo:(int)w by:(int)h format:(MTLPixelFormat)f device:(id<MTLDevice>)device
          usage:(MTLTextureUsage)usage
{
    if (buffers.count && w == width && h == height && f == format) return true;
    if (f != MTLPixelFormatBGRA8Unorm && f != MTLPixelFormatBGRA8Unorm_sRGB) {
        fprintf(stderr, "xios-metal: pixel format %lu is not supported (BGRA8 only)\n", (unsigned long)f);
        return false;
    }
    const int oldWidth = width, oldHeight = height;
    width = w;
    height = h;
    NSMutableArray<XiosMetalBuffer *> *fresh = [NSMutableArray new];
    for (int i = 0; i < NBUF; i++) {
        XiosMetalBuffer *b = [XiosMetalBuffer new];
        b->window = self;
        if (!(b->surface = surface_create(w, h))) break;
        MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:w height:h
                                                                                mipmapped:NO];
        d.usage = usage;
        d.storageMode = MTLStorageModeShared;
        b->texture = [device newTextureWithDescriptor:d iosurface:b->surface plane:0];
        if (!b->texture || ![self attach:b]) {
            [self detach:b];
            break;
        }
        [fresh addObject:b];
    }
    if (![self attached] || fresh.count != NBUF) {
        for (XiosMetalBuffer *b in fresh) [self detach:b];
        width = oldWidth;
        height = oldHeight;
        fprintf(stderr, "xios-metal: could not make a %dx%d swapchain\n", w, h);
        return false;
    }
    for (XiosMetalBuffer *b in buffers) {
        if (b->busy) [retired addObject:b];
        else [self detach:b];
    }
    [buffers setArray:fresh];
    format = f;
    return true;
}
@end

/* ---- Wayland ---------------------------------------------------------------------------------- */

@interface XiosMetalWaylandWindow : XiosMetalWindow {
@public
    struct wl_display *display;
    struct wl_surface *surface;
    struct wl_event_queue *queue;
    struct iosc_iosurface *factory;
    struct wl_surface *wrapped;             /* the surface, for frame callbacks on our queue */
    struct wl_callback *frame;              /* the last present's; NULL once the compositor sent it */
    NSMutableArray<NSNumber *> *ports;
}
@end

static void registry_global(void *data, struct wl_registry *r, uint32_t name, const char *iface, uint32_t version)
{
    XiosMetalWaylandWindow *w = (__bridge XiosMetalWaylandWindow *)data;
    (void)version;
    if (strcmp(iface, "iosc_iosurface") == 0 && !w->factory)
        w->factory = wl_registry_bind(r, name, &iosc_iosurface_interface, 1);
}
static void registry_remove(void *data, struct wl_registry *r, uint32_t name) { (void)data; (void)r; (void)name; }
static const struct wl_registry_listener registry_listener = { registry_global, registry_remove };

static void buffer_release(void *data, struct wl_buffer *wl)
{
    XiosMetalBuffer *b = (__bridge XiosMetalBuffer *)data;
    XiosMetalWindow *w = b->window;
    (void)wl;
    b->busy = false;
    if ([w->retired containsObject:b]) {
        [w detach:b];
        [w->retired removeObject:b];
    }
}
static const struct wl_buffer_listener buffer_listener = { buffer_release };

static void frame_done(void *data, struct wl_callback *callback, uint32_t time)
{
    XiosMetalWaylandWindow *w = (__bridge XiosMetalWaylandWindow *)data;
    (void)time;
    wl_callback_destroy(callback);
    if (w->frame == callback) w->frame = NULL;
}
static const struct wl_callback_listener frame_listener = { frame_done };

@implementation XiosMetalWaylandWindow
- (bool)open
{
    ports = [NSMutableArray new];
    queue = wl_display_create_queue(display);
    if (!queue) return false;
    struct wl_display *onQueue = wl_proxy_create_wrapper(display);
    wl_proxy_set_queue((struct wl_proxy *)onQueue, queue);
    struct wl_registry *registry = wl_display_get_registry(onQueue);
    wl_proxy_wrapper_destroy(onQueue);
    wl_registry_add_listener(registry, &registry_listener, (__bridge void *)self);
    wl_display_roundtrip_queue(display, queue);
    wl_registry_destroy(registry);
    wrapped = wl_proxy_create_wrapper(surface);
    wl_proxy_set_queue((struct wl_proxy *)wrapped, queue);
    if (!factory) fprintf(stderr, "xios-metal: the compositor has no iosc_iosurface\n");
    return factory != NULL;
}

- (bool)attach:(XiosMetalBuffer *)b
{
    mach_port_t port = IOSurfaceCreateMachPort(b->surface);
    if (port == MACH_PORT_NULL) return false;
    [ports addObject:@(port)];
    b->wl = iosc_iosurface_create_buffer(factory, port, width, height,
                                         IOSC_IOSURFACE_FORMAT_BGRA8888_GL_ORIGIN | IOSC_IOSURFACE_FORMAT_FLAG_TOP_LEFT);
    if (!b->wl) return false;
    wl_buffer_add_listener(b->wl, &buffer_listener, (__bridge void *)b);
    return true;
}

/* The compositor takes its own right from the port while it handles create_buffer: keep ours until
 * then, and not longer, or every surface stays in the kernel. */
- (bool)attached
{
    bool ok = wl_display_roundtrip_queue(display, queue) >= 0;
    for (NSNumber *port in ports) mach_port_deallocate(mach_task_self(), port.unsignedIntValue);
    [ports removeAllObjects];
    return ok;
}

- (void)detach:(XiosMetalBuffer *)b
{
    if (b->wl) wl_buffer_destroy(b->wl);
    b->wl = NULL;
}

/* 1: events were handled, 0: none came in time, -1: the connection is broken. */
- (int)waitFor:(int)ms
{
    if (wl_display_prepare_read_queue(display, queue) != 0)
        return wl_display_dispatch_queue_pending(display, queue) < 0 ? -1 : 1;
    if (wl_display_flush(display) < 0 && errno != EAGAIN) {
        wl_display_cancel_read(display);
        return -1;
    }
    struct pollfd p = { .fd = wl_display_get_fd(display), .events = POLLIN };
    int r;
    do r = poll(&p, 1, ms); while (r < 0 && errno == EINTR);
    if (r <= 0) {
        wl_display_cancel_read(display);
        return r;
    }
    if (wl_display_read_events(display) < 0) return -1;
    return wl_display_dispatch_queue_pending(display, queue) < 0 ? -1 : 1;
}

- (XiosMetalBuffer *)idleBuffer
{
    if (wl_display_dispatch_queue_pending(display, queue) < 0) return nil;
    const int64_t end = mono_ms() + RELEASE_BUDGET_MS;
    XiosMetalBuffer *b;
    /* KWin releases a replaced buffer at once, so buffers alone don't pace a program: wait until
     * the compositor asks for the next frame. */
    while ((frame && interval != 0) || !(b = [self freeBuffer])) {
        const int left = (int)(end - mono_ms());
        if (left <= 0) break;
        if ([self waitFor:left] < 0) return nil;
    }
    if ((b = [self freeBuffer])) return b;
    /* The compositor has stopped showing this window: don't hang the program on it. */
    for (XiosMetalBuffer *o in buffers)
        if (!o->drawing && (!b || o->age < b->age)) b = o;
    return b;
}

- (void)show:(XiosMetalBuffer *)b value:(uint64_t)value
{
    struct wl_array token = { .size = sizeof(s_token), .alloc = sizeof(s_token), .data = s_token };
    iosc_iosurface_set_acquire_fence(factory, b->wl, &token, (uint32_t)value, (uint32_t)(value >> 32));
    wl_surface_attach(surface, b->wl, 0, 0);
    if (wl_proxy_get_version((struct wl_proxy *)surface) >= WL_SURFACE_DAMAGE_BUFFER_SINCE_VERSION)
        wl_surface_damage_buffer(surface, 0, 0, width, height);
    else
        wl_surface_damage(surface, 0, 0, width, height);
    if (interval != 0 && !frame) {
        frame = wl_surface_frame(wrapped);
        wl_callback_add_listener(frame, &frame_listener, (__bridge void *)self);
    }
    wl_surface_commit(surface);
    wl_display_flush(display);
}

- (void)close
{
    for (XiosMetalBuffer *b in buffers) [self detach:b];
    for (XiosMetalBuffer *b in retired) [self detach:b];
    [buffers removeAllObjects];
    [retired removeAllObjects];
    if (frame) wl_callback_destroy(frame);
    frame = NULL;
    if (wrapped) wl_proxy_wrapper_destroy(wrapped);
    wrapped = NULL;
    if (factory) iosc_iosurface_destroy(factory);
    factory = NULL;
    if (queue) wl_event_queue_destroy(queue);
    queue = NULL;
}
@end

/* ---- X11 -------------------------------------------------------------------------------------- */

static xcb_extension_t s_xios = { XIOS_IOSURFACE_NAME, 0 };

@interface XiosMetalX11Window : XiosMetalWindow {
@public
    xcb_connection_t *c;
    xcb_window_t window;
    int depth;
    uint32_t eid, serial, completed;
    xcb_special_event_t *special;
    id<MTLDevice> device;
    id<MTLSharedEvent> serverEvent;
    MTLSharedEventListener *listener;
    unsigned char serverToken[XIOS_IOSURFACE_TOKEN_SIZE];
}
@end

static unsigned int x_send(xcb_connection_t *c, int opcode, void *request, size_t size, int flags, bool isvoid)
{
    struct iovec parts[4] = { { 0 }, { 0 }, { request, size }, { 0 } };
    xcb_protocol_request_t pr = { 1, &s_xios, (uint8_t)opcode, isvoid };
    return xcb_send_request(c, flags, parts + 2, &pr);
}

@implementation XiosMetalX11Window
- (bool)open
{
    const xcb_query_extension_reply_t *ext = xcb_get_extension_data(c, &s_xios);
    const xcb_query_extension_reply_t *present = xcb_get_extension_data(c, &xcb_present_id);
    if (!ext || !ext->present || !present || !present->present) {
        fprintf(stderr, "xios-metal: the X server has no XIOS-IOSURFACE or no Present\n");
        return false;
    }
    xXiosIOSurfaceQueryVersionReq req = { .majorVersion = XIOS_IOSURFACE_MAJOR, .minorVersion = XIOS_IOSURFACE_MINOR };
    xcb_generic_error_t *err = NULL;
    xXiosIOSurfaceQueryVersionReply *rep = xcb_wait_for_reply(
        c, x_send(c, X_XiosIOSurfaceQueryVersion, &req, sizeof(req), XCB_REQUEST_CHECKED, false), &err);
    const bool ok = rep && rep->majorVersion == XIOS_IOSURFACE_MAJOR && (rep->flags & XIOS_IOSURFACE_FLAG_GPU);
    free(rep);
    free(err);
    if (!ok) {
        fprintf(stderr, "xios-metal: the X server can't import IOSurfaces\n");
        return false;
    }
    /* A window without alpha, but a BGRA surface that a compositor may blend with: made opaque. */
    opaque = depth != 32;
    eid = xcb_generate_id(c);
    special = xcb_register_for_special_xge(c, &xcb_present_id, eid, NULL);
    xcb_present_select_input(c, eid, window,
                             XCB_PRESENT_EVENT_MASK_COMPLETE_NOTIFY | XCB_PRESENT_EVENT_MASK_IDLE_NOTIFY);
    return special != NULL;
}

- (bool)attach:(XiosMetalBuffer *)b
{
    mach_port_t port = IOSurfaceCreateMachPort(b->surface);
    if (port == MACH_PORT_NULL) return false;
    b->pixmap = xcb_generate_id(c);
    xXiosIOSurfacePixmapFromIOSurfaceReq req = {
        .pixmap = b->pixmap, .drawable = window, .machPortName = port,
        .width = (uint16_t)width, .height = (uint16_t)height, .depth = depth == 32 ? 32 : 24,
    };
    xcb_void_cookie_t cookie = { x_send(c, X_XiosIOSurfacePixmapFromIOSurface, &req, sizeof(req), XCB_REQUEST_CHECKED, true) };
    xcb_generic_error_t *err = xcb_request_check(c, cookie);
    mach_port_deallocate(mach_task_self(), port);
    if (!err) return true;
    fprintf(stderr, "xios-metal: the X server refused a pixmap: error %d\n", err->error_code);
    free(err);
    b->pixmap = 0;
    return false;
}

- (void)detach:(XiosMetalBuffer *)b
{
    if (b->idlePending) xcb_discard_reply(c, b->idleSeq);
    b->idlePending = false;
    if (b->pixmap) xcb_free_pixmap(c, b->pixmap);
    b->pixmap = 0;
}

- (void)event:(xcb_generic_event_t *)ev
{
    const uint16_t type = ((xcb_present_generic_event_t *)ev)->evtype;
    if (type == XCB_PRESENT_EVENT_IDLE_NOTIFY) {
        const xcb_pixmap_t pixmap = ((xcb_present_idle_notify_event_t *)ev)->pixmap;
        for (XiosMetalBuffer *b in buffers)
            if (b->pixmap == pixmap && b->busy) {
                xXiosIOSurfaceGetIdleFenceReq req = { .pixmap = pixmap };
                b->idleSeq = x_send(c, X_XiosIOSurfaceGetIdleFence, &req, sizeof(req), XCB_REQUEST_CHECKED, false);
                b->idlePending = true;
                b->busy = false;
            }
        for (XiosMetalBuffer *b in [retired copy])
            if (b->pixmap == pixmap) {
                [self detach:b];
                [retired removeObject:b];
            }
    } else if (type == XCB_PRESENT_EVENT_COMPLETE_NOTIFY) {
        xcb_present_complete_notify_event_t *ce = (void *)ev;
        if (ce->kind == XCB_PRESENT_COMPLETE_KIND_PIXMAP && (int32_t)(ce->serial - completed) > 0)
            completed = ce->serial;
    }
}

- (bool)pump:(bool)block
{
    xcb_generic_event_t *ev;
    while ((ev = block ? xcb_wait_for_special_event(c, special) : xcb_poll_for_special_event(c, special))) {
        [self event:ev];
        free(ev);
        block = false;
    }
    return !xcb_connection_has_error(c);
}

/* The server's GPU may still read the surface: normally it is done by now. */
- (void)waitIdleFence:(XiosMetalBuffer *)b
{
    if (!b->idlePending) return;
    b->idlePending = false;
    xcb_generic_error_t *err = NULL;
    xXiosIOSurfaceGetIdleFenceReply *rep = xcb_wait_for_reply(c, b->idleSeq, &err);
    free(err);
    const uint64_t value = rep ? ((uint64_t)rep->valueHi << 32) | rep->valueLo : 0;
    if (value) {
        if (!serverEvent || memcmp(serverToken, rep->token, sizeof(serverToken)) != 0) {
            serverEvent = xios_metal_event_broker_copy_event(device, rep->token, sizeof(rep->token));
            memcpy(serverToken, rep->token, sizeof(serverToken));
        }
        if (serverEvent && serverEvent.signaledValue < value) {
            if (!listener) listener = [MTLSharedEventListener new];
            dispatch_semaphore_t reached = dispatch_semaphore_create(0);
            [serverEvent notifyListener:listener atValue:value
                                  block:^(id<MTLSharedEvent> e, uint64_t v) { dispatch_semaphore_signal(reached); }];
            dispatch_semaphore_wait(reached, dispatch_time(DISPATCH_TIME_NOW, RELEASE_BUDGET_MS * NSEC_PER_MSEC));
        }
    }
    free(rep);
}

- (XiosMetalBuffer *)idleBuffer
{
    if (![self pump:false]) return nil;
    while ((int32_t)(serial - completed) >= MAX_QUEUED)
        if (![self pump:true]) return nil;
    XiosMetalBuffer *b;
    while (!(b = [self freeBuffer])) {
        bool shown = false;
        for (XiosMetalBuffer *o in buffers) shown |= o->busy;
        if (!shown) return nil;             /* the program holds every drawable */
        if (![self pump:true]) return nil;
    }
    [self waitIdleFence:b];
    return b;
}

- (void)show:(XiosMetalBuffer *)b value:(uint64_t)value
{
    xXiosIOSurfaceSetAcquireFenceReq fence = {
        .pixmap = b->pixmap, .valueLo = (uint32_t)value, .valueHi = (uint32_t)(value >> 32) };
    memcpy(fence.token, s_token, XIOS_IOSURFACE_TOKEN_SIZE);
    x_send(c, X_XiosIOSurfaceSetAcquireFence, &fence, sizeof(fence), 0, true);
    xcb_present_pixmap(c, window, b->pixmap, ++serial, 0, 0, 0, 0, 0, 0, 0,
                       interval == 0 ? XCB_PRESENT_OPTION_ASYNC : XCB_PRESENT_OPTION_NONE, 0, 0, 0, 0, NULL);
    xcb_flush(c);
}

- (void)close
{
    for (XiosMetalBuffer *b in buffers) [self detach:b];
    for (XiosMetalBuffer *b in retired) [self detach:b];
    [buffers removeAllObjects];
    [retired removeAllObjects];
    if (special) xcb_unregister_for_special_event(c, special);
    special = NULL;
    xcb_flush(c);
}
@end

/* ---- the drawable and the layer --------------------------------------------------------------- */

@interface XiosMetalDrawable : NSObject <CAMetalDrawable, XiosMetalPresenting> {
@public
    XiosMetalWindow *window;
    XiosMetalBuffer *buffer;
    CAMetalLayer *layer;
    NSUInteger drawableID;
    NSMutableArray<MTLDrawablePresentedHandler> *handlers;
    CFTimeInterval presentedTime;
    bool presented;
}
@end

@implementation XiosMetalDrawable
- (id<MTLTexture>)texture { return buffer->texture; }
- (CAMetalLayer *)layer { return layer; }
- (NSUInteger)drawableID { return drawableID; }
- (CFTimeInterval)presentedTime { return presentedTime; }
- (void)addPresentedHandler:(MTLDrawablePresentedHandler)block
{
    @synchronized(self) {
        if (!handlers) handlers = [NSMutableArray new];
        [handlers addObject:[block copy]];
    }
}
/* Private, but presentDrawable: calls it. Metal waits for the block, so it always runs. */
- (void)addPresentScheduledHandler:(MTLDrawablePresentedHandler)block { [self addPresentedHandler:block]; }

- (void)runHandlers
{
    NSArray<MTLDrawablePresentedHandler> *run;
    @synchronized(self) {
        run = handlers;
        handlers = nil;
    }
    for (MTLDrawablePresentedHandler block in run) block(self);
}

/* From presentDrawable:. After xiosPresentWithCommandBuffer: the frame is already on its way. */
- (void)present
{
    static bool told;
    if (!presented && !told) {
        told = true;
        fprintf(stderr, "xios-metal: presentDrawable: without xiosPresentWithCommandBuffer:, frames are dropped\n");
    }
    [self runHandlers];
}
- (void)presentAtTime:(CFTimeInterval)time { [self present]; }
- (void)presentAfterMinimumDuration:(CFTimeInterval)duration { [self present]; }

- (void)encodeOpaque:(id<MTLCommandBuffer>)commandBuffer
{
    if (!window->opaquePipeline) {
        id<MTLDevice> device = buffer->texture.device;
        id<MTLLibrary> library = [device newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
            "vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
            "fragment float4 f() { return float4(0, 0, 0, 1); }" options:nil error:NULL];
        MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
        d.vertexFunction = [library newFunctionWithName:@"v"];
        d.fragmentFunction = [library newFunctionWithName:@"f"];
        d.colorAttachments[0].pixelFormat = buffer->texture.pixelFormat;
        d.colorAttachments[0].writeMask = MTLColorWriteMaskAlpha;
        window->opaquePipeline = [device newRenderPipelineStateWithDescriptor:d error:NULL];
    }
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = buffer->texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionLoad;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> e = [commandBuffer renderCommandEncoderWithDescriptor:pass];
    [e setRenderPipelineState:window->opaquePipeline];
    [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [e endEncoding];
}

- (void)xiosPresentWithCommandBuffer:(id<MTLCommandBuffer>)commandBuffer
{
    [window->lock lock];
    if (!presented && !window->dead && [window->buffers containsObject:buffer]) {
        if (layer.opaque) [self encodeOpaque:commandBuffer];
        const uint64_t value = fence_signal(commandBuffer);
        XiosMetalWindow *w = window;
        XiosMetalBuffer *b = buffer;
        b->busy = true;
        b->age = ++w->presents;
        w->pending++;
        /* Only once the GPU has the work: a compositor given a frame whose signal never comes, from
         * a program killed before its commit, would wait on its own GPU for it. */
        [commandBuffer addScheduledHandler:^(id<MTLCommandBuffer> scheduled) {
            [w->lock lock];
            if (!w->dead && [w->buffers containsObject:b]) [w show:b value:value];
            w->pending--;
            [w->lock broadcast];
            [w->lock unlock];
        }];
    }
    presented = true;
    buffer->drawing = false;
    [window->lock unlock];
    [commandBuffer addCompletedHandler:^(id<MTLCommandBuffer> done) {
        self->presentedTime = done.GPUEndTime;
        [self runHandlers];
    }];
}

- (void)dealloc
{
    if (!presented) buffer->drawing = false;      /* never shown: back to the swapchain */
}
@end

@interface XiosMetalLayer : CAMetalLayer {
@public
    XiosMetalWindow *window;
    NSUInteger drawables;
}
@end

@implementation XiosMetalLayer
- (id<CAMetalDrawable>)nextDrawable
{
    const CGSize size = self.drawableSize;
    id<MTLDevice> device = self.device;
    if (!device || size.width < 1 || size.height < 1 || !fence_init(device)) return nil;
    MTLTextureUsage usage = MTLTextureUsageRenderTarget;
    if (!self.framebufferOnly) usage |= MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
    XiosMetalDrawable *drawable = nil;
    [window->lock lock];
    [window settle];
    if (!window->dead) {
        if ([window isKindOfClass:[XiosMetalX11Window class]]) ((XiosMetalX11Window *)window)->device = device;
        if (![window resizeTo:(int)size.width by:(int)size.height format:self.pixelFormat device:device usage:usage] &&
            !window->buffers.count) {
            [window->lock unlock];
            return nil;
        }
        XiosMetalBuffer *b = [window idleBuffer];
        if (b) {
            b->drawing = true;
            drawable = [XiosMetalDrawable new];
            drawable->window = window;
            drawable->buffer = b;
            drawable->layer = self;
            drawable->drawableID = drawables++;
        }
    }
    [window->lock unlock];
    return drawable;
}
@end

static void *layer_for(XiosMetalWindow *window)
{
    XiosMetalLayer *layer = [XiosMetalLayer layer];
    layer->window = window;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    return (void *)CFBridgingRetain(layer);
}

void *xios_metal_layer_create_wayland(struct wl_display *display, struct wl_surface *surface)
{
    @autoreleasepool {
        XiosMetalWaylandWindow *w = [XiosMetalWaylandWindow new];
        w->display = display;
        w->surface = surface;
        if ([w open]) return layer_for(w);
        [w close];
        return NULL;
    }
}

void *xios_metal_layer_create_x11(xcb_connection_t *connection, uint32_t window, int depth)
{
    @autoreleasepool {
        XiosMetalX11Window *w = [XiosMetalX11Window new];
        w->c = connection;
        w->window = window;
        w->depth = depth;
        if (![w open]) return NULL;
        void *layer = layer_for(w);
        ((__bridge CAMetalLayer *)layer).opaque = w->opaque;
        return layer;
    }
}

void xios_metal_layer_destroy(void *layer)
{
    if (!layer) return;
    @autoreleasepool {
        XiosMetalLayer *l = CFBridgingRelease(layer);
        [l->window->lock lock];
        [l->window settle];
        if (!l->window->dead) [l->window close];
        l->window->dead = true;
        [l->window->lock unlock];
    }
}

void xios_metal_layer_set_interval(void *layer, int interval)
{
    XiosMetalLayer *l = (__bridge XiosMetalLayer *)layer;
    l->window->interval = interval;
}
