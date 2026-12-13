/* wifi-scan-error: what MobileWiFi passes as the error argument of the
 * WiFiDeviceClientScanAsync callback. The community header (gist davidmurray/5007313) types
 * it as a pointer to a CFErrorRef, and wifi-bt.c and xios-nm-bridge took it as a CFErrorRef;
 * xios-nm-bridge then crashed in CFErrorGetCode on 0x10 and 0xe00002eb (five crash reports,
 * 2026-12-10 to 12-13, all on a failed periodic scan).
 *
 *   wifi-scan-error [N [MS]]  start N scans (default 6) on one client, MS milliseconds
 *                          apart (default 0), without waiting for the results, run the
 *                          loop up to 30 s after the last, and print each callback's raw
 *                          error argument (never dereferenced), whether it is a heap pointer
 *                          (malloc_zone_from_ptr; a CFError would be one) and the result count.
 *                          The client library refuses a call less than 0.1 s after the
 *                          previous one (it logs "rejecting") and never calls back for it.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 wifi-scan-error.c -framework CoreFoundation -o wifi-scan-error
 *        ldid -Swifi-bt-ent.xml wifi-scan-error
 * Run as mobile from /var/jb/var/mobile/tmp. Prints no network names. */
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <malloc/malloc.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef const void *WiFiManagerRef, *WiFiDeviceClientRef;
/* The error slot is declared as a pointer-sized integer so the raw register is printed. */
typedef void (*ScanCB)(WiFiDeviceClientRef, CFArrayRef, uintptr_t, void *);

static void *mw;
static int want, got;

static void *sym(const char *n)
{
    void *p = dlsym(mw, n);
    if (!p) { printf("%s: missing\n", n); exit(1); }
    return p;
}

static void scan_cb(WiFiDeviceClientRef d, CFArrayRef res, uintptr_t err, void *ctx)
{
    (void)d; (void)ctx;
    got++;
    printf("callback %d: error raw 0x%lx (int %d), heap pointer: %s, results %ld\n", got,
           (unsigned long)err, (int)err, err && malloc_zone_from_ptr((void *)err) ? "yes" : "no",
           res ? (long)CFArrayGetCount(res) : -1L);
    if (got >= want) CFRunLoopStop(CFRunLoopGetCurrent());
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    want = argc > 1 ? atoi(argv[1]) : 6;
    int gap_ms = argc > 2 ? atoi(argv[2]) : 0;
    if (want < 1) want = 1;
    mw = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_NOW);
    if (!mw) { printf("dlopen MobileWiFi: %s\n", dlerror()); return 1; }
    WiFiManagerRef (*create)(CFAllocatorRef, int) = sym("WiFiManagerClientCreate");
    void (*sched)(WiFiManagerRef, CFRunLoopRef, CFStringRef) = sym("WiFiManagerClientScheduleWithRunLoop");
    CFArrayRef (*devs)(WiFiManagerRef) = sym("WiFiManagerClientCopyDevices");
    void (*scan)(WiFiDeviceClientRef, CFDictionaryRef, ScanCB, uint32_t) = sym("WiFiDeviceClientScanAsync");

    WiFiManagerRef m = create(kCFAllocatorDefault, 0);
    if (!m) { printf("WiFiManagerClientCreate -> NULL\n"); return 1; }
    sched(m, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    CFArrayRef a = devs(m);
    if (!a || CFArrayGetCount(a) == 0) { printf("no Wi-Fi device\n"); return 1; }
    WiFiDeviceClientRef d = CFArrayGetValueAtIndex(a, 0);

    CFDictionaryRef opts = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
    for (int i = 0; i < want; i++) {
        scan(d, opts, scan_cb, 0);
        if (gap_ms > 0 && i + 1 < want) CFRunLoopRunInMode(kCFRunLoopDefaultMode, gap_ms / 1000.0, false);
    }
    printf("started %d scans, %d ms apart\n", want, gap_ms);
    CFAbsoluteTime end = CFAbsoluteTimeGetCurrent() + 30;
    while (got < want && CFAbsoluteTimeGetCurrent() < end)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1.0, false);
    printf("callbacks: %d of %d\n", got, want);
    return 0;
}
