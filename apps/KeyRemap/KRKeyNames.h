#import <Foundation/Foundation.h>

/* Names for HID codes (usage page << 32 | usage) and the targets offered when adding a remap. */
NSString *KRKeyName(uint64_t code);
/* @[@[name, code], ...] in menu order. */
NSArray<NSArray *> *KRTargetKeys(void);
