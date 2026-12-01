/*
 * XIOS-IOSURFACE: an X11 extension for GPU-rendered X clients on iOS.
 *
 * iOS has no dma-buf, so DRI3 (which passes buffers and fences as file
 * descriptors) can't carry a GPU frame to the X server. This extension carries
 * the two things DRI3 would: a buffer, as an IOSurface, and a fence, as a
 * brokered MTLSharedEvent. Presenting is the standard Present extension
 * (PresentPixmap and its Complete/Idle events), unchanged.
 *
 * Buffers travel the way iosc_iosurface (x11/wayland/iosc-iosurface.xml) does
 * it for Wayland clients: a mach send right can't cross the X socket, so the
 * client calls IOSurfaceCreateMachPort() and sends the port NAME; the server
 * takes the right out of the client's task (task_for_pid on the X socket's peer
 * pid, mach_port_extract_right) and looks the surface up. The client keeps that
 * send right for as long as the pixmap exists. A client can only name surfaces
 * from its own task.
 *
 * Fences are the Xios Metal-event broker's 32-byte capability tokens
 * (XiosMetalEventBroker.h): each side publishes one MTLSharedEvent once and
 * signals increasing values on it.
 *   - acquire: before PresentPixmap, SetAcquireFence names the client's token
 *     and the value its GPU signals when the frame is rendered. The server's
 *     GPU waits for it before reading the pixmap, or passes it on to the
 *     compositor when it flips the pixmap to the screen.
 *   - release: after PresentIdleNotify for a pixmap, GetIdleFence returns the
 *     server's token and a value; the client's GPU waits for it before
 *     rendering into that IOSurface again. 0 means no wait is needed.
 *
 * The protocol is local only (same machine, same byte order): byte-swapped clients
 * get BadRequest. Nothing in it is specific to iosc: any Wayland compositor
 * that accepts iosc_iosurface buffers can show the flipped pixmaps.
 *
 * Version 1.0. MIT.
 */
#ifndef XIOS_IOSURFACE_PROTO_H
#define XIOS_IOSURFACE_PROTO_H

#include <stdint.h>

#define XIOS_IOSURFACE_NAME          "XIOS-IOSURFACE"
#define XIOS_IOSURFACE_MAJOR         1
#define XIOS_IOSURFACE_MINOR         0
#define XIOS_IOSURFACE_TOKEN_SIZE    32

/* Minor opcodes. */
#define X_XiosIOSurfaceQueryVersion       0
#define X_XiosIOSurfacePixmapFromIOSurface 1
#define X_XiosIOSurfaceSetAcquireFence    2
#define X_XiosIOSurfaceGetIdleFence       3

/* QueryVersion reply flags. */
#define XIOS_IOSURFACE_FLAG_GPU      (1u << 0)  /* the server can import (glamor on ANGLE) */

/* PixmapFromIOSurface flags: none defined in 1.0; must be 0. The surface is
 * BGRA8 ('BGRA'), top-left origin (row 0 is the top of the image), and its
 * width and height must match the request. */

/* Wire layouts. Every request starts with the extension's major opcode, the
 * minor opcode and the length in 4-byte units. */
typedef struct {
    uint8_t  reqType;
    uint8_t  xiosReqType;               /* X_XiosIOSurfaceQueryVersion */
    uint16_t length;                    /* 3 */
    uint32_t majorVersion;
    uint32_t minorVersion;
} xXiosIOSurfaceQueryVersionReq;

typedef struct {
    uint8_t  type;                      /* X_Reply */
    uint8_t  pad0;
    uint16_t sequenceNumber;
    uint32_t length;                    /* 0 */
    uint32_t majorVersion;
    uint32_t minorVersion;
    uint32_t flags;                     /* XIOS_IOSURFACE_FLAG_* */
    uint32_t pad1;
    uint32_t pad2;
    uint32_t pad3;
} xXiosIOSurfaceQueryVersionReply;

typedef struct {
    uint8_t  reqType;
    uint8_t  xiosReqType;               /* X_XiosIOSurfacePixmapFromIOSurface */
    uint16_t length;                    /* 7 */
    uint32_t pixmap;                    /* new pixmap XID */
    uint32_t drawable;                  /* selects the screen */
    uint32_t machPortName;              /* IOSurfaceCreateMachPort() name in the client task */
    uint16_t width;
    uint16_t height;
    uint8_t  depth;                     /* 24 or 32 */
    uint8_t  pad0;
    uint16_t pad1;
    uint32_t flags;                     /* 0 */
} xXiosIOSurfacePixmapFromIOSurfaceReq;

typedef struct {
    uint8_t  reqType;
    uint8_t  xiosReqType;               /* X_XiosIOSurfaceSetAcquireFence */
    uint16_t length;                    /* 12 */
    uint32_t pixmap;
    uint32_t valueLo;                   /* non-zero 64-bit value */
    uint32_t valueHi;
    uint8_t  token[XIOS_IOSURFACE_TOKEN_SIZE];
} xXiosIOSurfaceSetAcquireFenceReq;

typedef struct {
    uint8_t  reqType;
    uint8_t  xiosReqType;               /* X_XiosIOSurfaceGetIdleFence */
    uint16_t length;                    /* 2 */
    uint32_t pixmap;
} xXiosIOSurfaceGetIdleFenceReq;

typedef struct {
    uint8_t  type;                      /* X_Reply */
    uint8_t  pad0;
    uint16_t sequenceNumber;
    uint32_t length;                    /* 8: the token follows */
    uint32_t valueLo;                   /* 0: nothing to wait for */
    uint32_t valueHi;
    uint32_t pad1;
    uint32_t pad2;
    uint32_t pad3;
    uint32_t pad4;
    uint8_t  token[XIOS_IOSURFACE_TOKEN_SIZE];
} xXiosIOSurfaceGetIdleFenceReply;

#define sz_xXiosIOSurfaceQueryVersionReq         12
#define sz_xXiosIOSurfaceQueryVersionReply       32
#define sz_xXiosIOSurfacePixmapFromIOSurfaceReq  28
#define sz_xXiosIOSurfaceSetAcquireFenceReq      48
#define sz_xXiosIOSurfaceGetIdleFenceReq         8
#define sz_xXiosIOSurfaceGetIdleFenceReply       64

#endif
