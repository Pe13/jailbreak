#import <Foundation/Foundation.h>

/* Runs keyremapd (KR_HELPER_PATH, from the package) as root through a persona override (the
 * app has com.apple.private.persona-mgmt) to add or remove its LaunchDaemon. Returns the exit
 * status, -1 when it could not be started; `output` gets its stderr. */
int KRRunHelperAsRoot(NSArray<NSString *> *args, NSString **output);
/* Installed = the LaunchDaemon plist is there. */
BOOL KRHelperInstalled(void);
