#import <Foundation/Foundation.h>

/* The remaps live where Settings > General > Keyboard > Hardware Keyboard > Modifier Keys keeps
 * its own: com.apple.keyboard.preferences, ModifierKeysRemapping, a dictionary from
 * "<product>-<vendor>" to an array of pairs. iOS applies that array to the keyboard each time it
 * connects (tested 2026-12-11 with a Logitech Smart Connector keyboard: Home -> Esc, Lock ->
 * Delete Forward), so nothing of ours has to run at boot.
 * Switching a keyboard off removes its entry there and keeps the pairs in this app's own
 * defaults, to put back when it is switched on. */
@interface KRStore : NSObject
+ (NSArray<NSString *> *)knownKeys;
+ (BOOL)isEnabled:(NSString *)key;
+ (NSArray<NSDictionary *> *)pairsFor:(NSString *)key;
/* Saves the pairs (into iOS's setting when the keyboard is on, else into the app's copy) and
 * returns the pairs that should be live now. */
+ (NSArray<NSDictionary *> *)setPairs:(NSArray<NSDictionary *> *)pairs for:(NSString *)key;
+ (NSArray<NSDictionary *> *)setEnabled:(BOOL)on for:(NSString *)key;

/* Fn layer (KRConfig.h): the settings of one keyboard, with defaults filled in (off, Globe,
 * Esc, the Combo Touch top row as F1-F12), and a save that tells keyremapd. */
+ (NSDictionary *)fnFor:(NSString *)key;
+ (void)setFn:(NSDictionary *)fn for:(NSString *)key;
+ (BOOL)anyFnEnabled;
+ (NSArray<NSDictionary *> *)defaultFnPairs;
@end
