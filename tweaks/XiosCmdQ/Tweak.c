// XiosCmdQ: injected into SpringBoard.
//
// iPadOS's SpringBoard registers Cmd+Q with backboardd as a system key command
// (`-[SpringBoard _handleCommandQ:]`), and backboardd delivers a matching chord to
// SpringBoard only, so no app ever sees the Q. That keeps Meta+Q from working in
// the Xios desktop (shortcut editors, KDE's own Meta+Q).
//
// While Xios is the displayed app this hook skips the system action and posts a
// Darwin notification (com.max.xios.cmd-q, and com.max.xios.cmd-h for
// `_handleGotoHomeScreenShortcut:`, Cmd+H); the app then sends that key to the
// desktop while Cmd is held (apps/shared/XiosHardwareKeyboard.swift,
// forwardCommandChord). In every other app the stock behaviour runs unchanged.
//
// Cmd+Tab (`-[SBCommandTabController activateWithKeyCommand:]`) and Cmd+Space
// (`-[SpringBoard _toggleSearch]`, Spotlight) follow a setting (Settings > Xios,
// domain com.max.xios.keyboard, keys CmdTabToDesktop and CmdSpaceToDesktop, off by
// default), read at each press while Xios is displayed:
// - off: the stock action runs, after com.max.xios.cmd-taken tells the app. iPadOS
//   keeps the Tab or Space and gives the app only the Cmd press and release, and the
//   release arrives before it resigns the app, so the desktop would see a lone Meta
//   tap and open its launcher; warned, the app masks the release.
// - on: the stock action is skipped and com.max.xios.cmd-tab / cmd-space make the
//   app send the key to the desktop while Cmd is held, as for Cmd+Q.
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
#ifndef XIOSCMDH_SELECTOR
#define XIOSCMDH_SELECTOR "_handleGotoHomeScreenShortcut:"
#endif
#define XIOS_BUNDLE_ID "com.max.xios"
#define XIOS_CMDQ_NOTIFICATION "com.max.xios.cmd-q"
#define XIOS_CMDH_NOTIFICATION "com.max.xios.cmd-h"
#define XIOS_CMDTAB_NOTIFICATION "com.max.xios.cmd-tab"
#define XIOS_CMDSPACE_NOTIFICATION "com.max.xios.cmd-space"
#define XIOS_CMD_TAKEN_NOTIFICATION "com.max.xios.cmd-taken"
#define XIOS_PREFS_DOMAIN "com.max.xios.keyboard"
#ifndef XIOSCMDSPACE_SELECTOR
#define XIOSCMDSPACE_SELECTOR "_toggleSearch"
#endif
#ifndef XIOSCMDTAB_CLASS
#define XIOSCMDTAB_CLASS "SBCommandTabController"
#endif
#ifndef XIOSCMDTAB_SELECTOR
#define XIOSCMDTAB_SELECTOR "activateWithKeyCommand:"
#endif

typedef void (*handler_fn)(id self, SEL cmd, id sender);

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

// Forward the chord to Xios while it is displayed; otherwise run the stock action.
static void xios_forward_or_stock(const char *chord, const char *notification,
                                  handler_fn orig, id self, SEL cmd, id sender) {
    if (xios_is_displayed()) {
        os_log(OS_LOG_DEFAULT, "xios-cmdq: Xios is displayed, forwarding %{public}s to the app", chord);
        notify_post(notification);
        return;
    }
    os_log(OS_LOG_DEFAULT, "xios-cmdq: another app is displayed, stock %{public}s", chord);
    if (orig) orig(self, cmd, sender);
}

static handler_fn orig_command_q;
static handler_fn orig_command_h;

static void xios_handle_command_q(id self, SEL cmd, id sender) {
    xios_forward_or_stock("Cmd+Q", XIOS_CMDQ_NOTIFICATION, orig_command_q, self, cmd, sender);
}

static void xios_handle_command_h(id self, SEL cmd, id sender) {
    xios_forward_or_stock("Cmd+H", XIOS_CMDH_NOTIFICATION, orig_command_h, self, cmd, sender);
}

// A boolean from the Xios keyboard settings, read fresh (the pane writes through
// cfprefsd from the Settings app). Missing or unreadable means off.
static bool xios_pref_bool(const char *key) {
    CFStringRef domain = CFStringCreateWithCString(NULL, XIOS_PREFS_DOMAIN, kCFStringEncodingUTF8);
    CFStringRef name = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    bool on = false;
    if (domain && name) {
        CFPreferencesAppSynchronize(domain);
        CFPropertyListRef value = CFPreferencesCopyAppValue(name, domain);
        if (value) {
            if (CFGetTypeID(value) == CFBooleanGetTypeID()) on = CFBooleanGetValue((CFBooleanRef)value);
            else if (CFGetTypeID(value) == CFNumberGetTypeID()) {
                int n = 0;
                CFNumberGetValue((CFNumberRef)value, kCFNumberIntType, &n);
                on = n != 0;
            }
            CFRelease(value);
        }
    }
    if (name) CFRelease(name);
    if (domain) CFRelease(domain);
    return on;
}

// Cmd+Tab and Cmd+Space over Xios: to the desktop, or to iPadOS with the app told
// to mask the Cmd release. Returns true when the stock action must be skipped.
static bool xios_route_system_chord(const char *chord, const char *pref, const char *notification) {
    if (!xios_is_displayed()) return false;
    if (xios_pref_bool(pref)) {
        os_log(OS_LOG_DEFAULT, "xios-cmdq: %{public}s to the desktop", chord);
        notify_post(notification);
        return true;
    }
    os_log(OS_LOG_DEFAULT, "xios-cmdq: %{public}s to iPadOS, masking it in the app", chord);
    notify_post(XIOS_CMD_TAKEN_NOTIFICATION);
    return false;
}

static handler_fn orig_command_tab;

static void xios_handle_command_tab(id self, SEL cmd, id sender) {
    if (xios_route_system_chord("Cmd+Tab", "CmdTabToDesktop", XIOS_CMDTAB_NOTIFICATION)) return;
    if (orig_command_tab) orig_command_tab(self, cmd, sender);
}

typedef void (*toggle_fn)(id self, SEL cmd);
static toggle_fn orig_toggle_search;

static void xios_handle_toggle_search(id self, SEL cmd) {
    if (xios_route_system_chord("Cmd+Space", "CmdSpaceToDesktop", XIOS_CMDSPACE_NOTIFICATION)) return;
    if (orig_toggle_search) orig_toggle_search(self, cmd);
}

static void xios_hook(Class cls, const char *selector, IMP replacement, IMP *orig) {
    SEL sel = sel_registerName(selector);
    if (!cls || !class_getInstanceMethod(cls, sel)) {
        os_log(OS_LOG_DEFAULT, "xios-cmdq: %{public}s not found, not hooking", selector);
        return;
    }
    MSHookMessageEx(cls, sel, replacement, orig);
    os_log(OS_LOG_DEFAULT, "xios-cmdq: hooked %{public}s (original %{public}s)", selector,
           *orig ? "found" : "missing");
}

__attribute__((constructor)) static void xios_cmdq_init(void) {
    Class cls = objc_getClass(XIOSCMDQ_CLASS);
    xios_hook(cls, XIOSCMDQ_SELECTOR, (IMP)xios_handle_command_q, (IMP *)&orig_command_q);
    xios_hook(cls, XIOSCMDH_SELECTOR, (IMP)xios_handle_command_h, (IMP *)&orig_command_h);
    xios_hook(objc_getClass(XIOSCMDTAB_CLASS), XIOSCMDTAB_SELECTOR,
              (IMP)xios_handle_command_tab, (IMP *)&orig_command_tab);
    xios_hook(cls, XIOSCMDSPACE_SELECTOR, (IMP)xios_handle_toggle_search, (IMP *)&orig_toggle_search);
}
