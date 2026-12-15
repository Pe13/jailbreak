#import <Foundation/Foundation.h>

/* A connected hardware keyboard, as the HID event system reports it. iOS keys its saved
 * remaps (com.apple.keyboard.preferences, ModifierKeysRemapping) by "<product>-<vendor>". */
@interface KRKeyboard : NSObject
@property (nonatomic) NSInteger vendor;
@property (nonatomic) NSInteger product;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *transport;
@property (nonatomic, readonly) NSString *prefKey;
@end

/* A pair is the dictionary iOS itself stores and applies:
 * {HIDKeyboardModifierMappingSrc: code, HIDKeyboardModifierMappingDst: code},
 * code = usage page << 32 | usage. */
extern NSString *const KRSrcKey;
extern NSString *const KRDstKey;

@interface KRHID : NSObject
+ (instancetype)shared;
/* Connected keyboards (services whose DeviceUsagePairs include Generic Desktop / Keyboard),
 * one per vendor and product. */
- (NSArray<KRKeyboard *> *)keyboards;
/* Put the pairs on the keyboard now, the property iOS sets from its saved remap when the
 * keyboard connects; an empty array removes every remap until the next connect. */
- (BOOL)applyPairs:(NSArray<NSDictionary *> *)pairs toKeyboard:(KRKeyboard *)kb;
/* The next key pressed and released on that keyboard, unremapped: its remap is lifted while
 * waiting and `restore` put back afterwards. Every code that goes down and comes up with it
 * is given; codes that only go down (the Logitech keyboard's stray keyboard Power) are not.
 * `restore` nil: iOS's remaps stay on, so the code is the one after them (what keyremapd
 * matches). The Fn layer is always lifted, and keyremapd told to put it back afterwards. */
- (void)captureKeyOn:(KRKeyboard *)kb restoring:(NSArray<NSDictionary *> *)restore
             handler:(void (^)(NSArray<NSNumber *> *codes))handler;
- (void)cancelCapture;
@property (nonatomic, readonly) BOOL capturing;
/* Every keyboard event from every keyboard, as delivered after all remaps (the key tester). */
- (void)watchKeys:(void (^)(uint64_t code, BOOL down, NSString *keyboard))handler;
- (void)stopWatchingKeys;
@end
