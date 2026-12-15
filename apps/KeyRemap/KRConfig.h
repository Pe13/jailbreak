/* Shared by the app and keyremapd: where the Fn-layer settings live and how the app tells the
 * helper they changed. */
#import <Foundation/Foundation.h>

/* The app's own defaults domain; keyremapd (user mobile) reads it through cfprefsd. */
#define KR_DOMAIN "com.pe13.keyremap"
/* FnLayers: { "<product>-<vendor>": { Enabled: bool, FnKey: code, LockKey: code,
 *                                      Pairs: [ {HIDKeyboardModifierMappingSrc, ...Dst} ] } }
 * FnKey and LockKey are chosen in the app (defaults: Globe, Esc). While FnKey is held, or Fn
 * lock is on, keyremapd puts Pairs on the keyboard as UserKeyMapping; FnKey + LockKey toggles
 * Fn lock. */
#define KR_FN_LAYERS "FnLayers"
#define KR_FN_ENABLED "Enabled"
#define KR_FN_KEY "FnKey"
#define KR_FN_LOCK_KEY "LockKey"
#define KR_FN_PAIRS "Pairs"
/* An Fn key other than Globe also gets the pair FnKey -> KR_FN_CODE in iOS's list, a code on a
 * vendor page nothing else uses, and keyremapd then matches that. It sees codes after iOS's
 * pairs, so this is what tells the Fn key from another key remapped to it (Left Control as Fn
 * with Globe -> Left Control), and it stops the Fn key from acting as its old self too. The
 * helper sends iOS a Globe press for as long as the key is held. Not simply FnKey -> Globe
 * (0.5.2, 0.5.3): iOS's filter releases every held remapped key when the layer switches, so iOS
 * saw Globe tapped, never held. */
#define KR_FN_CODE KR_CODE(0xFF4B, 0x01)
/* Darwin notification the app posts after changing FnLayers. */
#define KR_CHANGED_NOTIFICATION "com.pe13.keyremap.changed"

/* The helper, as installed by `keyremapd install` (run as root by the app). */
#define KR_HELPER_LABEL "com.pe13.keyremapd"
#define KR_HELPER_PATH "/var/jb/usr/libexec/keyremapd"
#define KR_HELPER_PLIST "/var/jb/Library/LaunchDaemons/com.pe13.keyremapd.plist"
/* iOS's Modifier Keys list as it was before KeyRemap was installed: saved by the package's
 * postinst (keyremapd snapshot), put back by its prerm on removal (keyremapd restore). */
#define KR_ORIGINAL_PATH "/var/mobile/Library/KeyRemap/original.plist"

/* code = usage page << 32 | usage */
#define KR_CODE(page, usage) (((uint64_t)(page) << 32) | (uint64_t)(usage))
#define KR_GLOBE KR_CODE(0x0C, 0x29D)
#define KR_ESC KR_CODE(0x07, 0x29)
