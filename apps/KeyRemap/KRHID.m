#import "KRHID.h"
#import "KRConfig.h"

/* Private IOKit calls (exported, no SDK header). Prototypes from Apple's open-source
 * IOHIDFamily (IOHIDEventSystemClient.h, IOHIDServiceClient.h); the same ones are exercised by
 * x11/linux-build/probes-ios-platform/hid-keys.c. */
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef void (*IOHIDEventSystemClientEventCallback)(void *target, void *refcon,
                                                    IOHIDServiceClientRef sender, IOHIDEventRef event);
extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreateWithType(CFAllocatorRef, int, CFDictionaryRef);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
extern void IOHIDEventSystemClientRegisterEventCallback(IOHIDEventSystemClientRef,
                                                        IOHIDEventSystemClientEventCallback, void *, void *);
extern void IOHIDEventSystemClientUnregisterEventCallback(IOHIDEventSystemClientRef,
                                                          IOHIDEventSystemClientEventCallback, void *, void *);
extern void IOHIDEventSystemClientScheduleWithRunLoop(IOHIDEventSystemClientRef, CFRunLoopRef, CFStringRef);
extern void IOHIDEventSystemClientUnscheduleWithRunLoop(IOHIDEventSystemClientRef, CFRunLoopRef, CFStringRef);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef, CFStringRef);
extern Boolean IOHIDServiceClientSetProperty(IOHIDServiceClientRef, CFStringRef, CFTypeRef);
extern uint32_t IOHIDEventGetType(IOHIDEventRef);
extern CFIndex IOHIDEventGetIntegerValue(IOHIDEventRef, uint32_t);

enum { kClientTypeAdmin = 0, kClientTypeMonitor = 1 };
enum { kEventTypeKeyboard = 3 };
#define KB_FIELD(n) ((kEventTypeKeyboard << 16) | (n))

NSString *const KRSrcKey = @"HIDKeyboardModifierMappingSrc";
NSString *const KRDstKey = @"HIDKeyboardModifierMappingDst";

@implementation KRKeyboard
- (NSString *)prefKey { return [NSString stringWithFormat:@"%ld-%ld", (long)_product, (long)_vendor]; }
@end

static id copyProp(IOHIDServiceClientRef s, NSString *key)
{
    return CFBridgingRelease(IOHIDServiceClientCopyProperty(s, (__bridge CFStringRef)key));
}

static NSInteger numProp(IOHIDServiceClientRef s, NSString *key)
{
    id v = copyProp(s, key);
    return [v isKindOfClass:NSNumber.class] ? [v integerValue] : -1;
}

static BOOL isKeyboard(IOHIDServiceClientRef s)
{
    for (NSDictionary *p in copyProp(s, @"DeviceUsagePairs"))
        if ([p[@"DeviceUsagePage"] integerValue] == 1 && [p[@"DeviceUsage"] integerValue] == 6) return YES;
    return numProp(s, @"PrimaryUsagePage") == 1 && numProp(s, @"PrimaryUsage") == 6;
}

@interface KRHID ()
@property (nonatomic) IOHIDEventSystemClientRef admin;
@property (nonatomic) IOHIDEventSystemClientRef monitor;
@property (nonatomic, strong) KRKeyboard *captureKeyboard;
@property (nonatomic, copy) NSArray *captureRestore;
@property (nonatomic, copy) void (^captureHandler)(NSArray<NSNumber *> *);
@property (nonatomic, strong) NSMutableArray<NSNumber *> *captured;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *released;
@property (nonatomic, copy) void (^watchHandler)(uint64_t, BOOL, NSString *);
@end

static void onEvent(void *target, void *refcon, IOHIDServiceClientRef sender, IOHIDEventRef e);

@implementation KRHID

+ (instancetype)shared
{
    static KRHID *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [KRHID new]; });
    return s;
}

/* A new admin client each time: once the keyboard has reconnected, an older client still finds
 * it and reads its properties, but setting one fails (keyboard.md item 13). */
- (void)renewAdmin
{
    if (_admin) CFRelease(_admin);
    _admin = IOHIDEventSystemClientCreateWithType(NULL, kClientTypeAdmin, NULL);
}

- (BOOL)capturing { return _captureKeyboard != nil; }

- (NSArray *)servicesFor:(KRKeyboard *)kb
{
    NSMutableArray *out = [NSMutableArray array];
    [self renewAdmin];
    if (!_admin) return out;
    NSArray *all = CFBridgingRelease(IOHIDEventSystemClientCopyServices(_admin));
    for (id s in all) {
        IOHIDServiceClientRef ref = (__bridge IOHIDServiceClientRef)s;
        if (!isKeyboard(ref)) continue;
        if (kb && (numProp(ref, @"VendorID") != kb.vendor || numProp(ref, @"ProductID") != kb.product)) continue;
        [out addObject:s];
    }
    return out;
}

- (NSArray<KRKeyboard *> *)keyboards
{
    NSMutableDictionary *byKey = [NSMutableDictionary dictionary];
    for (id s in [self servicesFor:nil]) {
        IOHIDServiceClientRef ref = (__bridge IOHIDServiceClientRef)s;
        KRKeyboard *kb = [KRKeyboard new];
        kb.vendor = numProp(ref, @"VendorID");
        kb.product = numProp(ref, @"ProductID");
        if (kb.vendor <= 0 || kb.product <= 0) continue;  /* the built-in virtual keyboards */
        id name = copyProp(ref, @"Product"), transport = copyProp(ref, @"Transport");
        kb.name = [name isKindOfClass:NSString.class] ? name : @"Keyboard";
        kb.transport = [transport isKindOfClass:NSString.class] ? transport : @"";
        if (!byKey[kb.prefKey]) byKey[kb.prefKey] = kb;
    }
    return [byKey.allValues sortedArrayUsingComparator:^(KRKeyboard *a, KRKeyboard *b) {
        return [a.prefKey compare:b.prefKey];
    }];
}

- (BOOL)applyPairs:(NSArray<NSDictionary *> *)pairs toKeyboard:(KRKeyboard *)kb
{
    BOOL ok = NO;
    for (id s in [self servicesFor:kb]) {
        IOHIDServiceClientRef ref = (__bridge IOHIDServiceClientRef)s;
        ok = IOHIDServiceClientSetProperty(ref, CFSTR("HIDKeyboardModifierMappingPairs"),
                                           (__bridge CFArrayRef)(pairs ?: @[])) || ok;
    }
    return ok;
}

/* One monitor client for the app's life, scheduled once: recording and the key tester only
 * change what onEvent does with its events. No IOHIDEventSystemClientSetMatching: keyremapd
 * 0.2.0 called it with an empty dictionary and its Fn layer never switched (suspected cause). */
- (BOOL)ensureMonitor
{
    if (_monitor) return YES;
    _monitor = IOHIDEventSystemClientCreateWithType(NULL, kClientTypeMonitor, NULL);
    if (!_monitor) return NO;
    IOHIDEventSystemClientRegisterEventCallback(_monitor, onEvent, (__bridge void *)self, NULL);
    IOHIDEventSystemClientScheduleWithRunLoop(_monitor, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    return YES;
}

- (void)watchKeys:(void (^)(uint64_t, BOOL, NSString *))handler
{
    if ([self ensureMonitor]) self.watchHandler = handler;
}

- (void)stopWatchingKeys { self.watchHandler = nil; }

- (void)captureKeyOn:(KRKeyboard *)kb restoring:(NSArray *)restore handler:(void (^)(NSArray<NSNumber *> *))handler
{
    [self cancelCapture];
    if (![self ensureMonitor]) { handler(@[]); return; }
    _captureKeyboard = kb;
    _captureRestore = restore;
    _captureHandler = handler;
    _captured = [NSMutableArray array];
    _released = [NSMutableSet set];
    /* The Fn layer too (keyremapd puts it back when the capture ends). */
    for (id s in [self servicesFor:kb])
        IOHIDServiceClientSetProperty((__bridge IOHIDServiceClientRef)s, CFSTR("UserKeyMapping"), (__bridge CFArrayRef)@[]);
    if (restore) [self applyPairs:@[] toKeyboard:kb];
}

- (void)stopMonitor
{
    if (!_captureKeyboard) return;
    if (_captureRestore) [self applyPairs:_captureRestore toKeyboard:_captureKeyboard];
    _captureKeyboard = nil;
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(KR_CHANGED_NOTIFICATION), NULL, NULL, true);
}

- (void)cancelCapture
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(finishCapture) object:nil];
    [self stopMonitor];
    _captureHandler = nil;
}

- (void)finishCapture
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(finishCapture) object:nil];
    void (^h)(NSArray *) = _captureHandler;
    /* Only codes that went down and came up: the Logitech keyboard also sends keyboard Power
     * downs with no key-up on its own (and one after Lock), and remapping those turned them
     * into stray key presses (keyboard.md item 6). */
    NSMutableArray *codes = [NSMutableArray array];
    for (NSNumber *c in _captured)
        if ([_released containsObject:c]) [codes addObject:c];
    [self cancelCapture];
    if (h) h(codes);
}

- (void)gotCode:(uint64_t)code down:(BOOL)down
{
    if (!_captureKeyboard) return;
    if (down) {
        if ([_captured containsObject:@(code)]) return;
        [_captured addObject:@(code)];
        if (_captured.count == 1)  /* a key still held after 3 s gives nothing */
            [self performSelector:@selector(finishCapture) withObject:nil afterDelay:3.0];
        return;
    }
    if (![_captured containsObject:@(code)]) return;
    [_released addObject:@(code)];
    /* The first key is up: codes the same key sends arrive within a few hundred ms of it
     * (Lock: consumer Power, then keyboard Power 0.24 s later). */
    if (code == _captured.firstObject.unsignedLongLongValue)
        [self performSelector:@selector(finishCapture) withObject:nil afterDelay:0.4];
}

@end

static void onEvent(void *target, void *refcon, IOHIDServiceClientRef sender, IOHIDEventRef e)
{
    (void)refcon;
    KRHID *self = (__bridge KRHID *)target;
    if (IOHIDEventGetType(e) != kEventTypeKeyboard || !sender) return;
    uint64_t page = (uint64_t)IOHIDEventGetIntegerValue(e, KB_FIELD(0));
    uint64_t usage = (uint64_t)IOHIDEventGetIntegerValue(e, KB_FIELD(1));
    if (!usage || (page == 7 && usage <= 3)) return;  /* keyboard error codes */
    BOOL down = IOHIDEventGetIntegerValue(e, KB_FIELD(2)) != 0;
    if (self.watchHandler)
        self.watchHandler((page << 32) | usage, down,
                          [NSString stringWithFormat:@"%ld-%ld", (long)numProp(sender, @"ProductID"),
                                                     (long)numProp(sender, @"VendorID")]);
    KRKeyboard *kb = self.captureKeyboard;
    if (!kb || numProp(sender, @"VendorID") != kb.vendor || numProp(sender, @"ProductID") != kb.product) return;
    [self gotCode:(page << 32) | usage down:down];
}
