/* keyremapd: the Fn layer of KeyRemap.
 *
 *   keyremapd run         the daemon (LaunchDaemon, user mobile): watches the keyboards that have
 *                         an Fn layer in the app's settings and, while the Fn key is held or Fn
 *                         lock is on, puts the layer's pairs on the keyboard as UserKeyMapping
 *   keyremapd status      what the daemon would see: settings and each keyboard's layer
 *   keyremapd install     (root) write the LaunchDaemon and load it (Fn layer switched on)
 *   keyremapd uninstall   (root) unload and remove it (every Fn layer switched off)
 *   keyremapd snapshot    (root, postinst of a fresh install) save iOS's Modifier Keys list as
 *                         it is, before KeyRemap changes it, unless a copy is already saved
 *   keyremapd restore     (root, prerm on removal) put that list back, in the settings and live
 *                         on the connected keyboards, clear the Fn layers, forget the app's
 *                         settings and the saved copy
 *
 * Why a daemon: iOS's keyboard filter (IOHIDFamily IOHIDKeyboardFilter) has Fn layers, but reads
 * them only when the keyboard opens and accepts no new ones afterwards, and has no Fn lock
 * (x11/docs/handoff/keyboard.md item 4). UserKeyMapping is the one list that can change at any
 * time; iOS's own remaps (HIDKeyboardModifierMappingPairs, from Settings and the app) apply
 * before it, so this program sees and matches codes after them. */
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <mach/mach_time.h>
#import <spawn.h>
#import <sys/stat.h>
#import <sys/wait.h>
#import <stdarg.h>
#import <time.h>
#import <unistd.h>
#import "../KRConfig.h"

typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef void (*IOHIDEventSystemClientEventCallback)(void *, void *, IOHIDServiceClientRef, IOHIDEventRef);
extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreateWithType(CFAllocatorRef, int, CFDictionaryRef);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
extern void IOHIDEventSystemClientRegisterEventCallback(IOHIDEventSystemClientRef,
                                                        IOHIDEventSystemClientEventCallback, void *, void *);
extern void IOHIDEventSystemClientScheduleWithRunLoop(IOHIDEventSystemClientRef, CFRunLoopRef, CFStringRef);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef, CFStringRef);
extern Boolean IOHIDServiceClientSetProperty(IOHIDServiceClientRef, CFStringRef, CFTypeRef);
extern uint32_t IOHIDEventGetType(IOHIDEventRef);
extern CFIndex IOHIDEventGetIntegerValue(IOHIDEventRef, uint32_t);
extern CFArrayRef IOHIDEventGetChildren(IOHIDEventRef);
extern IOHIDEventRef IOHIDEventCreateKeyboardEvent(CFAllocatorRef, uint64_t, uint32_t, uint32_t, Boolean, uint32_t);
extern uint64_t IOHIDEventGetSenderID(IOHIDEventRef);
extern void IOHIDEventSetSenderID(IOHIDEventRef, uint64_t);
extern void IOHIDEventSystemClientDispatchEvent(IOHIDEventSystemClientRef, IOHIDEventRef);
#define KB_FIELD(n) ((3 << 16) | (n))

static NSInteger numProp(IOHIDServiceClientRef s, CFStringRef key)
{
    id v = CFBridgingRelease(IOHIDServiceClientCopyProperty(s, key));
    return [v isKindOfClass:NSNumber.class] ? [v integerValue] : -1;
}

static NSString *keyOf(IOHIDServiceClientRef s)
{
    return [NSString stringWithFormat:@"%ld-%ld", (long)numProp(s, CFSTR("ProductID")),
                                                  (long)numProp(s, CFSTR("VendorID"))];
}

/* ---------------------------------------------------------------------------------------- */
/* run                                                                                      */

@interface KRLayer : NSObject
@property (nonatomic) uint64_t fnKey, lockKey;  /* as they arrive, after iOS's pairs */
@property (nonatomic) BOOL fnRemapped;      /* the Fn key arrives through the app's pair */
@property (nonatomic) BOOL sendsGlobe;      /* ... as KR_FN_CODE: Globe is ours to send */
@property (nonatomic) uint64_t globeSender; /* sender of the Globe we hold down, 0 = none */
@property (nonatomic) BOOL fnHasOriginal;   /* its last key-down carried the original event */
@property (nonatomic) double lastSet;       /* when UserKeyMapping was last set, monotonic s */
@property (nonatomic, copy) NSArray *pairs;
@property (nonatomic) BOOL fnDown, locked, applied;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *held;  /* keys down, after remapping */
@property (nonatomic) uintptr_t service;  /* the service last seen: a new one = reconnected */
@end
@implementation KRLayer
@end

static double monotonic(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }

static IOHIDEventSystemClientRef gAdmin, gMonitor;
static NSMutableDictionary<NSString *, KRLayer *> *gLayers;

/* Transitions only (Fn down/up, lock, layer set, reconnects), never other keys: for checking
 * the helper without a debugger. Started over past 64 KB. */
#define KR_LOG "/var/mobile/Library/Logs/keyremapd.log"
static void logf_(const char *fmt, ...) __attribute__((format(printf, 1, 2)));
static void logf_(const char *fmt, ...)
{
    struct stat st;
    FILE *f = fopen(KR_LOG, (stat(KR_LOG, &st) == 0 && st.st_size > 65536) ? "w" : "a");
    if (!f) return;
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);
    char when[32];
    strftime(when, sizeof when, "%Y-%m-%d %H:%M:%S", localtime(&ts.tv_sec));
    fprintf(f, "%s.%03ld ", when, ts.tv_nsec / 1000000);
    va_list ap;
    va_start(ap, fmt);
    vfprintf(f, fmt, ap);
    va_end(ap);
    fputc('\n', f);
    fclose(f);
}

/* Once a keyboard has reconnected, a client created before still finds it and reads its
 * properties, but setting one fails until a new client is made (keyboard.md item 13: the layer
 * was dead after every reconnect, "on 0/1 service(s)" in the log). */
static void renewAdmin(void)
{
    if (gAdmin) CFRelease(gAdmin);
    gAdmin = IOHIDEventSystemClientCreateWithType(NULL, 0, NULL);
}

static BOOL trySetLayer(NSString *key, NSArray *pairs)
{
    if (!gAdmin) return NO;
    NSArray *svcs = CFBridgingRelease(IOHIDEventSystemClientCopyServices(gAdmin));
    int n = 0, ok = 0;
    for (id s in svcs) {
        IOHIDServiceClientRef ref = (__bridge IOHIDServiceClientRef)s;
        if (![keyOf(ref) isEqualToString:key]) continue;
        n++;
        ok += IOHIDServiceClientSetProperty(ref, CFSTR("UserKeyMapping"), (__bridge CFArrayRef)pairs) ? 1 : 0;
    }
    logf_("%s: layer %s (%lu pairs) on %d/%d service(s)", key.UTF8String, pairs.count ? "on" : "off",
          (unsigned long)pairs.count, ok, n);
    return n > 0 && ok == n;
}

static void setLayer(NSString *key, NSArray *pairs)
{
    gLayers[key].lastSet = monotonic();
    if (trySetLayer(key, pairs)) return;
    renewAdmin();
    trySetLayer(key, pairs);
}

/* Hold or release Globe for iOS while a remapped Fn key is held, as if from the same keyboard,
 * so its shortcuts combine with the real keys. Events sent here do not pass the keyboard's
 * filter, so the layer switch does not release them. */
static void sendGlobe(KRLayer *l, uint64_t sender)
{
    BOOL down = sender != 0;
    if (!gAdmin || down == (l.globeSender != 0)) return;
    IOHIDEventRef g = IOHIDEventCreateKeyboardEvent(NULL, mach_absolute_time(), (uint32_t)(KR_GLOBE >> 32),
                                                    (uint32_t)KR_GLOBE, down, 0);
    if (!g) return;
    IOHIDEventSetSenderID(g, down ? sender : l.globeSender);
    IOHIDEventSystemClientDispatchEvent(gAdmin, g);
    CFRelease(g);
    l.globeSender = sender;
}

/* The Fn key as it arrives: KR_FN_CODE when the app gave it that pair (KRConfig.h), Globe with
 * the pair of 0.5.2 and 0.5.3 until the app is opened again. */
static uint64_t arrivingFnKey(NSString *key, uint64_t fnKey)
{
    CFStringRef domain = CFSTR("com.apple.keyboard.preferences");
    CFPreferencesAppSynchronize(domain);
    NSDictionary *map = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("ModifierKeysRemapping"), domain));
    NSArray *pairs = [map isKindOfClass:NSDictionary.class] ? map[key] : nil;
    if (![pairs isKindOfClass:NSArray.class]) return fnKey;
    for (NSDictionary *p in pairs)
        if ([p[@"HIDKeyboardModifierMappingSrc"] isEqual:@(fnKey)] &&
            ([p[@"HIDKeyboardModifierMappingDst"] isEqual:@(KR_FN_CODE)] ||
             [p[@"HIDKeyboardModifierMappingDst"] isEqual:@(KR_GLOBE)]))
            return [p[@"HIDKeyboardModifierMappingDst"] unsignedLongLongValue];
    return fnKey;
}

/* Switch only with no layer key held: a key that went down under one mapping must come up
 * under the same one, or the system keeps it pressed. */
static void update(NSString *key, KRLayer *l)
{
    BOOL want = l.fnDown != l.locked;
    if (want == l.applied) return;
    for (NSNumber *c in l.held) {
        if (c.unsignedLongLongValue == l.fnKey) continue;
        for (NSDictionary *p in l.pairs)
            if ([p[@"HIDKeyboardModifierMappingSrc"] isEqual:c] || [p[@"HIDKeyboardModifierMappingDst"] isEqual:c])
                return;  /* again at its key-up */
    }
    setLayer(key, want ? l.pairs : @[]);
    l.applied = want;
}

static void loadConfig(void)
{
    CFPreferencesAppSynchronize(CFSTR(KR_DOMAIN));
    NSDictionary *all = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR(KR_FN_LAYERS), CFSTR(KR_DOMAIN)));
    if (![all isKindOfClass:NSDictionary.class]) all = @{};
    NSMutableDictionary *next = [NSMutableDictionary dictionary];
    for (NSString *key in all) {
        NSDictionary *c = all[key];
        if (![c isKindOfClass:NSDictionary.class] || ![c[@KR_FN_ENABLED] boolValue]) continue;
        KRLayer *l = gLayers[key] ?: [KRLayer new];
        uint64_t fnKey = arrivingFnKey(key, [c[@KR_FN_KEY] unsignedLongLongValue] ?: KR_GLOBE);
        l.fnRemapped = fnKey != ([c[@KR_FN_KEY] unsignedLongLongValue] ?: KR_GLOBE);
        l.sendsGlobe = fnKey == KR_FN_CODE;
        if (fnKey != l.fnKey) sendGlobe(l, 0);
        if (fnKey != l.fnKey) l.fnDown = NO;  /* the old code's key-up would no longer count */
        l.fnKey = fnKey;
        l.lockKey = [c[@KR_FN_LOCK_KEY] unsignedLongLongValue] ?: KR_ESC;
        NSArray *pairs = [c[@KR_FN_PAIRS] isKindOfClass:NSArray.class] ? c[@KR_FN_PAIRS] : @[];
        BOOL changed = ![pairs isEqualToArray:l.pairs ?: @[]];
        l.pairs = pairs;
        if (!l.held) l.held = [NSMutableSet set];
        next[key] = l;
        if (changed && l.applied) setLayer(key, l.pairs);
    }
    for (NSString *key in gLayers)  /* switched off in the app */
        if (!next[key]) {
            sendGlobe(gLayers[key], 0);
            if (gLayers[key].applied) setLayer(key, @[]);
        }
    gLayers = next;
    logf_("settings: %lu keyboard(s) with an Fn layer", (unsigned long)gLayers.count);
    for (NSString *key in gLayers)
        logf_("%s: Fn arrives as 0x%llx", key.UTF8String, gLayers[key].fnKey);
}

/* Setting UserKeyMapping makes iOS's keyboard filter send a key-up for every remapped key that
 * is held (IOHIDKeyboardFilter resetModifiedKeyState), so a remapped Fn key seems to be let go
 * the moment its layer goes on. The real key-up still comes later. A real event of a remapped
 * key has the original event as a child, the filter's own has none; if children do not reach
 * this client (the key-down had none either), go by time. */
static BOOL isFilterKeyUp(KRLayer *l, BOOL hasOriginal)
{
    if (!l.fnRemapped || !l.fnDown) return NO;
    return l.fnHasOriginal ? !hasOriginal : monotonic() - l.lastSet < 0.05;
}

static void onEvent(void *target, void *refcon, IOHIDServiceClientRef sender, IOHIDEventRef e)
{
    if (!sender || IOHIDEventGetType(e) != 3) return;
    NSString *key = keyOf(sender);
    KRLayer *l = gLayers[key];
    if (!l) return;
    uint64_t code = KR_CODE(IOHIDEventGetIntegerValue(e, KB_FIELD(0)), IOHIDEventGetIntegerValue(e, KB_FIELD(1)));
    BOOL down = IOHIDEventGetIntegerValue(e, KB_FIELD(2)) != 0;
    if ((uintptr_t)sender != l.service) {
        /* First event, or the keyboard reconnected: its UserKeyMapping starts empty. */
        if (l.service) logf_("%s: new service (reconnected)", key.UTF8String);
        l.service = (uintptr_t)sender;
        l.fnDown = NO;
        [l.held removeAllObjects];
        renewAdmin();
        sendGlobe(l, 0);
        if (l.applied) { l.applied = NO; update(key, l); }
    }
    if (code == l.fnKey) {
        CFArrayRef children = IOHIDEventGetChildren(e);
        BOOL hasOriginal = children && CFArrayGetCount(children) > 0;
        if (down) l.fnHasOriginal = hasOriginal;
        else if (isFilterKeyUp(l, hasOriginal)) {
            logf_("%s: Fn still held, ignored iOS's own key-up (by %s)", key.UTF8String,
                  l.fnHasOriginal ? "event" : "time");
            return;
        }
    }
    if (down) [l.held addObject:@(code)];
    else [l.held removeObject:@(code)];
    if (code == l.fnKey) {
        if (l.fnDown != down) logf_("%s: Fn %s", key.UTF8String, down ? "down" : "up");
        l.fnDown = down;
        if (l.sendsGlobe) sendGlobe(l, down ? IOHIDEventGetSenderID(e) : 0);
    } else if (code == l.lockKey && down && l.fnDown) {
        l.locked = !l.locked;
        logf_("%s: Fn lock %s", key.UTF8String, l.locked ? "on" : "off");
    }
    update(key, l);
}

/* The app changed the settings, or cleared UserKeyMapping while recording a key: put the
 * current state back. */
static void onChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info)
{
    loadConfig();
    for (NSString *key in gLayers) {
        KRLayer *l = gLayers[key];
        setLayer(key, l.applied ? l.pairs : @[]);
        update(key, l);
    }
}

static int runDaemon(void)
{
    gAdmin = IOHIDEventSystemClientCreateWithType(NULL, 0, NULL);
    gMonitor = IOHIDEventSystemClientCreateWithType(NULL, 1, NULL);
    if (!gAdmin || !gMonitor) { NSLog(@"keyremapd: no HID event system client"); return 1; }
    gLayers = [NSMutableDictionary dictionary];
    logf_("started (pid %d)", getpid());
    loadConfig();
    for (NSString *key in gLayers) setLayer(key, @[]);  /* nothing left from a previous run */
    /* No IOHIDEventSystemClientSetMatching: 0.2.0 called it with an empty dictionary and its
     * Fn layer never switched (suspected: no events at all; to confirm in the log). The probe,
     * without it, got every event. Reconnects are noticed in onEvent. */
    IOHIDEventSystemClientRegisterEventCallback(gMonitor, onEvent, NULL, NULL);
    IOHIDEventSystemClientScheduleWithRunLoop(gMonitor, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, onChanged,
                                    CFSTR(KR_CHANGED_NOTIFICATION), NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFRunLoopRun();
    return 0;
}

/* ---------------------------------------------------------------------------------------- */
/* install / uninstall (root)                                                               */

static int launchctl(NSArray<NSString *> *args)
{
    NSMutableArray *all = [@[@"/var/jb/usr/bin/launchctl"] mutableCopy];
    [all addObjectsFromArray:args];
    char *argv[all.count + 1];
    for (NSUInteger i = 0; i < all.count; i++) argv[i] = (char *)[all[i] UTF8String];
    argv[all.count] = NULL;
    pid_t pid;
    int status = 0;
    if (posix_spawn(&pid, argv[0], NULL, NULL, argv, NULL) != 0) return -1;
    waitpid(pid, &status, 0);
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

/* The binary belongs to the package (com.pe13.keyremap); only the LaunchDaemon is added and
 * removed here. */
static int uninstall(void)
{
    launchctl(@[@"bootout", @"system/" KR_HELPER_LABEL]);
    [NSFileManager.defaultManager removeItemAtPath:@KR_HELPER_PLIST error:nil];
    return 0;
}

static int install(void)
{
    if (getuid() != 0) { fprintf(stderr, "install needs root\n"); return 1; }
    if (access("/var/jb/usr/bin/launchctl", X_OK) != 0) { fprintf(stderr, "no launchctl in /var/jb\n"); return 2; }
    uninstall();
    NSError *err = nil;
    NSDictionary *plist = @{
        @"Label": @KR_HELPER_LABEL,
        @"ProgramArguments": @[@KR_HELPER_PATH, @"run"],
        @"UserName": @"mobile",
        @"RunAtLoad": @YES,
        @"KeepAlive": @YES,
        @"ProcessType": @"Interactive",  /* key latency: the layer must switch before the next key */
    };
    if (![plist writeToURL:[NSURL fileURLWithPath:@KR_HELPER_PLIST] error:&err]) {
        fprintf(stderr, "plist: %s\n", err.localizedDescription.UTF8String);
        return 4;
    }
    chown(KR_HELPER_PLIST, 0, 0);
    chmod(KR_HELPER_PLIST, 0644);
    int rc = launchctl(@[@"bootstrap", @"system", @KR_HELPER_PLIST]);
    return rc == 0 ? 0 : 5;
}

/* ---------------------------------------------------------------------------------------- */
/* snapshot / restore (root, from the package scripts)                                      */

#define IOS_DOMAIN CFSTR("com.apple.keyboard.preferences")
#define IOS_KEY CFSTR("ModifierKeysRemapping")

/* The preferences are mobile's: dpkg runs the scripts as root, so act as mobile from here on
 * (cfprefsd serves the calling user's domains). The HID calls need only the entitlements. */
static BOOL becomeMobile(void)
{
    if (getuid() != 0 && getuid() != 501) { fprintf(stderr, "needs root or mobile\n"); return NO; }
    if (getuid() == 0 && (setgid(501) != 0 || setuid(501) != 0)) { perror("setuid"); return NO; }
    setenv("HOME", "/var/mobile", 1);
    setenv("CFFIXED_USER_HOME", "/var/mobile", 1);
    return YES;
}

static int snapshot(void)
{
    if (!becomeMobile()) return 1;
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm fileExistsAtPath:@KR_ORIGINAL_PATH]) {
        printf("keyremapd: original keyboard remaps already saved\n");
        return 0;
    }
    CFPreferencesAppSynchronize(IOS_DOMAIN);
    id map = CFBridgingRelease(CFPreferencesCopyAppValue(IOS_KEY, IOS_DOMAIN));
    NSDictionary *saved = [map isKindOfClass:NSDictionary.class] ? @{ @"ModifierKeysRemapping": map } : @{};
    [fm createDirectoryAtPath:@KR_ORIGINAL_PATH.stringByDeletingLastPathComponent
  withIntermediateDirectories:YES attributes:nil error:nil];
    NSError *err = nil;
    if (![saved writeToURL:[NSURL fileURLWithPath:@KR_ORIGINAL_PATH] error:&err]) {
        fprintf(stderr, "keyremapd: could not save the original remaps: %s\n", err.localizedDescription.UTF8String);
        return 3;
    }
    printf("keyremapd: saved the original keyboard remaps (%lu keyboard(s))\n",
           (unsigned long)[saved[@"ModifierKeysRemapping"] count]);
    return 0;
}

static int restore(void)
{
    if (!becomeMobile()) return 1;
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:@KR_ORIGINAL_PATH];
    if (!saved) {
        printf("keyremapd: no saved original remaps, keyboard settings left as they are\n");
        return 0;
    }
    NSDictionary *map = [saved[@"ModifierKeysRemapping"] isKindOfClass:NSDictionary.class]
                            ? saved[@"ModifierKeysRemapping"] : nil;
    CFPreferencesSetAppValue(IOS_KEY, (__bridge CFDictionaryRef)map, IOS_DOMAIN);  /* NULL removes it */
    if (!CFPreferencesAppSynchronize(IOS_DOMAIN)) {
        fprintf(stderr, "keyremapd: could not write com.apple.keyboard.preferences\n");
        return 3;
    }
    /* iOS applies the list only when a keyboard connects: set it live too, and drop any layer. */
    IOHIDEventSystemClientRef admin = IOHIDEventSystemClientCreateWithType(NULL, 0, NULL);
    NSArray *svcs = admin ? CFBridgingRelease(IOHIDEventSystemClientCopyServices(admin)) : @[];
    int live = 0;
    for (id s in svcs) {
        IOHIDServiceClientRef ref = (__bridge IOHIDServiceClientRef)s;
        if (numProp(ref, CFSTR("VendorID")) <= 0 || numProp(ref, CFSTR("ProductID")) <= 0) continue;
        id now = CFBridgingRelease(IOHIDServiceClientCopyProperty(ref, CFSTR("HIDKeyboardModifierMappingPairs")));
        id mine = CFBridgingRelease(IOHIDServiceClientCopyProperty(ref, CFSTR("UserKeyMapping")));
        NSArray *want = [map[keyOf(ref)] isKindOfClass:NSArray.class] ? map[keyOf(ref)] : @[];
        if (!now && !mine && !want.count) continue;  /* not a keyboard we touched */
        IOHIDServiceClientSetProperty(ref, CFSTR("HIDKeyboardModifierMappingPairs"), (__bridge CFArrayRef)want);
        IOHIDServiceClientSetProperty(ref, CFSTR("UserKeyMapping"), (__bridge CFArrayRef)@[]);
        live++;
    }
    /* The app's settings would otherwise come back on a reinstall with layers marked on and no
     * daemon, and with copies of remaps from before. */
    for (NSString *k in @[@KR_FN_LAYERS, @"DisabledKeyboards"])
        CFPreferencesSetAppValue((__bridge CFStringRef)k, NULL, CFSTR(KR_DOMAIN));
    CFPreferencesAppSynchronize(CFSTR(KR_DOMAIN));
    [NSFileManager.defaultManager removeItemAtPath:@KR_ORIGINAL_PATH.stringByDeletingLastPathComponent error:nil];
    printf("keyremapd: restored the original keyboard remaps (%lu keyboard(s); %d keyboard service(s) updated now)\n",
           (unsigned long)map.count, live);
    return 0;
}

/* What the daemon would see: its settings and each keyboard's UserKeyMapping. */
static int status(void)
{
    gAdmin = IOHIDEventSystemClientCreateWithType(NULL, 0, NULL);
    gLayers = [NSMutableDictionary dictionary];
    loadConfig();
    for (NSString *key in gLayers) {
        KRLayer *l = gLayers[key];
        printf("layer %s: fn 0x%llx lock 0x%llx, %lu pairs\n", key.UTF8String, l.fnKey, l.lockKey,
               (unsigned long)l.pairs.count);
    }
    NSArray *svcs = gAdmin ? CFBridgingRelease(IOHIDEventSystemClientCopyServices(gAdmin)) : @[];
    for (id s in svcs) {
        IOHIDServiceClientRef ref = (__bridge IOHIDServiceClientRef)s;
        if (!gLayers[keyOf(ref)]) continue;
        id m = CFBridgingRelease(IOHIDServiceClientCopyProperty(ref, CFSTR("UserKeyMapping")));
        printf("keyboard %s UserKeyMapping: %lu pairs\n", keyOf(ref).UTF8String,
               (unsigned long)([m isKindOfClass:NSArray.class] ? [m count] : 0));
    }
    return 0;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc >= 2 && !strcmp(argv[1], "run")) return runDaemon();
        if (argc >= 2 && !strcmp(argv[1], "status")) return status();
        if (argc >= 3 && !strcmp(argv[1], "layer")) {  /* debugging: layer on|off by hand */
            gAdmin = IOHIDEventSystemClientCreateWithType(NULL, 0, NULL);
            gLayers = [NSMutableDictionary dictionary];
            loadConfig();
            for (NSString *key in gLayers) setLayer(key, !strcmp(argv[2], "on") ? gLayers[key].pairs : @[]);
            return status();
        }
        if (argc >= 2 && !strcmp(argv[1], "install")) return install();
        if (argc >= 2 && !strcmp(argv[1], "uninstall")) return getuid() == 0 ? uninstall() : 1;
        if (argc >= 2 && !strcmp(argv[1], "snapshot")) return snapshot();
        if (argc >= 2 && !strcmp(argv[1], "restore")) return restore();
        fprintf(stderr, "usage: keyremapd run | status | install | uninstall | snapshot | restore\n");
        return 2;
    }
}
