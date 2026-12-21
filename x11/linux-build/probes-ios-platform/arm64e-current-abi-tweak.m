/* arm64e-current-abi-tweak.m: a SpringBoard tweak built on Linux with the cctools clang (upstream
 * clang 23, -arch arm64e: the current pointer-authentication ABI, "USR00") and ld64-955.13.
 * It uses what crashed SpringBoard when built with Theos's clang 13 (old ABI): ObjC string literals,
 * NSLog, a method hook (method_setImplementation) and a block. Results go to
 * /var/jb/var/mobile/tmp/abitest.txt; arm64e-current-abi-run.sh runs it with OldABI.dylib moved
 * away.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64e -miphoneos-version-min=16.0 -O2 -fobjc-arc
 *   -dynamiclib arm64e-current-abi-tweak.m -o XiosABITest.dylib -framework Foundation &&
 *   ldid -S XiosABITest.dylib   (filter plist: { Filter = { Bundles = ( "com.apple.springboard" ); }; }) */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

static IMP orig_frontDisplayDidChange;
static int hookCalls;

static void note(NSString *s) {
	NSString *p = @"/var/jb/var/mobile/tmp/abitest.txt";
	NSString *old = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil] ?: @"";
	[[old stringByAppendingFormat:@"%@\n", s] writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static void hooked_frontDisplayDidChange(id self, SEL _cmd, id display) {
	hookCalls++;
	note([NSString stringWithFormat:@"hook call %d: frontDisplayDidChange: %@", hookCalls, [display class]]);
	((void (*)(id, SEL, id))orig_frontDisplayDidChange)(self, _cmd, display);
}

__attribute__((constructor)) static void init(void) {
	NSLog(@"XiosABITest: loaded into %@", [[NSProcessInfo processInfo] processName]);
	note([NSString stringWithFormat:@"loaded into %@ (pid %d)", [[NSProcessInfo processInfo] processName], getpid()]);
	Class sb = objc_getClass("SpringBoard");
	Method m = sb ? class_getInstanceMethod(sb, sel_registerName("frontDisplayDidChange:")) : NULL;
	if (m) { orig_frontDisplayDidChange = method_setImplementation(m, (IMP)hooked_frontDisplayDidChange); note(@"hooked -[SpringBoard frontDisplayDidChange:]"); }
	else note(@"frontDisplayDidChange: not found");
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
		id app = ((id (*)(Class, SEL))objc_msgSend)(objc_getClass("UIApplication"), sel_registerName("sharedApplication"));
		id front = ((id (*)(id, SEL))objc_msgSend)(app, sel_registerName("_accessibilityFrontMostApplication"));
		note([NSString stringWithFormat:@"block on main queue after 5 s: front app %@", [front valueForKey:@"bundleIdentifier"]]);
	});
}
