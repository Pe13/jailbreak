// XiosCmdQ: injected into SpringBoard.
//
// iPadOS's SpringBoard registers Cmd+Q with backboardd as a system key command
// (`-[SpringBoard _handleCommandQ:]`), and backboardd delivers a matching chord to
// SpringBoard only, so no app ever sees the Q. That keeps Meta+Q from working in
// the Xios desktop (shortcut editors, KDE's own Meta+Q).
//
// While Xios is the displayed app this hook skips the system action and posts the
// Darwin notification com.max.xios.cmd-q; the app then sends Q to the desktop while
// Cmd is held (apps/shared/XiosHardwareKeyboard.swift, forwardCommandQ). In every
// other app the stock behaviour runs unchanged.
//
// PLAIN C ON PURPOSE. This host cannot build the new arm64e ABI (caps USR00) that
// Dopamine's tweaks use; the old-ABI dylib loads, but anything that touches signed
// ObjC metadata (an @"..." literal, a Logos %hook, NSLog) crashes SpringBoard with a
// pointer authentication failure (the first build, 2026-11-13, sent the iPad to safe
// mode). So: no ObjC syntax, no CFSTR, no Logos; only C calls (objc_getClass,
// sel_registerName, MSHookMessageEx, CF*Create*, notify_post).

#include <CoreFoundation/CoreFoundation.h>
#include <notify.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <os/log.h>
#include <stdbool.h>
#include <string.h>
#include <substrate.h>

#ifndef XIOSCMDQ_CLASS
#define XIOSCMDQ_CLASS "SpringBoard"
#endif
#ifndef XIOSCMDQ_SELECTOR
#define XIOSCMDQ_SELECTOR "_handleCommandQ:"
#endif
#define XIOS_BUNDLE_ID "com.max.xios"
#define XIOS_CMDQ_NOTIFICATION "com.max.xios.cmd-q"

typedef void (*handler_fn)(id self, SEL cmd, id sender);

static handler_fn orig_handler;

// Is Xios the displayed app? Runs on SpringBoard's MAIN thread, so it must use
// SpringBoard's own objects. SBSCopyFrontmostApplicationDisplayIdentifier is an XPC
// client call into SpringBoard's own service: made from here it deadlocks the main
// thread (the first two builds hung SpringBoard until the 60 s watchdog killed it).
static bool xios_is_displayed(void) {
#ifdef XIOSCMDQ_TEST
    // Test build: a marker file stands in for "Xios is the displayed app".
    return access("/var/jb/tmp/xioscmdq-test-front", F_OK) == 0;
#else
    typedef id (*send0_fn)(id, SEL);
    send0_fn send0 = (send0_fn)objc_msgSend;
    SEL front_sel = sel_registerName("_accessibilityFrontMostApplication");
    Class app_class = objc_getClass("UIApplication");
    if (!app_class) return false;
    id app = send0((id)app_class, sel_registerName("sharedApplication"));
    if (!app || !class_respondsToSelector(object_getClass(app), front_sel)) return false;
    id front = send0(app, front_sel);                       // SBApplication, or nil on the home screen
    if (!front) return false;
    id bundle = send0(front, sel_registerName("bundleIdentifier"));   // NSString
    if (!bundle) return false;
    char buf[128];
    return CFStringGetCString((CFStringRef)bundle, buf, sizeof buf, kCFStringEncodingUTF8) &&
           strcmp(buf, XIOS_BUNDLE_ID) == 0;
#endif
}

static void xios_handle_command_q(id self, SEL cmd, id sender) {
    if (xios_is_displayed()) {
        os_log(OS_LOG_DEFAULT, "xios-cmdq: Xios is displayed, forwarding Cmd+Q to the app");
        notify_post(XIOS_CMDQ_NOTIFICATION);
        return;
    }
    os_log(OS_LOG_DEFAULT, "xios-cmdq: another app is displayed, stock Cmd+Q");
    if (orig_handler) orig_handler(self, cmd, sender);
}


__attribute__((constructor)) static void xios_cmdq_init(void) {
    Class cls = objc_getClass(XIOSCMDQ_CLASS);
    SEL sel = sel_registerName(XIOSCMDQ_SELECTOR);
    if (!cls || !class_getInstanceMethod(cls, sel)) {
        os_log(OS_LOG_DEFAULT, "xios-cmdq: %{public}s %{public}s not found, not hooking",
               XIOSCMDQ_CLASS, XIOSCMDQ_SELECTOR);
        return;
    }
    MSHookMessageEx(cls, sel, (IMP)xios_handle_command_q, (IMP *)&orig_handler);
    os_log(OS_LOG_DEFAULT, "xios-cmdq: hooked -[%{public}s %{public}s] (original %{public}s)",
           XIOSCMDQ_CLASS, XIOSCMDQ_SELECTOR, orig_handler ? "found" : "missing");
}
