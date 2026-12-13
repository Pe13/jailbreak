/* wifi-bt: what a jailbroken root (or mobile) process can read and change on the iPad's own
 * Wi-Fi and Bluetooth through the private MobileWiFi.framework (C API, XPC to wifid) and
 * BluetoothManager.framework (ObjC, XPC to bluetoothd). Written for the Noctalia Wi-Fi and
 * Bluetooth bridge (x11/docs/handoff/niri-noctalia.md, question 22): which of power, current
 * network, scan, join, known networks, Bluetooth power, devices, discovery and battery work.
 *
 *   wifi-bt syms                 which MobileWiFi entry points dlsym finds
 *   wifi-bt wifi                 power, current network, known networks, one scan
 *   wifi-bt wifi-power 0|1       set Wi-Fi power, then read it back (cuts SSH over Wi-Fi:
 *                                run detached, see wifi-bt-run.sh)
 *   wifi-bt wifi-allow 0|1       set the manager property AllowEnable (the Settings switch)
 *   wifi-bt wifi-devpower 0|1    WiFiDeviceClientSetPower
 *   wifi-bt wifi-rejoin          disassociate, then associate again with the current network
 *                                taken from a scan (a known network, so no password)
 *   wifi-bt wifi-find            is the test network (below) known, in a scan, WPA, current?
 *   wifi-bt wifi-forget          WiFiManagerClientRemoveNetwork on every known entry of the
 *                                test network, then list the known networks again
 *   wifi-bt wifi-join            scan, WiFiNetworkSetPassword with the test password (if
 *                                given), WiFiDeviceClientAssociateAsync, check the current one
 *   wifi-bt wifi-home            if the current network is the test one or none: Wi-Fi on
 *                                (AllowEnable 1), then join the strongest known network in a
 *                                scan that is not the test one (the timed safety net)
 *   wifi-bt wifi-sequence        forget, find, join, find, forget, find, home (question 26);
 *                                with XIOS_PROBE_SAVE=1 the join also calls
 *                                WiFiManagerClientAddNetwork (a plain join is not remembered)
 *     The test network comes from the environment only, never from argv or a file:
 *     XIOS_PROBE_SSID (its name) and XIOS_PROBE_PSK (its password). Output never prints the
 *     password, and prints the test network as [test] (other names masked as below).
 *   wifi-bt bt                   power, paired and connected devices, battery, 8 s discovery
 *   wifi-bt bt-power 0|1         set Bluetooth power, then read it back
 *
 * Network and device names are printed masked (first two characters and the length): the
 * results file is kept in the repo.
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 wifi-bt.c -framework CoreFoundation -lobjc -o wifi-bt
 *        ldid -Swifi-bt-ent.xml wifi-bt     (or plain ldid -S for the no-entitlement case)
 * MobileWiFi has no header in the SDK; the prototypes below are the community ones
 * (gist davidmurray/5007313), checked here against what the calls return. */
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef const void *WiFiManagerRef, *WiFiDeviceClientRef, *WiFiNetworkRef;
/* The error argument is a plain integer (0 or an errno-style code), not the community
 * header's error object: wifi-scan-error.c. */
typedef void (*ScanCB)(WiFiDeviceClientRef, CFArrayRef, int, void *);
typedef void (*AssocCB)(WiFiDeviceClientRef, WiFiNetworkRef, CFDictionaryRef, int, void *);

static void *mw;
#define SYM(name) dlsym(mw, name)

static const char *mask(CFStringRef s, char *buf, size_t n)
{
    char tmp[256] = "";
    if (!s || CFGetTypeID(s) != CFStringGetTypeID()) return "(none)";
    CFStringGetCString(s, tmp, sizeof(tmp), kCFStringEncodingUTF8);
    size_t l = strlen(tmp);
    snprintf(buf, n, "%.2s..(%zu)", tmp, l);
    return buf;
}

static void print_keys(const char *label, CFDictionaryRef d)
{
    if (!d || CFGetTypeID(d) != CFDictionaryGetTypeID()) { printf("%s: (not a dictionary)\n", label); return; }
    CFIndex n = CFDictionaryGetCount(d);
    const void **k = calloc(n, sizeof(*k));
    CFDictionaryGetKeysAndValues(d, k, NULL);
    printf("%s: %ld keys:", label, (long)n);
    for (CFIndex i = 0; i < n && i < 60; i++) {
        char b[96] = "";
        if (CFGetTypeID(k[i]) == CFStringGetTypeID())
            CFStringGetCString(k[i], b, sizeof(b), kCFStringEncodingUTF8);
        printf(" %s", b);
    }
    printf("\n");
    free(k);
}

static const char *syms[] = {
    "WiFiManagerClientCreate", "WiFiManagerClientCopyDevices", "WiFiManagerClientCopyNetworks",
    "WiFiManagerClientGetDevice", "WiFiManagerClientScheduleWithRunLoop",
    "WiFiManagerClientSetPower", "WiFiManagerClientGetPower", "WiFiManagerClientSetProperty",
    "WiFiManagerClientCopyProperty", "WiFiManagerClientRemoveNetwork",
    "WiFiManagerClientRegisterDeviceAttachmentCallback",
    "WiFiDeviceClientGetPower", "WiFiDeviceClientSetPower", "WiFiDeviceClientCopyCurrentNetwork",
    "WiFiDeviceClientScanAsync", "WiFiDeviceClientAssociateAsync", "WiFiDeviceClientDisassociate",
    "WiFiDeviceClientGetInterfaceName", "WiFiDeviceClientCopyProperty",
    "WiFiDeviceClientRegisterLinkCallback", "WiFiDeviceClientRegisterPowerCallback",
    "WiFiNetworkGetSSID", "WiFiNetworkCopyRecord", "WiFiNetworkGetProperty",
    "WiFiNetworkRequiresPassword", "WiFiNetworkIsWPA", "WiFiNetworkCreate",
    "WiFiNetworkSetPassword", "WiFiNetworkCopyPassword", "WiFiManagerClientAddNetwork", NULL,
};

static WiFiManagerRef manager(void)
{
    WiFiManagerRef (*create)(CFAllocatorRef, int) = SYM("WiFiManagerClientCreate");
    void (*sched)(WiFiManagerRef, CFRunLoopRef, CFStringRef) = SYM("WiFiManagerClientScheduleWithRunLoop");
    if (!create) { printf("WiFiManagerClientCreate: missing\n"); exit(1); }
    WiFiManagerRef m = create(kCFAllocatorDefault, 0);
    printf("WiFiManagerClientCreate -> %s\n", m ? "manager" : "NULL");
    if (!m) exit(1);
    if (sched) sched(m, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    return m;
}

static WiFiDeviceClientRef device(WiFiManagerRef m)
{
    CFArrayRef (*devs)(WiFiManagerRef) = SYM("WiFiManagerClientCopyDevices");
    CFArrayRef a = devs ? devs(m) : NULL;
    printf("devices: %ld\n", a ? (long)CFArrayGetCount(a) : -1L);
    if (!a || CFArrayGetCount(a) == 0) return NULL;
    WiFiDeviceClientRef d = CFArrayGetValueAtIndex(a, 0);
    CFStringRef (*ifn)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientGetInterfaceName");
    char b[32] = "";
    if (ifn && ifn(d)) CFStringGetCString(ifn(d), b, sizeof(b), kCFStringEncodingUTF8);
    printf("device 0 interface: %s\n", b);
    return d;
}

static void print_power(WiFiManagerRef m, WiFiDeviceClientRef d)
{
    int (*mp)(WiFiManagerRef) = SYM("WiFiManagerClientGetPower");
    int (*dp)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientGetPower");
    CFPropertyListRef (*cp)(WiFiManagerRef, CFStringRef) = SYM("WiFiManagerClientCopyProperty");
    if (mp) printf("WiFiManagerClientGetPower -> %d\n", mp(m));
    if (dp && d) printf("WiFiDeviceClientGetPower -> %d\n", dp(d));
    if (cp) {
        CFPropertyListRef v = cp(m, CFSTR("AllowEnable"));
        int n = -1;
        if (v && CFGetTypeID(v) == CFNumberGetTypeID()) CFNumberGetValue(v, kCFNumberIntType, &n);
        printf("property AllowEnable -> %s%d\n", !v ? "NULL " : v == kCFBooleanTrue ? "true " :
               v == kCFBooleanFalse ? "false " : CFGetTypeID(v) == CFNumberGetTypeID() ? "number " : "other ", n);
    }
}

static CFStringRef current_ssid;
static WiFiNetworkRef scan_match;
static int scan_done;

static void scan_cb(WiFiDeviceClientRef d, CFArrayRef res, int err, void *ctx)
{
    (void)d; (void)ctx;
    CFStringRef (*ssid)(WiFiNetworkRef) = SYM("WiFiNetworkGetSSID");
    CFDictionaryRef (*rec)(WiFiNetworkRef) = SYM("WiFiNetworkCopyRecord");
    printf("scan callback: error %ld, %ld networks\n", (long)err,
           res ? (long)CFArrayGetCount(res) : -1L);
    for (CFIndex i = 0; res && i < CFArrayGetCount(res); i++) {
        WiFiNetworkRef n = CFArrayGetValueAtIndex(res, i);
        CFStringRef s = ssid ? ssid(n) : NULL;
        if (i == 0 && rec) { CFDictionaryRef r = rec(n); print_keys("scan record 0", r); if (r) CFRelease(r); }
        if (s && current_ssid && CFEqual(s, current_ssid)) { scan_match = CFRetain(n); }
    }
    printf("current network in scan: %s\n", scan_match ? "yes" : "no");
    scan_done = 1;
    CFRunLoopStop(CFRunLoopGetCurrent());
}

static void run_for(double s) { CFRunLoopRunInMode(kCFRunLoopDefaultMode, s, false); }

static void scan(WiFiDeviceClientRef d)
{
    void (*sa)(WiFiDeviceClientRef, CFDictionaryRef, ScanCB, uint32_t) = SYM("WiFiDeviceClientScanAsync");
    if (!sa) { printf("WiFiDeviceClientScanAsync: missing\n"); return; }
    CFDictionaryRef opts = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    sa(d, opts, scan_cb, 0);
    for (int i = 0; i < 20 && !scan_done; i++) run_for(1.0);
    if (!scan_done) printf("scan: no callback in 20 s\n");
}

static void wifi(int with_scan)
{
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    print_power(m, d);
    char b[64];
    WiFiNetworkRef (*cur)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientCopyCurrentNetwork");
    CFStringRef (*ssid)(WiFiNetworkRef) = SYM("WiFiNetworkGetSSID");
    CFDictionaryRef (*rec)(WiFiNetworkRef) = SYM("WiFiNetworkCopyRecord");
    WiFiNetworkRef c = (d && cur) ? cur(d) : NULL;
    if (c && ssid) current_ssid = ssid(c);
    printf("current network: %s\n", c ? mask(current_ssid, b, sizeof b) : "none");
    if (c && rec) { CFDictionaryRef r = rec(c); print_keys("current record", r); if (r) CFRelease(r); }
    CFArrayRef (*nets)(WiFiManagerRef) = SYM("WiFiManagerClientCopyNetworks");
    CFArrayRef kn = nets ? nets(m) : NULL;
    printf("known networks: %ld\n", kn ? (long)CFArrayGetCount(kn) : -1L);
    for (CFIndex i = 0; kn && i < CFArrayGetCount(kn) && i < 3; i++)
        printf("  known %ld: %s\n", (long)i, mask(ssid(CFArrayGetValueAtIndex(kn, i)), b, sizeof b));
    if (with_scan && d) scan(d);
}

static void wifi_power(int on)
{
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    print_power(m, d);
    void (*sp)(WiFiManagerRef, int) = SYM("WiFiManagerClientSetPower");
    if (!sp) { printf("WiFiManagerClientSetPower: missing\n"); return; }
    sp(m, on);
    printf("WiFiManagerClientSetPower(%d) called\n", on);
    run_for(4.0);
    print_power(m, d);
}

/* The Settings switch: the manager property AllowEnable (a CFNumber 0/1), or the device power. */
static void wifi_allow(int on, int device_power)
{
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    print_power(m, d);
    if (device_power) {
        void (*dp)(WiFiDeviceClientRef, int) = SYM("WiFiDeviceClientSetPower");
        dp(d, on);
        printf("WiFiDeviceClientSetPower(%d) called\n", on);
    } else {
        void (*sp)(WiFiManagerRef, CFStringRef, CFPropertyListRef) = SYM("WiFiManagerClientSetProperty");
        CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &on);
        sp(m, CFSTR("AllowEnable"), v);
        CFRelease(v);
        printf("WiFiManagerClientSetProperty(AllowEnable, %d) called\n", on);
    }
    run_for(4.0);
    print_power(m, d);
}

static int assoc_done;
static void assoc_cb(WiFiDeviceClientRef d, WiFiNetworkRef n, CFDictionaryRef info, int err, void *ctx)
{
    (void)d; (void)n; (void)info; (void)ctx;
    printf("associate callback: error %ld\n", (long)err);
    assoc_done = 1;
    CFRunLoopStop(CFRunLoopGetCurrent());
}

static void wifi_rejoin(void)
{
    wifi(1);
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    if (!d || !scan_match) { printf("rejoin: no current network found in the scan, not tried\n"); return; }
    void (*dis)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientDisassociate");
    void (*as)(WiFiDeviceClientRef, WiFiNetworkRef, AssocCB, CFDictionaryRef) = SYM("WiFiDeviceClientAssociateAsync");
    WiFiNetworkRef (*cur)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientCopyCurrentNetwork");
    dis(d);
    run_for(3.0);
    printf("after disassociate: current network %s\n", cur(d) ? "present" : "none");
    as(d, scan_match, assoc_cb, NULL);
    for (int i = 0; i < 30 && !assoc_done; i++) run_for(1.0);
    if (!assoc_done) printf("associate: no callback in 30 s\n");
    run_for(2.0);
    printf("after associate: current network %s\n", cur(d) ? "present" : "none");
}

/* ---- Joining a new WPA network and forgetting it (question 26) ---- */
static CFStringRef test_ssid;   /* from XIOS_PROBE_SSID */
static CFStringRef test_psk;    /* from XIOS_PROBE_PSK, never printed */

static int is_test(WiFiNetworkRef n)
{
    CFStringRef (*ssid)(WiFiNetworkRef) = SYM("WiFiNetworkGetSSID");
    CFStringRef s = n ? ssid(n) : NULL;
    return s && test_ssid && CFEqual(s, test_ssid);
}

static const char *name_of(WiFiNetworkRef n, char *b, size_t len)
{
    CFStringRef (*ssid)(WiFiNetworkRef) = SYM("WiFiNetworkGetSSID");
    if (!n) return "none";
    if (is_test(n)) return "[test]";
    return mask(ssid(n), b, len);
}

static int count_test_known(WiFiManagerRef m)
{
    CFArrayRef (*nets)(WiFiManagerRef) = SYM("WiFiManagerClientCopyNetworks");
    CFArrayRef kn = nets(m);
    int c = 0;
    for (CFIndex i = 0; kn && i < CFArrayGetCount(kn); i++)
        if (is_test(CFArrayGetValueAtIndex(kn, i))) c++;
    printf("known networks: %ld, entries of the test network: %d\n", kn ? (long)CFArrayGetCount(kn) : -1L, c);
    if (kn) CFRelease(kn);
    return c;
}

static CFArrayRef scan_result;
static void scan_keep_cb(WiFiDeviceClientRef d, CFArrayRef res, int err, void *ctx)
{
    (void)d; (void)ctx;
    printf("scan: error %ld, %ld networks\n", (long)err, res ? (long)CFArrayGetCount(res) : -1L);
    scan_result = res ? CFRetain(res) : NULL;
    scan_done = 1;
    CFRunLoopStop(CFRunLoopGetCurrent());
}

static CFArrayRef scan_all(WiFiDeviceClientRef d)
{
    void (*sa)(WiFiDeviceClientRef, CFDictionaryRef, ScanCB, uint32_t) = SYM("WiFiDeviceClientScanAsync");
    for (int attempt = 0; attempt < 3; attempt++) {
        if (scan_result) { CFRelease(scan_result); scan_result = NULL; }
        scan_done = 0;
        CFDictionaryRef opts = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        sa(d, opts, scan_keep_cb, 0);
        CFRelease(opts);
        for (int i = 0; i < 20 && !scan_done; i++) run_for(1.0);
        if (scan_result && CFArrayGetCount(scan_result) > 0) return scan_result;
        run_for(2.0);
    }
    return scan_result;
}

static int rssi_of(WiFiNetworkRef n)
{
    CFPropertyListRef (*gp)(WiFiNetworkRef, CFStringRef) = SYM("WiFiNetworkGetProperty");
    CFTypeRef v = gp ? gp(n, CFSTR("RSSI")) : NULL;
    int r = -200;
    if (v && CFGetTypeID(v) == CFNumberGetTypeID()) CFNumberGetValue(v, kCFNumberIntType, &r);
    return r;
}

static void print_current(WiFiDeviceClientRef d)
{
    WiFiNetworkRef (*cur)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientCopyCurrentNetwork");
    char b[64];
    WiFiNetworkRef c = cur(d);
    printf("current network: %s\n", name_of(c, b, sizeof b));
    if (c) CFRelease(c);
}

static void wifi_find(void)
{
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    int (*wpa)(WiFiNetworkRef) = SYM("WiFiNetworkIsWPA");
    int (*pw)(WiFiNetworkRef) = SYM("WiFiNetworkRequiresPassword");
    print_power(m, d);
    print_current(d);
    count_test_known(m);
    CFArrayRef res = scan_all(d);
    int seen = 0;
    for (CFIndex i = 0; res && i < CFArrayGetCount(res); i++) {
        WiFiNetworkRef n = CFArrayGetValueAtIndex(res, i);
        if (!is_test(n)) continue;
        seen = 1;
        printf("test network in scan: RSSI %d, IsWPA %d, RequiresPassword %d\n", rssi_of(n),
               wpa ? wpa(n) : -1, pw ? pw(n) : -1);
    }
    if (!seen) printf("test network in scan: no\n");
}

static void wifi_forget(void)
{
    WiFiManagerRef m = manager();
    CFArrayRef (*nets)(WiFiManagerRef) = SYM("WiFiManagerClientCopyNetworks");
    void (*rm)(WiFiManagerRef, WiFiNetworkRef) = SYM("WiFiManagerClientRemoveNetwork");
    int before = count_test_known(m);
    CFArrayRef kn = nets(m);
    for (CFIndex i = 0; kn && i < CFArrayGetCount(kn); i++) {
        WiFiNetworkRef n = CFArrayGetValueAtIndex(kn, i);
        if (!is_test(n)) continue;
        rm(m, n);   /* returns nothing useful (garbage seen): check the list instead */
        printf("WiFiManagerClientRemoveNetwork([test]) called\n");
    }
    if (kn) CFRelease(kn);
    run_for(3.0);
    int after = count_test_known(m);
    printf("forget: %d entries before, %d after\n", before, after);
}

static int wifi_join(void)
{
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    void (*setpw)(WiFiNetworkRef, CFStringRef) = SYM("WiFiNetworkSetPassword");
    void (*as)(WiFiDeviceClientRef, WiFiNetworkRef, AssocCB, CFDictionaryRef) = SYM("WiFiDeviceClientAssociateAsync");
    WiFiNetworkRef (*cur)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientCopyCurrentNetwork");
    print_current(d);
    count_test_known(m);
    CFArrayRef res = scan_all(d);
    WiFiNetworkRef target = NULL;
    for (CFIndex i = 0; res && i < CFArrayGetCount(res); i++) {
        WiFiNetworkRef n = CFArrayGetValueAtIndex(res, i);
        if (is_test(n) && (!target || rssi_of(n) > rssi_of(target))) target = n;
    }
    if (!target) { printf("join: test network not in the scan, not tried\n"); return 1; }
    if (test_psk) {
        if (!setpw) { printf("WiFiNetworkSetPassword: missing\n"); return 1; }
        setpw(target, test_psk);
        printf("WiFiNetworkSetPassword([test], <password from the environment>) called\n");
    } else printf("no password given\n");
    assoc_done = 0;
    as(d, target, assoc_cb, NULL);
    for (int i = 0; i < 45 && !assoc_done; i++) run_for(1.0);
    if (!assoc_done) printf("associate: no callback in 45 s\n");
    int ok = 0;
    for (int i = 0; i < 10 && !ok; i++) {
        WiFiNetworkRef c = cur(d);
        ok = is_test(c);
        if (c) CFRelease(c);
        if (!ok) run_for(1.0);
    }
    print_current(d);
    printf("join: %s\n", ok ? "connected to [test]" : "not connected to [test]");
    run_for(5.0);
    count_test_known(m);
    if (ok && getenv("XIOS_PROBE_SAVE")) {
        /* A join through AssociateAsync is not remembered (seen 2026-12-10): add it the way
         * the bridge would for iwd's KnownNetwork. */
        void (*add)(WiFiManagerRef, WiFiNetworkRef) = SYM("WiFiManagerClientAddNetwork");
        add(m, target);
        printf("WiFiManagerClientAddNetwork([test]) called\n");
        run_for(3.0);
        count_test_known(m);
    }
    return ok ? 0 : 1;
}

static void wifi_home(void)
{
    WiFiManagerRef m = manager();
    WiFiDeviceClientRef d = device(m);
    WiFiNetworkRef (*cur)(WiFiDeviceClientRef) = SYM("WiFiDeviceClientCopyCurrentNetwork");
    void (*sp)(WiFiManagerRef, CFStringRef, CFPropertyListRef) = SYM("WiFiManagerClientSetProperty");
    CFArrayRef (*nets)(WiFiManagerRef) = SYM("WiFiManagerClientCopyNetworks");
    CFStringRef (*ssid)(WiFiNetworkRef) = SYM("WiFiNetworkGetSSID");
    void (*as)(WiFiDeviceClientRef, WiFiNetworkRef, AssocCB, CFDictionaryRef) = SYM("WiFiDeviceClientAssociateAsync");
    int one = 1;
    CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &one);
    sp(m, CFSTR("AllowEnable"), v);   /* Wi-Fi on, a no-op when it already is */
    CFRelease(v);
    run_for(3.0);
    char b[64];
    WiFiNetworkRef c = cur(d);
    int need = !c || is_test(c);
    printf("home: current %s, %s\n", name_of(c, b, sizeof b), need ? "rejoining a usual network" : "nothing to do");
    if (c) CFRelease(c);
    if (!need) return;
    CFArrayRef kn = nets(m);
    CFArrayRef res = scan_all(d);
    WiFiNetworkRef best = NULL;
    for (CFIndex i = 0; res && i < CFArrayGetCount(res); i++) {
        WiFiNetworkRef n = CFArrayGetValueAtIndex(res, i);
        if (is_test(n)) continue;
        int known = 0;
        for (CFIndex j = 0; kn && j < CFArrayGetCount(kn); j++)
            if (CFEqual(ssid(n), ssid(CFArrayGetValueAtIndex(kn, j)))) known = 1;
        if (known && (!best || rssi_of(n) > rssi_of(best))) best = n;
    }
    if (!best) { printf("home: no known network in the scan\n"); return; }
    printf("home: joining %s (RSSI %d)\n", name_of(best, b, sizeof b), rssi_of(best));
    assoc_done = 0;
    as(d, best, assoc_cb, NULL);
    for (int i = 0; i < 45 && !assoc_done; i++) run_for(1.0);
    run_for(3.0);
    print_current(d);
}

static void wifi_sequence(void)
{
    /* Forgetting first removes the owner's saved entry: only do it when the network is in
     * range, so the join that follows can put it back. */
    printf("== 0. is the test network in range?\n");
    WiFiDeviceClientRef d0 = device(manager());
    CFArrayRef res = scan_all(d0);
    int seen = 0;
    for (CFIndex i = 0; res && i < CFArrayGetCount(res); i++) seen |= is_test(CFArrayGetValueAtIndex(res, i));
    if (!seen) { printf("test network not in the scan: stopping before any change\n"); return; }
    printf("== 1. forget the test network\n"); wifi_forget();
    printf("== 2. check\n"); wifi_find();
    printf("== 3. join with the password\n"); int r = wifi_join();
    if (r == 0) { printf("== 4. stay 15 s\n"); run_for(15.0); print_current(device(manager())); }
    printf("== 5. forget again\n"); wifi_forget();
    printf("== 6. back to a usual network\n"); wifi_home();
    printf("== 7. check\n"); wifi_find();
}

/* ---- Bluetooth ---- */
#define MSG(ret, ...) ((ret (*)(id, SEL, ##__VA_ARGS__))objc_msgSend)
typedef struct objc_object *id;

static int discovered;
static void bt_note(CFNotificationCenterRef c, void *o, CFNotificationName name, const void *obj, CFDictionaryRef ui)
{
    (void)c; (void)o; (void)obj; (void)ui;
    char b[128] = "";
    CFStringGetCString(name, b, sizeof b, kCFStringEncodingUTF8);
    if (strstr(b, "Discovered")) discovered++;
}

static void bt_list(id bt, const char *sel)
{
    SEL s = sel_registerName(sel);
    if (!class_respondsToSelector(object_getClass(bt), s)) { printf("%s: not implemented\n", sel); return; }
    CFArrayRef a = (CFArrayRef)MSG(id)(bt, s);
    printf("%s: %ld\n", sel, a ? (long)CFArrayGetCount(a) : -1L);
    for (CFIndex i = 0; a && i < CFArrayGetCount(a); i++) {
        id dev = (id)CFArrayGetValueAtIndex(a, i);
        char b[64];
        CFStringRef nm = (CFStringRef)MSG(id)(dev, sel_registerName("name"));
        int conn = MSG(BOOL)(dev, sel_registerName("connected"));
        int paired = MSG(BOOL)(dev, sel_registerName("paired"));
        unsigned cod = MSG(unsigned)(dev, sel_registerName("majorClass"));
        int batt = -1;
        if (class_respondsToSelector(object_getClass(dev), sel_registerName("batteryLevel")))
            batt = MSG(int)(dev, sel_registerName("batteryLevel"));
        printf("  %s connected=%d paired=%d majorClass=0x%x batteryLevel=%d\n",
               mask(nm, b, sizeof b), conn, paired, cod, batt);
    }
}

static id bt_open(void)
{
    if (!dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_NOW)) {
        printf("dlopen BluetoothManager: %s\n", dlerror()); exit(1);
    }
    id cls = (id)objc_getClass("BluetoothManager");
    id bt = MSG(id)(cls, sel_registerName("sharedInstance"));
    printf("BluetoothManager sharedInstance -> %s\n", bt ? "object" : "nil");
    if (!bt) exit(1);
    run_for(2.0);   /* it attaches to bluetoothd asynchronously */
    return bt;
}

static void bt_state(id bt)
{
    printf("available=%d powered=%d enabled=%d\n",
           MSG(BOOL)(bt, sel_registerName("available")), MSG(BOOL)(bt, sel_registerName("powered")),
           MSG(BOOL)(bt, sel_registerName("enabled")));
}

static void bt(void)
{
    id b = bt_open();
    bt_state(b);
    bt_list(b, "pairedDevices");
    bt_list(b, "connectedDevices");
    CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(), NULL, bt_note,
                                    CFSTR("BluetoothDeviceDiscoveredNotification"), NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    MSG(void, BOOL)(b, sel_registerName("setDeviceScanningEnabled:"), 1);
    run_for(8.0);
    printf("discovery 8 s: scanning=%d, %d discovered notifications\n",
           MSG(BOOL)(b, sel_registerName("deviceScanningEnabled")), discovered);
    MSG(void, BOOL)(b, sel_registerName("setDeviceScanningEnabled:"), 0);
    run_for(1.0);
}

static void bt_power(int on)
{
    id b = bt_open();
    bt_state(b);
    MSG(void, BOOL)(b, sel_registerName("setPowered:"), on);
    MSG(void, BOOL)(b, sel_registerName("setEnabled:"), on);
    printf("setPowered:%d setEnabled:%d called\n", on, on);
    run_for(4.0);
    bt_state(b);
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    printf("uid=%d\n", getuid());
    mw = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_NOW);
    if (!mw) { printf("dlopen MobileWiFi: %s\n", dlerror()); return 1; }
    const char *mode = argc > 1 ? argv[1] : "syms";
    const char *e = getenv("XIOS_PROBE_SSID");
    if (e && *e) test_ssid = CFStringCreateWithCString(NULL, e, kCFStringEncodingUTF8);
    e = getenv("XIOS_PROBE_PSK");
    if (e && *e) test_psk = CFStringCreateWithCString(NULL, e, kCFStringEncodingUTF8);
    unsetenv("XIOS_PROBE_PSK");
    if (!strncmp(mode, "wifi-", 5) && strcmp(mode, "wifi-power") && strcmp(mode, "wifi-allow") &&
        strcmp(mode, "wifi-devpower") && strcmp(mode, "wifi-rejoin") && !test_ssid) {
        fprintf(stderr, "set XIOS_PROBE_SSID\n"); return 2;
    }
    if (!strcmp(mode, "syms")) {
        for (int i = 0; syms[i]; i++) printf("%-50s %s\n", syms[i], SYM(syms[i]) ? "found" : "missing");
    } else if (!strcmp(mode, "wifi")) wifi(1);
    else if (!strcmp(mode, "wifi-power") && argc > 2) wifi_power(atoi(argv[2]));
    else if (!strcmp(mode, "wifi-allow") && argc > 2) wifi_allow(atoi(argv[2]), 0);
    else if (!strcmp(mode, "wifi-devpower") && argc > 2) wifi_allow(atoi(argv[2]), 1);
    else if (!strcmp(mode, "wifi-rejoin")) wifi_rejoin();
    else if (!strcmp(mode, "wifi-find")) wifi_find();
    else if (!strcmp(mode, "wifi-forget")) wifi_forget();
    else if (!strcmp(mode, "wifi-join")) return wifi_join();
    else if (!strcmp(mode, "wifi-home")) wifi_home();
    else if (!strcmp(mode, "wifi-sequence")) wifi_sequence();
    else if (!strcmp(mode, "bt")) bt();
    else if (!strcmp(mode, "bt-power") && argc > 2) bt_power(atoi(argv[2]));
    else { fprintf(stderr, "usage: see the header\n"); return 2; }
    return 0;
}
