#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <notify.h>

// XiosCmdQ: injected into SpringBoard.
//
// iPadOS's SpringBoard registers Cmd+Q with backboardd as a system key command
// (`-[SpringBoard _handleCommandQ:]`), and backboardd delivers a matching chord to
// SpringBoard only, so no app ever sees the Q. That keeps Meta+Q from working in
// the Xios desktop (shortcut editors, KDE's own Meta+Q).
//
// While Xios is the displayed app this hook skips the system action and tells Xios
// through a Darwin notification; the app then sends Q to the desktop while Cmd is
// held (apps/shared/XiosHardwareKeyboard.swift, `forwardCommandChord`). In every
// other app the stock behaviour runs unchanged.
//
// Diagnostics go to the unified log with the prefix "xios-cmdq".

static NSString *const kXiosBundleID = @"com.max.xios";
static const char *const kCmdQNotification = "com.max.xios.cmd-q";

static CFStringRef (*sCopyFrontmost)(void) = NULL;   // SBSCopyFrontmostApplicationDisplayIdentifier

static BOOL xiosIsDisplayed(void) {
    if (!sCopyFrontmost) return NO;
    CFStringRef front = sCopyFrontmost();
    if (!front) return NO;
    NSString *bundle = (__bridge_transfer NSString *)front;
    return [bundle isEqualToString:kXiosBundleID];
}

%hook SpringBoard

- (void)_handleCommandQ:(id)sender {
    if (xiosIsDisplayed()) {
        NSLog(@"xios-cmdq: Xios is displayed, forwarding Cmd+Q to the app");
        notify_post(kCmdQNotification);
        return;
    }
    NSLog(@"xios-cmdq: another app is displayed, stock Cmd+Q");
    %orig;
}

%end

%ctor {
    void *h = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices",
                     RTLD_LAZY);
    if (h) sCopyFrontmost = (CFStringRef (*)(void))dlsym(h, "SBSCopyFrontmostApplicationDisplayIdentifier");
    NSLog(@"xios-cmdq: loaded (frontmost=%p)", sCopyFrontmost);
    %init;
}
