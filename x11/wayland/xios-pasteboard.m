/*
 * The iOS side of xios-clipboard-bridge --ios: read the general pasteboard.
 *
 * The Xios app can't do this itself: on iPadOS 16 UIKit stages another app's copy
 * in the reader's container tmp, the app's sandbox refuses that write, and the read
 * returns nil (after an "Allow Paste" prompt). This runs in the unsandboxed bridge,
 * signed with com.apple.Pasteboard.paste-unchecked (no prompt) and
 * com.apple.Pasteboard.background-access (see xios-clipboard-bridge-ent.xml), the
 * same pair that fixed pbpaste.
 *
 * No retain/release calls, so it builds the same with or without ARC.
 */
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <stdlib.h>
#include <string.h>
#include "xios-pasteboard.h"

static void *copy_bytes(NSData *data, size_t *len)
{
    if (!data || data.length == 0) return NULL;
    void *buf = malloc(data.length + 1);
    if (!buf) return NULL;
    memcpy(buf, data.bytes, data.length);
    ((char *)buf)[data.length] = 0;
    *len = data.length;
    return buf;
}

long xpb_change_count(void)
{
    @autoreleasepool {
        /* The bridge's own loop is poll(), so the main run loop never runs and
         * UIPasteboard never hears that the pasteboard changed: its changeCount
         * stays at the first value. Let pending notifications in first. */
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0, true);
        return (long)[UIPasteboard generalPasteboard].changeCount;
    }
}

int xpb_is_from_desktop(void)
{
    @autoreleasepool {
        return [[UIPasteboard generalPasteboard]
                   containsPasteboardTypes:@[ @XPB_FROM_DESKTOP_TYPE ]] ? 1 : 0;
    }
}

char *xpb_copy_text(size_t *len)
{
    @autoreleasepool {
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        NSString *s = pb.hasStrings ? pb.string : nil;
        if (!s && pb.hasURLs) s = pb.URL.absoluteString;
        return copy_bytes([s dataUsingEncoding:NSUTF8StringEncoding], len);
    }
}

void *xpb_copy_png(size_t *len)
{
    @autoreleasepool {
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        if (!pb.hasImages) return NULL;
        NSData *png = [pb dataForPasteboardType:@"public.png"];
        if (!png) png = UIImagePNGRepresentation(pb.image);
        return copy_bytes(png, len);
    }
}
