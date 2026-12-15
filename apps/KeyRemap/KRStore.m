#import "KRStore.h"
#import "KRConfig.h"

static CFStringRef const kIOSDomain = CFSTR("com.apple.keyboard.preferences");
static CFStringRef const kIOSKey = CFSTR("ModifierKeysRemapping");
static NSString *const kSavedKey = @"DisabledKeyboards";  /* key -> pairs, while switched off */

@implementation KRStore

+ (NSDictionary *)iosMap
{
    CFPreferencesAppSynchronize(kIOSDomain);
    id v = CFBridgingRelease(CFPreferencesCopyAppValue(kIOSKey, kIOSDomain));
    return [v isKindOfClass:NSDictionary.class] ? v : @{};
}

+ (void)postChanged
{
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(KR_CHANGED_NOTIFICATION), NULL, NULL, true);
}

+ (void)setIOSPairs:(NSArray *)pairs for:(NSString *)key
{
    NSMutableDictionary *m = [[self iosMap] mutableCopy];
    if (pairs.count) m[key] = pairs;
    else [m removeObjectForKey:key];
    CFPreferencesSetAppValue(kIOSKey, (__bridge CFDictionaryRef)m, kIOSDomain);
    if (!CFPreferencesAppSynchronize(kIOSDomain)) NSLog(@"KeyRemap: could not save %@", key);
    [self postChanged];  /* keyremapd looks in this list for the Fn key's own pair */
}

+ (NSDictionary *)saved
{
    id v = [NSUserDefaults.standardUserDefaults objectForKey:kSavedKey];
    return [v isKindOfClass:NSDictionary.class] ? v : @{};
}

+ (void)setSaved:(NSArray *)pairs for:(NSString *)key
{
    NSMutableDictionary *m = [[self saved] mutableCopy];
    if (pairs) m[key] = pairs;
    else [m removeObjectForKey:key];
    [NSUserDefaults.standardUserDefaults setObject:m forKey:kSavedKey];
}

+ (NSArray<NSString *> *)knownKeys
{
    NSMutableSet *s = [NSMutableSet setWithArray:[self iosMap].allKeys];
    [s addObjectsFromArray:[self saved].allKeys];
    return [s.allObjects sortedArrayUsingSelector:@selector(compare:)];
}

+ (BOOL)isEnabled:(NSString *)key { return [self saved][key] == nil; }

+ (NSArray *)pairsFor:(NSString *)key
{
    NSArray *p = [self isEnabled:key] ? [self iosMap][key] : [self saved][key];
    return [p isKindOfClass:NSArray.class] ? p : @[];
}

+ (NSArray *)setPairs:(NSArray *)pairs for:(NSString *)key
{
    if (![self isEnabled:key]) {
        [self setSaved:pairs for:key];
        return @[];
    }
    [self setIOSPairs:pairs for:key];
    return pairs;
}

+ (NSArray<NSDictionary *> *)defaultFnPairs
{
    /* Logitech Combo Touch top row between Home and Lock, left to right (watched 2026-12-11):
     * brightness -/+, on-screen keyboard, search, key light -/+, previous, play/pause, next,
     * mute, volume -/+. The same consumer codes as Apple's own keyboards' media row. */
    static const uint32_t row[12] = { 0x70, 0x6F, 0x1AE, 0x221, 0x7A, 0x79, 0xB6, 0xCD, 0xB5, 0xE2, 0xEA, 0xE9 };
    NSMutableArray *out = [NSMutableArray array];
    for (int i = 0; i < 12; i++)
        [out addObject:@{ @"HIDKeyboardModifierMappingSrc": @(KR_CODE(0x0C, row[i])),
                          @"HIDKeyboardModifierMappingDst": @(KR_CODE(0x07, 0x3A + i)) }];
    return out;
}

+ (NSDictionary *)fnLayers
{
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@KR_FN_LAYERS];
    return [v isKindOfClass:NSDictionary.class] ? v : @{};
}

+ (NSDictionary *)fnFor:(NSString *)key
{
    NSMutableDictionary *fn = [@{
        @KR_FN_ENABLED: @NO, @KR_FN_KEY: @(KR_GLOBE), @KR_FN_LOCK_KEY: @(KR_ESC),
        @KR_FN_PAIRS: [self defaultFnPairs],
    } mutableCopy];
    NSDictionary *saved = [self fnLayers][key];
    if ([saved isKindOfClass:NSDictionary.class]) [fn addEntriesFromDictionary:saved];
    return fn;
}

+ (void)setFn:(NSDictionary *)fn for:(NSString *)key
{
    NSMutableDictionary *m = [[self fnLayers] mutableCopy];
    m[key] = fn;
    [NSUserDefaults.standardUserDefaults setObject:m forKey:@KR_FN_LAYERS];
    [NSUserDefaults.standardUserDefaults synchronize];
    [self postChanged];
}

+ (BOOL)anyFnEnabled
{
    for (NSDictionary *fn in [self fnLayers].allValues)
        if ([fn isKindOfClass:NSDictionary.class] && [fn[@KR_FN_ENABLED] boolValue]) return YES;
    return NO;
}

+ (NSArray *)setEnabled:(BOOL)on for:(NSString *)key
{
    if (on == [self isEnabled:key]) return on ? [self pairsFor:key] : @[];
    if (on) {
        NSArray *pairs = [self saved][key] ?: @[];
        [self setSaved:nil for:key];
        [self setIOSPairs:pairs for:key];
        return pairs;
    }
    [self setSaved:[self pairsFor:key] for:key];
    [self setIOSPairs:nil for:key];
    return @[];
}

@end
