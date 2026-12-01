/*
 * xwayland-xios-iosurface.c: the XIOS-IOSURFACE extension (protocol in
 * x11/apps/shared/XiosIOSurfaceProto.h), the iOS stand-in for DRI3's buffer and
 * fence requests. A GPU X client (gl4es on ANGLE) renders into IOSurfaces,
 * makes pixmaps of them here and shows them with the standard Present
 * extension; xwayland-present.c then copies them on our GPU or flips them to
 * the window's wl_surface (iosc_iosurface), with no CPU copy either way.
 *
 * The buffer and fence work is in xwayland-glamor-iosurface.c; this file is
 * the request handling and the hand-off from the client's task.
 *
 * MIT, same terms as the surrounding X server code.
 */

#include <xwayland-config.h>

#include <IOSurface/IOSurfaceRef.h>
#include <mach/mach.h>
#include <errno.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>

#include "dix.h"
#include "dixstruct.h"
#include "extnsionst.h"
#include "os.h"
#include "pixmapstr.h"
#include "scrnintstr.h"
#include "windowstr.h"
#include "xace.h"

#include "xwayland-glamor.h"
#include "xwayland-screen.h"

#include "XiosIOSurfaceProto.h"

/* The X socket's peer pid. Not GetClientPid(): the server keeps client pids
 * only when built with CLIENTIDS, which meson leaves off on Darwin (and
 * GetLocalClientCreds gave none either under iosc). */
static pid_t
xios_client_pid(ClientPtr client)
{
    pid_t pid = -1;
    socklen_t len = sizeof(pid);
    int fd = GetClientFd(client);

    if (fd < 0 || getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &len) != 0) {
        ErrorF("XIOS-IOSURFACE: LOCAL_PEERPID on fd %d failed: %s\n", fd,
               strerror(errno));
        return -1;
    }
    return pid;
}

/* task_for_pid on the client: Xwayland runs as root (no task_for_pid-allow
 * needed, checked on Dopamine) and the client must have get-task-allow, which
 * iosc-gpu-client-ent.xml gives the GPU programs. */
static IOSurfaceRef
xios_iosurface_from_client(ClientPtr client, uint32_t port_name)
{
    pid_t pid = xios_client_pid(client);
    task_t task = MACH_PORT_NULL;
    mach_port_t right = MACH_PORT_NULL;
    mach_msg_type_name_t acquired;
    IOSurfaceRef surface;
    kern_return_t kr;

    if (pid <= 0) {
        ErrorF("XIOS-IOSURFACE: no pid for client %d (not a local client?)\n",
               client->index);
        return NULL;
    }

    kr = task_for_pid(mach_task_self(), pid, &task);
    if (kr != KERN_SUCCESS) {
        ErrorF("XIOS-IOSURFACE: task_for_pid(%d) failed: 0x%x (%s); the client "
               "needs get-task-allow (iosc-gpu-client-ent.xml) and Xwayland root\n",
               (int) pid, kr, mach_error_string(kr));
        return NULL;
    }

    kr = mach_port_extract_right(task, (mach_port_name_t) port_name,
                                 MACH_MSG_TYPE_COPY_SEND, &right, &acquired);
    mach_port_deallocate(mach_task_self(), task);
    if (kr != KERN_SUCCESS) {
        ErrorF("XIOS-IOSURFACE: mach_port_extract_right(pid %d, 0x%x) failed: "
               "0x%x (%s)\n", (int) pid, port_name, kr, mach_error_string(kr));
        return NULL;
    }

    surface = IOSurfaceLookupFromMachPort(right);
    mach_port_deallocate(mach_task_self(), right); /* the lookup retains the surface */
    if (!surface)
        ErrorF("XIOS-IOSURFACE: port 0x%x of pid %d is not an IOSurface\n",
               port_name, (int) pid);
    return surface;
}

static int
proc_xios_iosurface_query_version(ClientPtr client)
{
    REQUEST(xXiosIOSurfaceQueryVersionReq);
    xXiosIOSurfaceQueryVersionReply rep = {
        .type = X_Reply,
        .sequenceNumber = client->sequence,
        .length = 0,
        .majorVersion = XIOS_IOSURFACE_MAJOR,
        .minorVersion = XIOS_IOSURFACE_MINOR,
    };
    struct xwl_screen *xwl_screen = xwl_screen_get(screenInfo.screens[0]);

    REQUEST_SIZE_MATCH(xXiosIOSurfaceQueryVersionReq);
    (void) stuff;

    if (xwl_screen && xwl_screen->glamor && xwl_screen->glamor_ctx)
        rep.flags |= XIOS_IOSURFACE_FLAG_GPU;

    WriteToClient(client, sizeof(rep), &rep);
    return Success;
}

static int
proc_xios_iosurface_pixmap_from_iosurface(ClientPtr client)
{
    REQUEST(xXiosIOSurfacePixmapFromIOSurfaceReq);
    DrawablePtr drawable;
    PixmapPtr pixmap;
    IOSurfaceRef surface;
    int rc;

    REQUEST_SIZE_MATCH(xXiosIOSurfacePixmapFromIOSurfaceReq);
    LEGAL_NEW_RESOURCE(stuff->pixmap, client);
    rc = dixLookupDrawable(&drawable, stuff->drawable, client, M_ANY,
                           DixGetAttrAccess);
    if (rc != Success) {
        client->errorValue = stuff->drawable;
        return rc;
    }

    if (!stuff->width || !stuff->height || stuff->flags != 0) {
        client->errorValue = stuff->flags;
        return BadValue;
    }
    if (stuff->depth != 24 && stuff->depth != 32) {
        client->errorValue = stuff->depth;
        return BadValue;
    }

    surface = xios_iosurface_from_client(client, stuff->machPortName);
    if (!surface)
        return BadAccess;

    /* takes the surface reference */
    pixmap = xwl_glamor_iosurface_import(drawable->pScreen, surface,
                                         stuff->width, stuff->height,
                                         stuff->depth);
    if (!pixmap)
        return BadMatch;

    pixmap->drawable.id = stuff->pixmap;

    rc = XaceHook(XACE_RESOURCE_ACCESS, client, stuff->pixmap, RT_PIXMAP,
                  pixmap, RT_NONE, NULL, DixCreateAccess);
    if (rc != Success) {
        (*drawable->pScreen->DestroyPixmap) (pixmap);
        return rc;
    }
    if (!AddResource(stuff->pixmap, RT_PIXMAP, (void *) pixmap))
        return BadAlloc;

    return Success;
}

static int
proc_xios_iosurface_set_acquire_fence(ClientPtr client)
{
    REQUEST(xXiosIOSurfaceSetAcquireFenceReq);
    PixmapPtr pixmap;
    uint64_t value;
    int rc;

    REQUEST_SIZE_MATCH(xXiosIOSurfaceSetAcquireFenceReq);
    rc = dixLookupResourceByType((void **) &pixmap, stuff->pixmap, RT_PIXMAP,
                                 client, DixWriteAccess);
    if (rc != Success) {
        client->errorValue = stuff->pixmap;
        return rc;
    }

    value = ((uint64_t) stuff->valueHi << 32) | stuff->valueLo;
    if (value == 0) {
        client->errorValue = 0;
        return BadValue;
    }
    if (!xwl_glamor_iosurface_is_imported(pixmap)) {
        client->errorValue = stuff->pixmap;
        return BadMatch;
    }
    if (!xwl_glamor_iosurface_set_acquire(pixmap, stuff->token, value))
        return BadAlloc;

    return Success;
}

static int
proc_xios_iosurface_get_idle_fence(ClientPtr client)
{
    REQUEST(xXiosIOSurfaceGetIdleFenceReq);
    xXiosIOSurfaceGetIdleFenceReply rep = {
        .type = X_Reply,
        .sequenceNumber = client->sequence,
        .length = (sz_xXiosIOSurfaceGetIdleFenceReply - 32) / 4,
    };
    PixmapPtr pixmap;
    const void *token = NULL;
    size_t token_size = 0;
    uint64_t value = 0;
    int rc;

    REQUEST_SIZE_MATCH(xXiosIOSurfaceGetIdleFenceReq);
    rc = dixLookupResourceByType((void **) &pixmap, stuff->pixmap, RT_PIXMAP,
                                 client, DixReadAccess);
    if (rc != Success) {
        client->errorValue = stuff->pixmap;
        return rc;
    }
    if (!xwl_glamor_iosurface_is_imported(pixmap)) {
        client->errorValue = stuff->pixmap;
        return BadMatch;
    }

    if (xwl_glamor_iosurface_idle_fence(pixmap->drawable.pScreen, &token,
                                        &token_size, &value) &&
        token_size == XIOS_IOSURFACE_TOKEN_SIZE) {
        rep.valueLo = (uint32_t) (value & 0xffffffffu);
        rep.valueHi = (uint32_t) (value >> 32);
        memcpy(rep.token, token, XIOS_IOSURFACE_TOKEN_SIZE);
    }

    WriteToClient(client, sizeof(rep), &rep);
    return Success;
}

static int
proc_xios_iosurface_dispatch(ClientPtr client)
{
    REQUEST(xReq);

    switch (stuff->data) {
    case X_XiosIOSurfaceQueryVersion:
        return proc_xios_iosurface_query_version(client);
    case X_XiosIOSurfacePixmapFromIOSurface:
        return proc_xios_iosurface_pixmap_from_iosurface(client);
    case X_XiosIOSurfaceSetAcquireFence:
        return proc_xios_iosurface_set_acquire_fence(client);
    case X_XiosIOSurfaceGetIdleFence:
        return proc_xios_iosurface_get_idle_fence(client);
    }
    return BadRequest;
}

/* Local only: a byte-swapped client is on another machine. */
static int _X_COLD
sproc_xios_iosurface_dispatch(ClientPtr client)
{
    return BadRequest;
}

void
xwl_xios_iosurface_extension_init(void)
{
    _Static_assert(sizeof(xXiosIOSurfaceQueryVersionReq) == sz_xXiosIOSurfaceQueryVersionReq, "");
    _Static_assert(sizeof(xXiosIOSurfaceQueryVersionReply) == sz_xXiosIOSurfaceQueryVersionReply, "");
    _Static_assert(sizeof(xXiosIOSurfacePixmapFromIOSurfaceReq) == sz_xXiosIOSurfacePixmapFromIOSurfaceReq, "");
    _Static_assert(sizeof(xXiosIOSurfaceSetAcquireFenceReq) == sz_xXiosIOSurfaceSetAcquireFenceReq, "");
    _Static_assert(sizeof(xXiosIOSurfaceGetIdleFenceReq) == sz_xXiosIOSurfaceGetIdleFenceReq, "");
    _Static_assert(sizeof(xXiosIOSurfaceGetIdleFenceReply) == sz_xXiosIOSurfaceGetIdleFenceReply, "");

    if (!AddExtension(XIOS_IOSURFACE_NAME, 0, 0,
                      proc_xios_iosurface_dispatch,
                      sproc_xios_iosurface_dispatch,
                      NULL, StandardMinorOpcode))
        ErrorF("XIOS-IOSURFACE: AddExtension failed\n");
}
