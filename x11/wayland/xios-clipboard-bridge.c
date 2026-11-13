/*
 * xios-clipboard-bridge: keep the clipboards of two Wayland compositors in sync.
 *
 * KDE runs KWin nested inside iosc. The Xios app's clipboard link reaches iosc
 * only, and KWin's nested Wayland backend has no clipboard code, so iOS and KDE
 * apps could not copy or paste between each other. Both compositors serve a
 * data-control protocol, which a plain client can use to read and set the
 * selection without keyboard focus: iosc the wlr one (zwlr_data_control_*_v1),
 * KWin 6.7 only the standard one (ext_data_control_*_v1). This bridge is a
 * data-control client of both and mirrors a new selection on either side to the
 * other, lazily: it advertises the same MIME types and fetches the bytes from the
 * original offer only when a client asks for them.
 *
 * The two protocols are the same messages in the same order with the same
 * arguments (ext is the wlr protocol standardized), so requests are sent by
 * opcode through wl_proxy_marshal_flags with each side's own interfaces, and one
 * set of listeners serves both.
 *
 * Echo rule: when the bridge sets a selection on a side, that side announces it
 * back (iosc does so once per MIME type as the data lands). While the bridge's
 * own source on a side has not been cancelled, selection events there are its
 * own. Both compositors cancel that source before announcing anyone else's copy.
 * Clears are not mirrored: the last copy stays available on the other side.
 *
 * --ios also carries iOS copies to the desktop. The Xios app writes desktop copies
 * to the iOS pasteboard but can't read other apps' copies from its sandbox, so this
 * process (unsandboxed, see xios-pasteboard.m) watches the pasteboard's change
 * count and sets each new copy on every display it serves. Items the app wrote
 * carry com.max.xios.from-desktop and are skipped, so a desktop copy doesn't come
 * back as a new one.
 *
 * Usage:
 *   xios-clipboard-bridge [-v] [--ios] <display-a> [<display-b>]
 *                                                        bridge (XDG_RUNTIME_DIR names)
 *   xios-clipboard-bridge --paste                        print WAYLAND_DISPLAY's text
 *   xios-clipboard-bridge --copy                         set WAYLAND_DISPLAY's text from
 *                                                        stdin, serve until replaced
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>
#include "wlr-data-control-unstable-v1-client-protocol.h"
#include "ext-data-control-v1-client-protocol.h"
#include "xios-pasteboard.h"

#define MAX_MIMES 32
#define MARKER_MIME "application/x-xios-clipboard-bridge"

/* Opcodes, identical in both protocols. */
enum { MGR_CREATE_SOURCE = 0, MGR_GET_DEVICE = 1 };
enum { DEV_SET_SELECTION = 0 };
enum { SRC_OFFER = 0, SRC_DESTROY = 1 };
enum { OFFER_RECEIVE = 0, OFFER_DESTROY = 1 };

struct dc_protocol {
    const char *name;
    const struct wl_interface *manager, *device, *source;
    uint32_t max_version;
};

static const struct dc_protocol PROTOCOLS[] = {
    { "ext_data_control_manager_v1", &ext_data_control_manager_v1_interface,
      &ext_data_control_device_v1_interface, &ext_data_control_source_v1_interface, 1 },
    { "zwlr_data_control_manager_v1", &zwlr_data_control_manager_v1_interface,
      &zwlr_data_control_device_v1_interface, &zwlr_data_control_source_v1_interface, 2 },
};

struct offer_info {
    char *mimes[MAX_MIMES];
    int n;
};

/* Bytes the bridge serves itself: an iOS copy, or --copy's stdin. */
struct mem_clip {
    char *text;
    size_t text_len;
    void *png;
    size_t png_len;
    int refs;
};

struct side;
/* Listener data of every source we create. */
struct src_ctx {
    struct side *side;      /* where the source lives; NULL for --copy */
    struct mem_clip *mem;   /* served from memory, or NULL: forwarded from side->other */
};

struct side {
    const char *name;
    struct wl_display *display;
    struct wl_registry *registry;
    struct wl_seat *seat;
    const struct dc_protocol *proto;
    uint32_t version;
    struct wl_proxy *manager;
    struct wl_proxy *device;
    struct wl_proxy *current;           /* foreign selection offer, or NULL */
    struct wl_proxy *own;               /* our source here, until cancelled */
    struct side *other;
};

static int g_verbose;
static int g_reader;      /* --paste: every selection counts, ours included */
static int g_copy_cancelled;

#define LOG(...) do { if (g_verbose) fprintf(stderr, "xios-clipboard-bridge: " __VA_ARGS__); } while (0)

/* ---- requests, by opcode ---- */

static struct wl_proxy *mgr_create_source(struct side *s)
{
    return wl_proxy_marshal_flags(s->manager, MGR_CREATE_SOURCE, s->proto->source,
                                  wl_proxy_get_version(s->manager), 0, NULL);
}

static struct wl_proxy *mgr_get_device(struct side *s)
{
    return wl_proxy_marshal_flags(s->manager, MGR_GET_DEVICE, s->proto->device,
                                  wl_proxy_get_version(s->manager), 0, NULL, s->seat);
}

static void dev_set_selection(struct wl_proxy *dev, struct wl_proxy *src)
{
    wl_proxy_marshal_flags(dev, DEV_SET_SELECTION, NULL, wl_proxy_get_version(dev), 0, src);
}

static void src_offer(struct wl_proxy *src, const char *mime)
{
    wl_proxy_marshal_flags(src, SRC_OFFER, NULL, wl_proxy_get_version(src), 0, mime);
}

static void src_destroy(struct wl_proxy *src)
{
    wl_proxy_marshal_flags(src, SRC_DESTROY, NULL, wl_proxy_get_version(src),
                           WL_MARSHAL_FLAG_DESTROY);
}

static void offer_receive(struct wl_proxy *offer, const char *mime, int fd)
{
    wl_proxy_marshal_flags(offer, OFFER_RECEIVE, NULL, wl_proxy_get_version(offer), 0, mime, fd);
}

/* ---- offers ---- */

static void offer_free(struct wl_proxy *offer)
{
    if (!offer) return;
    struct offer_info *info = wl_proxy_get_user_data(offer);
    if (info) {
        for (int i = 0; i < info->n; i++) free(info->mimes[i]);
        free(info);
    }
    wl_proxy_marshal_flags(offer, OFFER_DESTROY, NULL, wl_proxy_get_version(offer),
                           WL_MARSHAL_FLAG_DESTROY);
}

static void offer_handle_offer(void *data, struct zwlr_data_control_offer_v1 *offer,
                               const char *mime)
{
    (void)offer;
    struct offer_info *info = data;
    if (!info || !mime || info->n >= MAX_MIMES) return;
    for (int i = 0; i < info->n; i++)
        if (!strcmp(info->mimes[i], mime)) return;
    char *copy = strdup(mime);
    if (copy) info->mimes[info->n++] = copy;
}

static const struct zwlr_data_control_offer_v1_listener offer_listener = {
    .offer = offer_handle_offer,
};

static int offer_has(struct offer_info *info, const char *mime)
{
    for (int i = 0; info && i < info->n; i++)
        if (!strcmp(info->mimes[i], mime)) return 1;
    return 0;
}

/* ---- copying bytes ---- */

/* Ask `from`'s offer for `mime` and stream it into fd. The copy runs in a child,
 * so a slow or large transfer never blocks either compositor's event loop. */
static void forward_offer(struct side *from, const char *mime, int fd)
{
    if (!from->current) { close(fd); return; }
    int p[2];
    if (pipe(p) != 0) { close(fd); return; }
    offer_receive(from->current, mime, p[1]);
    close(p[1]);
    wl_display_flush(from->display);
    pid_t pid = fork();
    if (pid == 0) {
        char buf[65536];
        ssize_t r;
        while ((r = read(p[0], buf, sizeof(buf))) > 0 || (r < 0 && errno == EINTR)) {
            for (ssize_t off = 0; r > 0 && off < r;) {
                ssize_t w = write(fd, buf + off, (size_t)(r - off));
                if (w < 0) { if (errno == EINTR) continue; _exit(1); }
                off += w;
            }
        }
        _exit(0);
    }
    close(p[0]);
    close(fd);
}

/* ---- our sources ---- */

static void mem_unref(struct mem_clip *m)
{
    if (!m || --m->refs > 0) return;
    free(m->text);
    free(m->png);
    free(m);
}

static void write_all(int fd, const void *data, size_t len)
{
    for (size_t off = 0; off < len;) {
        ssize_t w = write(fd, (const char *)data + off, len - off);
        if (w < 0) { if (errno == EINTR) continue; break; }
        off += (size_t)w;
    }
}

static int is_text_mime(const char *m)
{
    return !strcmp(m, "text/plain;charset=utf-8") || !strcmp(m, "text/plain") ||
           !strcmp(m, "UTF8_STRING") || !strcmp(m, "STRING") || !strcmp(m, "TEXT");
}

static void source_handle_send(void *data, struct zwlr_data_control_source_v1 *source,
                               const char *mime, int32_t fd)
{
    (void)source;
    struct src_ctx *ctx = data;
    if (!strcmp(mime, MARKER_MIME)) {
        (void)!write(fd, "1", 1);
        close(fd);
        return;
    }
    if (ctx->mem) {
        /* Small, already in memory: a blocking write is fine for text. A big PNG
         * goes through a child so the event loops keep running. */
        struct mem_clip *m = ctx->mem;
        int png = !strcmp(mime, "image/png");
        const void *bytes = png ? m->png : (is_text_mime(mime) ? m->text : NULL);
        size_t len = png ? m->png_len : m->text_len;
        if (bytes && len > 65536) {
            if (fork() == 0) { write_all(fd, bytes, len); _exit(0); }
        } else if (bytes) {
            write_all(fd, bytes, len);
        }
        close(fd);
        return;
    }
    LOG("%s asks for %s\n", ctx->side->name, mime);
    forward_offer(ctx->side->other, mime, fd);
}

static void source_handle_cancelled(void *data, struct zwlr_data_control_source_v1 *source)
{
    struct src_ctx *ctx = data;
    struct side *side = ctx->side;
    struct wl_proxy *src = (struct wl_proxy *)source;
    if (!side) {
        g_copy_cancelled = 1;
    } else {
        if (side->own == src) side->own = NULL;
        LOG("%s: our source cancelled\n", side->name);
    }
    mem_unref(ctx->mem);
    free(ctx);
    src_destroy(src);
}


static const struct zwlr_data_control_source_v1_listener source_listener = {
    .send = source_handle_send,
    .cancelled = source_handle_cancelled,
};

static struct wl_proxy *new_source(struct side *s, struct side *ctx_side, struct mem_clip *mem)
{
    struct src_ctx *ctx = calloc(1, sizeof(*ctx));
    if (!ctx) return NULL;
    ctx->side = ctx_side;
    ctx->mem = mem;
    if (mem) mem->refs++;
    struct wl_proxy *src = mgr_create_source(s);
    wl_proxy_add_listener(src, (void (**)(void))&source_listener, ctx);
    return src;
}

/* Put in-memory bytes on a side as our own selection. */
static void set_mem_selection(struct side *to, struct mem_clip *mem)
{
    if (!to || !to->manager || !to->device) return;
    struct wl_proxy *src = new_source(to, to, mem);
    if (!src) return;
    src_offer(src, MARKER_MIME);
    if (mem->text) {
        src_offer(src, "text/plain;charset=utf-8");
        src_offer(src, "text/plain");
        src_offer(src, "UTF8_STRING");
        src_offer(src, "STRING");
        src_offer(src, "TEXT");
    }
    if (mem->png) src_offer(src, "image/png");
    to->own = src;
    dev_set_selection(to->device, src);
    wl_display_flush(to->display);
}

/* Most useful types first: iosc keeps at most 16 per selection. */
static int mime_rank(const char *m)
{
    static const char *pref[] = {
        "text/plain;charset=utf-8", "text/plain", "UTF8_STRING", "text/uri-list",
        "image/png", "text/html", "STRING", "TEXT",
    };
    for (size_t i = 0; i < sizeof(pref) / sizeof(pref[0]); i++)
        if (!strcmp(m, pref[i])) return (int)i;
    return 100;
}

static void mirror_to(struct side *to, struct offer_info *info)
{
    if (!to->manager || !to->device) return;
    struct wl_proxy *src = new_source(to, to, NULL);
    if (!src) return;
    src_offer(src, MARKER_MIME);
    for (int rank = 0; rank <= 100; rank++)
        for (int i = 0; i < info->n; i++)
            if (mime_rank(info->mimes[i]) == rank && strcmp(info->mimes[i], MARKER_MIME))
                src_offer(src, info->mimes[i]);
    /* Setting replaces (and cancels) any previous source of ours on that side. */
    to->own = src;
    dev_set_selection(to->device, src);
    wl_display_flush(to->display);
    LOG("mirrored %d types to %s\n", info->n, to->name);
}

/* ---- device ---- */

static void device_handle_data_offer(void *data, struct zwlr_data_control_device_v1 *dev,
                                     struct zwlr_data_control_offer_v1 *offer)
{
    (void)data; (void)dev;
    struct offer_info *info = calloc(1, sizeof(*info));
    wl_proxy_add_listener((struct wl_proxy *)offer, (void (**)(void))&offer_listener, info);
}

static void device_handle_selection(void *data, struct zwlr_data_control_device_v1 *dev,
                                    struct zwlr_data_control_offer_v1 *offer_)
{
    (void)dev;
    struct side *side = data;
    struct wl_proxy *offer = (struct wl_proxy *)offer_;
    struct offer_info *info = offer ? wl_proxy_get_user_data(offer) : NULL;
    if (!g_reader && (side->own || offer_has(info, MARKER_MIME))) {
        offer_free(offer);              /* our own selection coming back */
        return;
    }
    offer_free(side->current);
    side->current = offer;
    if (!offer) { LOG("%s: selection cleared\n", side->name); return; }
    LOG("%s: new selection, %d types\n", side->name, info ? info->n : 0);
    if (side->other && info && info->n > 0) mirror_to(side->other, info);
}

static void device_handle_finished(void *data, struct zwlr_data_control_device_v1 *dev)
{
    struct side *side = data;
    fprintf(stderr, "xios-clipboard-bridge: %s: data-control device finished\n", side->name);
    wl_proxy_destroy((struct wl_proxy *)dev);
    side->device = NULL;
}

static void device_handle_primary(void *data, struct zwlr_data_control_device_v1 *dev,
                                  struct zwlr_data_control_offer_v1 *offer)
{
    (void)data; (void)dev;
    offer_free((struct wl_proxy *)offer);   /* primary selection is not bridged */
}

static const struct zwlr_data_control_device_v1_listener device_listener = {
    .data_offer = device_handle_data_offer,
    .selection = device_handle_selection,
    .finished = device_handle_finished,
    .primary_selection = device_handle_primary,
};

/* ---- registry ---- */

static void registry_global(void *data, struct wl_registry *reg, uint32_t name,
                            const char *iface, uint32_t version)
{
    struct side *side = data;
    if (!strcmp(iface, wl_seat_interface.name) && !side->seat) {
        side->seat = wl_registry_bind(reg, name, &wl_seat_interface, 1);
        return;
    }
    /* PROTOCOLS is in order of preference; a better one replaces a worse one. */
    for (size_t i = 0; i < sizeof(PROTOCOLS) / sizeof(PROTOCOLS[0]); i++) {
        const struct dc_protocol *p = &PROTOCOLS[i];
        if (strcmp(iface, p->name)) continue;
        if (side->proto && side->proto <= p) return;
        if (side->manager) wl_proxy_destroy(side->manager);
        side->proto = p;
        side->version = version < p->max_version ? version : p->max_version;
        side->manager = wl_registry_bind(reg, name, p->manager, side->version);
        return;
    }
}

static void registry_global_remove(void *data, struct wl_registry *reg, uint32_t name)
{
    (void)data; (void)reg; (void)name;
}

static const struct wl_registry_listener registry_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

static int side_connect(struct side *side, const char *display_name)
{
    side->name = display_name ? display_name : getenv("WAYLAND_DISPLAY");
    if (!side->name) side->name = "wayland-0";
    side->display = wl_display_connect(display_name);
    if (!side->display) {
        fprintf(stderr, "xios-clipboard-bridge: can't connect to %s\n", side->name);
        return -1;
    }
    side->registry = wl_display_get_registry(side->display);
    wl_registry_add_listener(side->registry, &registry_listener, side);
    wl_display_roundtrip(side->display);
    if (!side->seat || !side->manager) {
        fprintf(stderr, "xios-clipboard-bridge: %s has no %s\n", side->name,
                side->seat ? "data-control protocol" : "wl_seat");
        return -1;
    }
    side->device = mgr_get_device(side);
    wl_proxy_add_listener(side->device, (void (**)(void))&device_listener, side);
    wl_display_roundtrip(side->display);
    LOG("%s: using %s v%u\n", side->name, side->proto->name, side->version);
    return 0;
}

/* ---- modes ---- */

static int run_paste(void)
{
    struct side s = {0};
    if (side_connect(&s, NULL) != 0) return 1;
    struct offer_info *info = s.current ? wl_proxy_get_user_data(s.current) : NULL;
    const char *want = NULL;
    static const char *text[] = { "text/plain;charset=utf-8", "text/plain", "UTF8_STRING", "STRING", "TEXT" };
    for (size_t i = 0; !want && i < sizeof(text) / sizeof(text[0]); i++)
        if (offer_has(info, text[i])) want = text[i];
    if (!want) { fprintf(stderr, "xios-clipboard-bridge: no text on the clipboard\n"); return 1; }
    int p[2];
    if (pipe(p) != 0) return 1;
    offer_receive(s.current, want, p[1]);
    close(p[1]);
    wl_display_flush(s.display);
    /* The bytes come from another client through the compositor; we only read. */
    char buf[65536];
    ssize_t r;
    while ((r = read(p[0], buf, sizeof(buf))) > 0 || (r < 0 && errno == EINTR))
        if (r > 0) fwrite(buf, 1, (size_t)r, stdout);
    close(p[0]);
    return 0;
}

static int run_copy(void)
{
    size_t cap = 65536, len = 0;
    char *buf = malloc(cap);
    ssize_t r;
    while (buf && (r = read(0, buf + len, cap - len)) != 0) {
        if (r < 0) { if (errno == EINTR) continue; break; }
        len += (size_t)r;
        if (len == cap) { cap *= 2; buf = realloc(buf, cap); }
    }
    if (!buf) return 1;
    struct mem_clip *mem = calloc(1, sizeof(*mem));
    if (!mem) return 1;
    mem->text = buf;
    mem->text_len = len;
    struct side s = {0};
    if (side_connect(&s, NULL) != 0) return 1;
    struct wl_proxy *src = new_source(&s, NULL, mem);
    src_offer(src, "text/plain;charset=utf-8");
    src_offer(src, "text/plain");
    src_offer(src, "UTF8_STRING");
    dev_set_selection(s.device, src);
    while (!g_copy_cancelled && wl_display_dispatch(s.display) != -1)
        ;
    return 0;
}

static int dispatch_side(struct side *s, short revents)
{
    if (revents & (POLLERR | POLLHUP)) return -1;
    if (revents & POLLIN) {
        if (wl_display_dispatch(s->display) == -1) return -1;
    } else if (wl_display_dispatch_pending(s->display) == -1) {
        return -1;
    }
    return 0;
}

/* A new iOS copy (not one the app wrote from the desktop) goes to every side. */
static long g_ios_change_count = -1;

static void ios_check(struct side *a, struct side *b, int force)
{
    long cc = xpb_change_count();
    long seen = g_ios_change_count;
    g_ios_change_count = cc;
    if (!force && (cc == seen || seen == -1)) return;   /* -1: startup, just note it */
    if (xpb_is_from_desktop()) return;
    struct mem_clip *mem = calloc(1, sizeof(*mem));
    if (!mem) return;
    mem->text = xpb_copy_text(&mem->text_len);
    mem->png = xpb_copy_png(&mem->png_len);
    if (!mem->text && !mem->png) { free(mem); return; }  /* never clear the desktop */
    mem->refs = 1;
    LOG("iOS copy: %zu bytes of text, %zu of PNG\n", mem->text_len, mem->png_len);
    set_mem_selection(a, mem);
    if (b) set_mem_selection(b, mem);
    mem_unref(mem);
}

static int run_bridge(const char *a_name, const char *b_name, int ios)
{
    struct side a = {0}, b = {0};
    struct side *pb = b_name ? &b : NULL;
    if (pb) {
        a.other = &b;
        b.other = &a;
    }
    if (side_connect(&a, a_name) != 0 || (pb && side_connect(&b, b_name) != 0)) return 1;
    fprintf(stderr, "xios-clipboard-bridge: %s (%s)%s%s%s%s\n", a.name, a.proto->name,
            pb ? " <-> " : "", pb ? b.name : "", ios ? ", iOS pasteboard" : "",
            pb ? "" : " only");
    /* A's selection arrived while B wasn't up, so it wasn't mirrored. B's was
     * (A was up by then) and wins: it is the nested desktop's own clipboard. */
    if (pb && !b.current && a.current) mirror_to(&b, wl_proxy_get_user_data(a.current));
    /* A fresh desktop inherits the iOS clipboard, unless it already has its own. */
    if (ios) ios_check(&a, pb, !a.current && !(pb && b.current));
    for (;;) {
        if (wl_display_flush(a.display) < 0 && errno != EAGAIN) break;
        if (pb && wl_display_flush(b.display) < 0 && errno != EAGAIN) break;
        struct pollfd fds[2] = {
            { .fd = wl_display_get_fd(a.display), .events = POLLIN },
            { .fd = pb ? wl_display_get_fd(b.display) : -1, .events = POLLIN },
        };
        int n = poll(fds, 2, ios ? 500 : -1);
        if (n < 0) { if (errno == EINTR) continue; break; }
        if (dispatch_side(&a, fds[0].revents) != 0) break;
        if (pb && dispatch_side(&b, fds[1].revents) != 0) break;
        if (ios) ios_check(&a, pb, 0);
    }
    fprintf(stderr, "xios-clipboard-bridge: a compositor went away, exiting\n");
    return 0;
}

int main(int argc, char **argv)
{
    signal(SIGCHLD, SIG_IGN);           /* copy children reap themselves */
    signal(SIGPIPE, SIG_IGN);
    int i = 1, ios = 0;
    if (i < argc && !strcmp(argv[i], "-v")) { g_verbose = 1; i++; }
    if (i < argc && !strcmp(argv[i], "--paste")) { g_reader = 1; return run_paste(); }
    if (i < argc && !strcmp(argv[i], "--copy")) return run_copy();
    if (i < argc && !strcmp(argv[i], "--ios")) { ios = 1; i++; }
    if (argc - i == 2) return run_bridge(argv[i], argv[i + 1], ios);
    if (argc - i == 1 && ios) return run_bridge(argv[i], NULL, 1);
    fprintf(stderr,
            "usage: %s [-v] [--ios] <display-a> [<display-b>]\n"
            "           mirror the clipboard between two displays (both ways), and with\n"
            "           --ios also put iOS copies on them (one display is enough then)\n"
            "       %s --paste    print WAYLAND_DISPLAY's clipboard text\n"
            "       %s --copy     set it from stdin, serve until replaced\n",
            argv[0], argv[0], argv[0]);
    return 2;
}
