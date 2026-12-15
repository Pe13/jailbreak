#import "KRKeyNames.h"
#import "KRConfig.h"

#define KB(u) ((7ULL << 32) | (u))
#define CONSUMER(u) ((0x0CULL << 32) | (u))

static NSDictionary<NSNumber *, NSString *> *names(void)
{
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        for (int i = 0; i < 26; i++) m[@(KB(0x04 + i))] = [NSString stringWithFormat:@"%c", 'A' + i];
        for (int i = 0; i < 9; i++) m[@(KB(0x1E + i))] = [NSString stringWithFormat:@"%d", i + 1];
        m[@(KB(0x27))] = @"0";
        for (int i = 0; i < 12; i++) m[@(KB(0x3A + i))] = [NSString stringWithFormat:@"F%d", i + 1];
        for (int i = 0; i < 12; i++) m[@(KB(0x68 + i))] = [NSString stringWithFormat:@"F%d", i + 13];
        [m addEntriesFromDictionary:@{
            @(KB(0x28)): @"Return", @(KB(0x29)): @"Esc", @(KB(0x2A)): @"Backspace",
            @(KB(0x2B)): @"Tab", @(KB(0x2C)): @"Space", @(KB(0x2D)): @"- (minus)",
            @(KB(0x2E)): @"= (equals)", @(KB(0x2F)): @"[", @(KB(0x30)): @"]", @(KB(0x31)): @"\\",
            @(KB(0x32)): @"# (ISO)", @(KB(0x33)): @";", @(KB(0x34)): @"'", @(KB(0x35)): @"` (grave)",
            @(KB(0x36)): @",", @(KB(0x37)): @".", @(KB(0x38)): @"/", @(KB(0x39)): @"Caps Lock",
            @(KB(0x46)): @"Print Screen", @(KB(0x47)): @"Scroll Lock", @(KB(0x48)): @"Pause",
            @(KB(0x49)): @"Insert", @(KB(0x4A)): @"Home", @(KB(0x4B)): @"Page Up",
            @(KB(0x4C)): @"Canc (Delete Forward)", @(KB(0x4D)): @"End", @(KB(0x4E)): @"Page Down",
            @(KB(0x4F)): @"Right Arrow", @(KB(0x50)): @"Left Arrow", @(KB(0x51)): @"Down Arrow",
            @(KB(0x52)): @"Up Arrow", @(KB(0x53)): @"Num Lock", @(KB(0x64)): @"< > (ISO key)",
            @(KB(0x65)): @"Menu (Application)", @(KB(0x66)): @"Power (keyboard)",
            @(KB(0xE0)): @"Left Control", @(KB(0xE1)): @"Left Shift", @(KB(0xE2)): @"Left Option",
            @(KB(0xE3)): @"Left Command", @(KB(0xE4)): @"Right Control", @(KB(0xE5)): @"Right Shift",
            @(KB(0xE6)): @"Right Option", @(KB(0xE7)): @"Right Command",
            @(CONSUMER(0x30)): @"Power / Lock", @(CONSUMER(0x40)): @"Menu (iOS Home key)",
            @(CONSUMER(0x6F)): @"Brightness Up", @(CONSUMER(0x70)): @"Brightness Down",
            @(CONSUMER(0x79)): @"Key Light Up", @(CONSUMER(0x7A)): @"Key Light Down",
            @(CONSUMER(0xB5)): @"Next Track", @(CONSUMER(0xB6)): @"Previous Track",
            @(CONSUMER(0xCD)): @"Play/Pause", @(CONSUMER(0xE2)): @"Mute",
            @(CONSUMER(0xE9)): @"Volume Up", @(CONSUMER(0xEA)): @"Volume Down",
            @(CONSUMER(0x19E)): @"Lock Screen", @(CONSUMER(0x1AE)): @"Show Keyboard",
            @(CONSUMER(0x221)): @"Search", @(CONSUMER(0x223)): @"Home",
            @(CONSUMER(0x29D)): @"Globe",
            @(KR_FN_CODE): @"Fn",
        }];
        d = m;
    });
    return d;
}

NSString *KRKeyName(uint64_t code)
{
    NSString *n = names()[@(code)];
    if (n) return n;
    return [NSString stringWithFormat:@"page 0x%llx usage 0x%llx", code >> 32, code & 0xFFFFFFFFULL];
}

NSArray<NSArray *> *KRTargetKeys(void)
{
    NSMutableArray *out = [NSMutableArray array];
    uint64_t list[] = {
        KB(0x29), KB(0x4C), KB(0x2A), KB(0x2B), KB(0x39), KB(0x49), KB(0x4A), KB(0x4D),
        KB(0x4B), KB(0x4E), KB(0xE0), KB(0xE2), KB(0xE3), KB(0xE4), KB(0xE6), KB(0xE7),
    };
    for (size_t i = 0; i < sizeof list / sizeof list[0]; i++) [out addObject:@[KRKeyName(list[i]), @(list[i])]];
    for (int i = 0; i < 12; i++) [out addObject:@[KRKeyName(KB(0x3A + i)), @(KB(0x3A + i))]];
    return out;
}
