/* hid-keys: what a hardware keyboard sends on iOS, and whether iOS's per-keyboard key remapping
 * (the mechanism behind Settings > Keyboard > Hardware Keyboard > Modifier Keys) also remaps
 * keys that are not modifiers. Written for niri-noctalia.md questions 58 and 59: a Logitech
 * keyboard whose Esc and Canc positions carry iOS Home and Lock keys, with Globe remapped to Esc.
 *
 *   hid-keys list                 keyboard services: vendor, product, transport, and the
 *                                 remap properties iOS set on them
 *   hid-keys watch SECONDS        print every keyboard event (usage page, usage, down/up) as
 *                                 the event system delivers it, after the service's remapping
 *                                 (text keys without their code), and the active iOS keyboard
 *                                 (KeyboardLastUsed) each time it changes
 *   hid-keys map VENDOR SRC=DST.. set UserKeyMapping on that vendor's keyboard services
 *                                 (SRC and DST as page<<32|usage, hex: 0xC00000223=0x700000029)
 *   hid-keys unmap VENDOR         set an empty UserKeyMapping again
 *   hid-keys prefmap KEY SRC=DST.. write the pairs as Settings' ModifierKeysRemapping[KEY]
 *                                 (KEY "<product>-<vendor>"; no pairs removes the entry)
 *
 * Settings' own remap is stored in com.apple.keyboard.preferences, ModifierKeysRemapping,
 * keyed "<product>-<vendor>", as HIDKeyboardModifierMappingSrc/Dst pairs in the same encoding
 * (Globe 0xC0000029D -> Escape 0x700000029 on the owner's iPad, 2026-12-11).
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 hid-keys.c -framework CoreFoundation -framework IOKit -o hid-keys
 *        ldid -Shid-keys-ent.xml hid-keys     (run as root)
 * The IOHIDEventSystemClient calls are private (exported by IOKit, no header in the SDK); the
 * prototypes are the ones sysmon-darwin.c uses, plus the event-callback ones from Apple's
 * open-source IOHIDFamily (IOHIDEventSystemClient.h, IOHIDServiceClient.h). */
#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef void (*IOHIDEventSystemClientEventCallback)(void *target, void *refcon,
                                                    IOHIDServiceClientRef sender,
                                                    IOHIDEventRef event);

enum { kClientTypeAdmin = 0, kClientTypeMonitor = 1 };
enum { kIOHIDEventTypeKeyboard = 3 };
#define FIELD(type, n) (((type) << 16) | (n))

extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreateWithType(CFAllocatorRef, int,
                                                                      CFDictionaryRef);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
extern void IOHIDEventSystemClientRegisterEventCallback(IOHIDEventSystemClientRef,
                                                        IOHIDEventSystemClientEventCallback,
                                                        void *, void *);
extern void IOHIDEventSystemClientScheduleWithRunLoop(IOHIDEventSystemClientRef, CFRunLoopRef,
                                                      CFStringRef);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef, CFStringRef);
extern Boolean IOHIDServiceClientSetProperty(IOHIDServiceClientRef, CFStringRef, CFTypeRef);
extern uint32_t IOHIDEventGetType(IOHIDEventRef);
extern CFIndex IOHIDEventGetIntegerValue(IOHIDEventRef, uint32_t);

static long num_prop(IOHIDServiceClientRef s, const char *key)
{
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFTypeRef v = IOHIDServiceClientCopyProperty(s, k);
    CFRelease(k);
    long n = -1;
    if (v && CFGetTypeID(v) == CFNumberGetTypeID()) CFNumberGetValue(v, kCFNumberLongType, &n);
    if (v) CFRelease(v);
    return n;
}

static void str_prop(IOHIDServiceClientRef s, const char *key, char *buf, size_t n)
{
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFTypeRef v = IOHIDServiceClientCopyProperty(s, k);
    CFRelease(k);
    buf[0] = 0;
    if (v && CFGetTypeID(v) == CFStringGetTypeID()) CFStringGetCString(v, buf, n, kCFStringEncodingUTF8);
    if (v) CFRelease(v);
}

static void show_prop(IOHIDServiceClientRef s, const char *key)
{
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFTypeRef v = IOHIDServiceClientCopyProperty(s, k);
    CFRelease(k);
    if (!v) { printf("    %s: (none)\n", key); return; }
    CFStringRef d = CFCopyDescription(v);
    char buf[4096];
    CFStringGetCString(d, buf, sizeof buf, kCFStringEncodingUTF8);
    printf("    %s: %s\n", key, buf);
    CFRelease(d);
    CFRelease(v);
}

static int is_keyboard(IOHIDServiceClientRef s)
{
    long page = num_prop(s, "PrimaryUsagePage"), usage = num_prop(s, "PrimaryUsage");
    return (page == 1 && usage == 6) || (page == 0x0C && usage == 1);  /* keyboard, consumer */
}

static void svc_line(IOHIDServiceClientRef s)
{
    char product[256], transport[64];
    str_prop(s, "Product", product, sizeof product);
    str_prop(s, "Transport", transport, sizeof transport);
    printf("service vendor=%ld product=%ld (0x%lx) usage=%ld/%ld transport=%s name=\"%s\"\n",
           num_prop(s, "VendorID"), num_prop(s, "ProductID"), num_prop(s, "ProductID"),
           num_prop(s, "PrimaryUsagePage"), num_prop(s, "PrimaryUsage"), transport, product);
}

static void on_event(void *target, void *refcon, IOHIDServiceClientRef sender, IOHIDEventRef e)
{
    (void)target; (void)refcon;
    if (IOHIDEventGetType(e) != kIOHIDEventTypeKeyboard) return;
    long page = IOHIDEventGetIntegerValue(e, FIELD(kIOHIDEventTypeKeyboard, 0));
    long usage = IOHIDEventGetIntegerValue(e, FIELD(kIOHIDEventTypeKeyboard, 1));
    long down = IOHIDEventGetIntegerValue(e, FIELD(kIOHIDEventTypeKeyboard, 2));
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    /* Privacy: letters, digits, Return..Space and punctuation (keyboard page 0x04-0x38) are
     * logged without their usage, so the log can't hold what was typed. */
    if (page == 7 && usage >= 0x04 && usage <= 0x38 && usage != 0x29) {  /* Esc shown */
        printf("%ld.%03ld key (text key) %s\n", (long)ts.tv_sec, ts.tv_nsec / 1000000,
               down ? "down" : "up");
    } else {
        printf("%ld.%03ld key page=0x%lx usage=0x%lx code=0x%lx%08lx %s vendor=%ld product=%ld\n",
               (long)ts.tv_sec, ts.tv_nsec / 1000000, page, usage, page, usage,
               down ? "down" : "up", sender ? num_prop(sender, "VendorID") : -1,
               sender ? num_prop(sender, "ProductID") : -1);
    }
    fflush(stdout);
}

/* The active iOS keyboard (input mode) as cfprefsd has it for mobile, printed when it changes. */
static char last_kb[256];
static void poll_layout(CFRunLoopTimerRef t, void *info)
{
    (void)t; (void)info;
    CFPropertyListRef v = CFPreferencesCopyValue(CFSTR("KeyboardLastUsed"),
                                                 CFSTR("com.apple.keyboard.preferences"),
                                                 CFSTR("mobile"), kCFPreferencesAnyHost);
    char buf[256] = "(none)";
    if (v && CFGetTypeID(v) == CFStringGetTypeID()) CFStringGetCString(v, buf, sizeof buf, kCFStringEncodingUTF8);
    if (v) CFRelease(v);
    if (strcmp(buf, last_kb)) {
        printf("%ld layout KeyboardLastUsed=%s\n", (long)time(NULL), buf);
        fflush(stdout);
        snprintf(last_kb, sizeof last_kb, "%s", buf);
    }
}

static CFNumberRef num(long long v) { return CFNumberCreate(NULL, kCFNumberLongLongType, &v); }

/* UserKeyMapping: an array of {HIDKeyboardModifierMappingSrc, HIDKeyboardModifierMappingDst}. */
static CFArrayRef mapping(int n, char **pairs)
{
    CFMutableArrayRef a = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (int i = 0; i < n; i++) {
        char *eq = strchr(pairs[i], '=');
        if (!eq) { fprintf(stderr, "bad pair %s (want SRC=DST)\n", pairs[i]); exit(2); }
        long long src = strtoll(pairs[i], NULL, 0), dst = strtoll(eq + 1, NULL, 0);
        CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                             &kCFTypeDictionaryValueCallBacks);
        CFNumberRef s = num(src), t = num(dst);
        CFDictionarySetValue(d, CFSTR("HIDKeyboardModifierMappingSrc"), s);
        CFDictionarySetValue(d, CFSTR("HIDKeyboardModifierMappingDst"), t);
        CFArrayAppendValue(a, d);
        CFRelease(s); CFRelease(t); CFRelease(d);
        printf("pair 0x%llx -> 0x%llx\n", src, dst);
    }
    return a;
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        fprintf(stderr, "usage: hid-keys list | watch SECONDS | map VENDOR SRC=DST... | unmap VENDOR | prefmap KEY [SRC=DST...]\n");
        return 2;
    }
    /* prefmap KEY SRC=DST...: replace ModifierKeysRemapping[KEY] ("<product>-<vendor>") in
     * com.apple.keyboard.preferences for user mobile with these pairs, through cfprefsd (what
     * Settings > Modifier Keys writes); `prefmap KEY` with no pairs removes the entry. */
    if (!strcmp(argv[1], "prefmap") && argc >= 3) {
        CFStringRef app = CFSTR("com.apple.keyboard.preferences"), key = CFSTR("ModifierKeysRemapping");
        CFPropertyListRef old = CFPreferencesCopyValue(key, app, CFSTR("mobile"), kCFPreferencesAnyHost);
        CFMutableDictionaryRef d =
            (old && CFGetTypeID(old) == CFDictionaryGetTypeID())
                ? CFDictionaryCreateMutableCopy(NULL, 0, old)
                : CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                            &kCFTypeDictionaryValueCallBacks);
        if (old) CFRelease(old);
        CFStringRef k = CFStringCreateWithCString(NULL, argv[2], kCFStringEncodingUTF8);
        if (argc > 3) CFDictionarySetValue(d, k, mapping(argc - 3, argv + 3));
        else CFDictionaryRemoveValue(d, k);
        CFPreferencesSetValue(key, d, app, CFSTR("mobile"), kCFPreferencesAnyHost);
        Boolean ok = CFPreferencesSynchronize(app, CFSTR("mobile"), kCFPreferencesAnyHost);
        CFStringRef desc = CFCopyDescription(d);
        char buf[4096];
        CFStringGetCString(desc, buf, sizeof buf, kCFStringEncodingUTF8);
        printf("synchronize %s; ModifierKeysRemapping now %s\n", ok ? "ok" : "FAILED", buf);
        return ok ? 0 : 1;
    }
    int admin = !strcmp(argv[1], "map") || !strcmp(argv[1], "unmap");
    IOHIDEventSystemClientRef c =
        IOHIDEventSystemClientCreateWithType(NULL, admin ? kClientTypeAdmin : kClientTypeMonitor, NULL);
    if (!c) { printf("no event system client (entitlements?)\n"); return 1; }

    CFArrayRef svcs = IOHIDEventSystemClientCopyServices(c);
    CFIndex ns = svcs ? CFArrayGetCount(svcs) : 0;

    if (!strcmp(argv[1], "list")) {
        for (CFIndex i = 0; i < ns; i++) {
            IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(svcs, i);
            if (!is_keyboard(s) && num_prop(s, "VendorID") != 1133) continue;
            svc_line(s);
            show_prop(s, "HIDKeyboardModifierMappingPairs");
            show_prop(s, "UserKeyMapping");
            if (getenv("HK_ALL")) { show_prop(s, "DeviceUsagePairs"); show_prop(s, "Built-In"); }
        }
        printf("%ld services in all\n", (long)ns);
        return 0;
    }
    if (!strcmp(argv[1], "watch") && argc == 3) {
        IOHIDEventSystemClientRegisterEventCallback(c, on_event, NULL, NULL);
        IOHIDEventSystemClientScheduleWithRunLoop(c, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        CFRunLoopTimerRef timer = CFRunLoopTimerCreate(NULL, CFAbsoluteTimeGetCurrent(), 1.0, 0, 0,
                                                       poll_layout, NULL);
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, kCFRunLoopDefaultMode);
        printf("watching keyboard events for %s s\n", argv[2]);
        fflush(stdout);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, atof(argv[2]), false);
        printf("done\n");
        return 0;
    }
    if ((!strcmp(argv[1], "map") && argc >= 4) || (!strcmp(argv[1], "unmap") && argc == 3)) {
        long vendor = strtol(argv[2], NULL, 0);
        CFArrayRef m = mapping(!strcmp(argv[1], "map") ? argc - 3 : 0, argv + 3);
        int done = 0;
        for (CFIndex i = 0; i < ns; i++) {
            IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(svcs, i);
            if (num_prop(s, "VendorID") != vendor) continue;
            svc_line(s);
            /* HK_PROP=HIDKeyboardModifierMappingPairs sets the list iOS itself applies. */
            const char *prop = getenv("HK_PROP") ? getenv("HK_PROP") : "UserKeyMapping";
            CFStringRef pk = CFStringCreateWithCString(NULL, prop, kCFStringEncodingUTF8);
            printf("    set %s: %s\n", prop, IOHIDServiceClientSetProperty(s, pk, m) ? "ok" : "refused");
            CFRelease(pk);
            show_prop(s, prop);
            done++;
        }
        printf("%d service(s) of vendor %ld\n", done, vendor);
        return done ? 0 : 1;
    }
    fprintf(stderr, "bad arguments\n");
    return 2;
}
