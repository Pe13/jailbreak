/*
 * libxios-metal: Metal frames in Wayland and X11 windows.
 *
 * A program that draws with Metal expects a CAMetalLayer. These functions make one that belongs to
 * a wl_surface or an X window instead of a UIView: its nextDrawable hands out textures over
 * IOSurfaces, and presenting gives the IOSurface to the compositor (iosc_iosurface) or to the X
 * server (XIOS-IOSURFACE and Present), with a brokered MTLSharedEvent as the fence.
 *
 * Presenting differs from CoreAnimation in one point. The fence is signalled by the command buffer
 * that drew the frame, and presentDrawable: does not tell the drawable which one that is. So where
 * a program calls [commandBuffer presentDrawable:d], it calls this first:
 *
 *     if ([d respondsToSelector:@selector(xiosPresentWithCommandBuffer:)])
 *         [d xiosPresentWithCommandBuffer:commandBuffer];      // instead of presentDrawable:
 *
 * It must be the last thing encoded, with no encoder open. The window shows the frame once the
 * program has committed the command buffer; nextDrawable waits for that.
 * A frame presented only through presentDrawable: is dropped, with a message.
 *
 * The frame's alpha counts only when the layer's `opaque` is NO (the default is YES,
 * but NO for an X window of depth 32).
 * Only BGRA8Unorm and BGRA8Unorm_sRGB layers. The size is the layer's drawableSize.
 *
 * MIT.
 */
#ifndef XIOS_METAL_LAYER_H
#define XIOS_METAL_LAYER_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct wl_display;
struct wl_surface;
struct xcb_connection_t;

/* A CAMetalLayer *, retained (CFRelease or xios_metal_layer_destroy), or NULL when the compositor
 * or X server can't take IOSurfaces. The surface or window must outlive it. */
void *xios_metal_layer_create_wayland(struct wl_display *display, struct wl_surface *surface);
void *xios_metal_layer_create_x11(struct xcb_connection_t *connection, uint32_t window, int depth);

/* Detaches the layer from its window and frees the buffers; later nextDrawable calls return nil.
 * Drops the reference of the create function. */
void xios_metal_layer_destroy(void *layer);

/* 0: presents don't wait for the display. The default is 1. */
void xios_metal_layer_set_interval(void *layer, int interval);

#ifdef __cplusplus
}
#endif

#ifdef __OBJC__
#import <Metal/Metal.h>
@protocol XiosMetalPresenting
- (void)xiosPresentWithCommandBuffer:(id<MTLCommandBuffer>)commandBuffer;
@end
#endif

#endif
