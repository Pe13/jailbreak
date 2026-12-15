#import "KRRootViewController.h"
#import "KRConfig.h"
#import "KRHID.h"
#import "KRKeyNames.h"
#import "KRRoot.h"
#import "KRStore.h"
#import "KRTestViewController.h"

/* Two sections per keyboard (connected, or with saved remaps):
 *   Remaps:   switch, the pairs iOS applies (its Modifier Keys list), "Add Remap"
 *   Fn layer: switch, Fn key, Fn lock key, the Fn pairs, "Add Fn Remap", "Restore Default Row"
 * The Fn layer is applied by keyremapd, installed when the first layer is switched on and
 * removed when the last is switched off. */
typedef NS_ENUM(NSInteger, KRRow) {
    KRRowSwitch, KRRowPair, KRRowAdd,
    KRRowFnSwitch, KRRowFnKey, KRRowFnLock, KRRowFnPair, KRRowFnAdd, KRRowFnReset,
};

static NSString *const kSrc = @"HIDKeyboardModifierMappingSrc";
static NSString *const kDst = @"HIDKeyboardModifierMappingDst";

@interface KRRootViewController ()
@property (nonatomic, copy) NSArray<NSString *> *keys;
@property (nonatomic, copy) NSDictionary<NSString *, KRKeyboard *> *connected;
@property (nonatomic, weak) UIAlertController *waiting;
@end

@implementation KRRootViewController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"KeyRemap";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                      target:self action:@selector(reload)];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Key Tester" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(openTester)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
                                               name:UIApplicationDidBecomeActiveNotification object:nil];
    [self reload];
}

- (void)openTester
{
    [self.navigationController pushViewController:[KRTestViewController new] animated:YES];
}

- (void)reload
{
    NSMutableDictionary *c = [NSMutableDictionary dictionary];
    for (KRKeyboard *kb in [KRHID.shared keyboards]) c[kb.prefKey] = kb;
    self.connected = c;
    NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSetWithArray:[c.allKeys sortedArrayUsingSelector:@selector(compare:)]];
    [keys addObjectsFromArray:[KRStore knownKeys]];
    self.keys = keys.array;
    /* Put the saved remaps on the connected keyboards again, in case the live list lost them. */
    if (!KRHID.shared.capturing) {
        for (NSString *key in c) {
            [self ensureFnPairFor:key];
            if ([KRStore isEnabled:key] && [KRStore pairsFor:key].count)
                [KRHID.shared applyPairs:[KRStore pairsFor:key] toKeyboard:c[key]];
        }
    }
    [self.tableView reloadData];
}

/* An Fn layer set up before 0.5.4 has no FnKey -> KR_FN_CODE pair (KRConfig.h); 0.5.2 and
 * 0.5.3 gave it FnKey -> Globe, dropped here. */
- (void)ensureFnPairFor:(NSString *)key
{
    NSMutableDictionary *fn = [[KRStore fnFor:key] mutableCopy];
    NSNumber *code = fn[@KR_FN_KEY];
    if (![fn[@KR_FN_ENABLED] boolValue] || code.unsignedLongLongValue == KR_GLOBE) return;
    for (NSDictionary *p in [KRStore pairsFor:key])
        if ([p[kSrc] isEqual:code] && [p[kDst] isEqual:@(KR_FN_CODE)]) return;
    NSMutableArray *pairs = [[KRStore pairsFor:key] mutableCopy];
    [pairs removeObject:@{ kSrc: code, kDst: @(KR_GLOBE) }];
    [KRStore setPairs:pairs for:key];
    [self claimFnKey:code key:key into:fn];
    [KRStore setFn:fn for:key];
}

/* Live now, and again a second later: once, right after the saved setting changed, the live
 * list was seen reset to Settings' pairs (keyboard.md item 6). */
- (void)apply:(NSArray *)live to:(NSString *)key
{
    KRKeyboard *kb = self.connected[key];
    if (kb) {
        [KRHID.shared applyPairs:live toKeyboard:kb];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (KRHID.shared.capturing) return;  /* its end puts the saved list back */
            NSArray *now = [KRStore isEnabled:key] ? [KRStore pairsFor:key] : @[];
            if (![KRHID.shared applyPairs:now toKeyboard:kb] && !self.presentedViewController)
                [self alert:@"Saved, but not applied yet"
                    message:@"The keyboard did not take the change. Detach and reattach it: iOS "
                            @"applies the saved remaps when it connects."];
        });
    }
    [self.tableView reloadData];
}

- (void)alert:(NSString *)title message:(NSString *)message
{
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - Row model

- (NSString *)keyForSection:(NSInteger)section { return self.keys[section / 2]; }
- (BOOL)isFnSection:(NSInteger)section { return section % 2 == 1; }

- (KRRow)rowKind:(NSIndexPath *)ip index:(NSInteger *)index
{
    NSString *key = [self keyForSection:ip.section];
    BOOL connected = self.connected[key] != nil;
    NSInteger r = ip.row;
    if (![self isFnSection:ip.section]) {
        NSInteger n = (NSInteger)[KRStore pairsFor:key].count;
        if (r == 0) return KRRowSwitch;
        if (r <= n) { if (index) *index = r - 1; return KRRowPair; }
        return KRRowAdd;
    }
    NSDictionary *fn = [KRStore fnFor:key];
    if (r == 0) return KRRowFnSwitch;
    if (r == 1) return KRRowFnKey;
    if (r == 2) return KRRowFnLock;
    NSInteger n = (NSInteger)[fn[@KR_FN_PAIRS] count];
    if (r - 3 < n) { if (index) *index = r - 3; return KRRowFnPair; }
    if (connected && r - 3 == n) return KRRowFnAdd;
    return KRRowFnReset;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return MAX(self.keys.count * 2, 1); }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section
{
    if (!self.keys.count) return 0;
    NSString *key = [self keyForSection:section];
    BOOL connected = self.connected[key] != nil;
    if (![self isFnSection:section]) return 1 + [KRStore pairsFor:key].count + (connected ? 1 : 0);
    NSDictionary *fn = [KRStore fnFor:key];
    if (![fn[@KR_FN_ENABLED] boolValue]) return 1;
    return 3 + [fn[@KR_FN_PAIRS] count] + (connected ? 1 : 0) + 1;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)section
{
    if (!self.keys.count) return @"No hardware keyboard connected";
    NSString *key = [self keyForSection:section];
    if ([self isFnSection:section]) return @"Fn layer";
    KRKeyboard *kb = self.connected[key];
    return kb ? [NSString stringWithFormat:@"%@ (%@)", kb.name, key]
              : [NSString stringWithFormat:@"Keyboard %@ (not connected)", key];
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)section
{
    if (!self.keys.count) return nil;
    if (![self isFnSection:section])
        return @"Kept in iOS's own keyboard settings, which iOS applies whenever the keyboard "
               @"connects: they last across reboots with nothing running. Settings > General > "
               @"Keyboard > Hardware Keyboard > Modifier Keys edits the same list.";
    NSString *key = [self keyForSection:section];
    NSDictionary *fn = [KRStore fnFor:key];
    NSString *status = KRHelperInstalled() ? @"installed" : @"not installed";
    if (![fn[@KR_FN_ENABLED] boolValue])
        return [NSString stringWithFormat:@"While the Fn key is held, or Fn lock is on, these remaps "
               @"apply (default: the top row as F1-F12). Needs the jailbreak: a small helper, "
               @"keyremapd, started at boot (%@).", status];
    return [NSString stringWithFormat:@"Fn + %@ toggles Fn lock. A normal remap of the Fn key is "
           @"replaced while the layer is on. For iOS the Fn key is a Globe key. Helper keyremapd: %@.",
           KRKeyName([fn[@KR_FN_LOCK_KEY] unsignedLongLongValue]), status];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip
{
    NSString *key = [self keyForSection:ip.section];
    NSDictionary *fn = [KRStore fnFor:key];
    NSInteger i = 0;
    KRRow kind = [self rowKind:ip index:&i];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    switch (kind) {
    case KRRowSwitch:
    case KRRowFnSwitch: {
        cell.textLabel.text = kind == KRRowSwitch ? @"Remapping" : @"Fn Layer";
        UISwitch *sw = [UISwitch new];
        sw.on = kind == KRRowSwitch ? [KRStore isEnabled:key] : [fn[@KR_FN_ENABLED] boolValue];
        sw.tag = ip.section;
        [sw addTarget:self action:kind == KRRowSwitch ? @selector(toggled:) : @selector(fnToggled:)
            forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        break;
    }
    case KRRowPair:
    case KRRowFnPair: {
        NSDictionary *p = kind == KRRowPair ? [KRStore pairsFor:key][i] : fn[@KR_FN_PAIRS][i];
        NSString *src = KRKeyName([p[kSrc] unsignedLongLongValue]);
        cell.textLabel.text = kind == KRRowPair ? src : [@"Fn + " stringByAppendingString:src];
        cell.detailTextLabel.text = [@"→ " stringByAppendingString:KRKeyName([p[kDst] unsignedLongLongValue])];
        break;
    }
    case KRRowFnKey:
    case KRRowFnLock:
        cell.textLabel.text = kind == KRRowFnKey ? @"Fn Key" : @"Fn Lock";
        cell.detailTextLabel.text = kind == KRRowFnKey
            ? KRKeyName([fn[@KR_FN_KEY] unsignedLongLongValue])
            : [@"Fn + " stringByAppendingString:KRKeyName([fn[@KR_FN_LOCK_KEY] unsignedLongLongValue])];
        if (self.connected[key]) {
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        }
        break;
    case KRRowAdd:
    case KRRowFnAdd:
    case KRRowFnReset:
        cell.textLabel.text = kind == KRRowAdd ? @"Add Remap…" : kind == KRRowFnAdd ? @"Add Fn Remap…"
                                                                                    : @"Restore Default Top Row";
        cell.textLabel.textColor = self.view.tintColor;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        break;
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip
{
    NSInteger i = 0;
    KRRow kind = [self rowKind:ip index:&i];
    if (kind == KRRowPair) {  /* the Fn key's own pair goes with the layer */
        NSString *key = [self keyForSection:ip.section];
        NSDictionary *fn = [KRStore fnFor:key];
        return !([fn[@KR_FN_ENABLED] boolValue] && [[KRStore pairsFor:key][i][kSrc] isEqual:fn[@KR_FN_KEY]]);
    }
    return kind == KRRowFnPair;
}

- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)ip
{
    NSString *key = [self keyForSection:ip.section];
    NSInteger i = 0;
    if ([self rowKind:ip index:&i] == KRRowPair) {
        NSMutableArray *pairs = [[KRStore pairsFor:key] mutableCopy];
        [pairs removeObjectAtIndex:i];
        [self apply:[KRStore setPairs:pairs for:key] to:key];
        return;
    }
    NSMutableDictionary *fn = [[KRStore fnFor:key] mutableCopy];
    NSMutableArray *pairs = [fn[@KR_FN_PAIRS] mutableCopy];
    [pairs removeObjectAtIndex:i];
    fn[@KR_FN_PAIRS] = pairs;
    [KRStore setFn:fn for:key];
    [self.tableView reloadData];
}

- (void)toggled:(UISwitch *)sw
{
    NSString *key = [self keyForSection:sw.tag];
    [self apply:[KRStore setEnabled:sw.on for:key] to:key];
}

/* Normal remaps of the Fn key would hide it from keyremapd (Settings' Globe -> Esc did). They
 * are kept in the layer's settings (RemovedPairs) and put back when the layer is switched off
 * or another Fn key is chosen. An Fn key other than Globe gets the pair FnKey -> KR_FN_CODE instead
 * (KRConfig.h). */
- (void)claimFnKey:(NSNumber *)code key:(NSString *)key into:(NSMutableDictionary *)fn
{
    NSMutableArray *pairs = [[KRStore pairsFor:key] mutableCopy];
    NSIndexSet *hit = [pairs indexesOfObjectsPassingTest:^BOOL(NSDictionary *p, NSUInteger i, BOOL *stop) {
        return [p[kSrc] isEqual:code];
    }];
    BOOL globe = code.unsignedLongLongValue == KR_GLOBE;
    if (!hit.count && globe) return;
    if (hit.count) {
        NSMutableArray *removed = [fn[@"RemovedPairs"] mutableCopy] ?: [NSMutableArray array];
        [removed addObjectsFromArray:[pairs objectsAtIndexes:hit]];
        fn[@"RemovedPairs"] = removed;
        [pairs removeObjectsAtIndexes:hit];
    }
    if (!globe) [pairs addObject:@{ kSrc: code, kDst: @(KR_FN_CODE) }];
    [self apply:[KRStore setPairs:pairs for:key] to:key];
}

- (void)restoreRemovedFor:(NSString *)key from:(NSMutableDictionary *)fn
{
    NSArray *removed = fn[@"RemovedPairs"];
    [fn removeObjectForKey:@"RemovedPairs"];
    NSMutableArray *pairs = [[KRStore pairsFor:key] mutableCopy];
    NSIndexSet *own = [pairs indexesOfObjectsPassingTest:^BOOL(NSDictionary *p, NSUInteger i, BOOL *stop) {
        return [p[kSrc] isEqual:fn[@KR_FN_KEY]] && [p[kDst] isEqual:@(KR_FN_CODE)];
    }];
    if (!removed.count && !own.count) return;
    [pairs removeObjectsAtIndexes:own];
    for (NSDictionary *r in removed) {
        BOOL taken = NO;  /* a remap of that key made since wins */
        for (NSDictionary *p in pairs) taken = taken || [p[kSrc] isEqual:r[kSrc]];
        if (!taken) [pairs addObject:r];
    }
    [self apply:[KRStore setPairs:pairs for:key] to:key];
}

- (void)fnToggled:(UISwitch *)sw
{
    NSString *key = [self keyForSection:sw.tag];
    NSMutableDictionary *fn = [[KRStore fnFor:key] mutableCopy];
    if (sw.on && !KRHelperInstalled()) {
        NSString *out = nil;
        int rc = KRRunHelperAsRoot(@[@"install"], &out);
        if (rc != 0 || !KRHelperInstalled()) {
            sw.on = NO;
            [self alert:@"Could not install the helper"
                message:[NSString stringWithFormat:@"keyremapd install: %d %@", rc, out ?: @""]];
            return;
        }
    }
    fn[@KR_FN_ENABLED] = @(sw.on);
    if (sw.on) [self claimFnKey:fn[@KR_FN_KEY] key:key into:fn];
    else [self restoreRemovedFor:key from:fn];
    [KRStore setFn:fn for:key];
    if (!sw.on && ![KRStore anyFnEnabled] && KRHelperInstalled()) {
        NSString *out = nil;
        int rc = KRRunHelperAsRoot(@[@"uninstall"], &out);
        if (rc != 0) [self alert:@"Could not remove the helper"
                         message:[NSString stringWithFormat:@"keyremapd uninstall: %d %@", rc, out ?: @""]];
    }
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip
{
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *key = [self keyForSection:ip.section];
    UIView *anchor = [tv cellForRowAtIndexPath:ip];
    KRRow kind = [self rowKind:ip index:NULL];
    if (!self.connected[key] && kind != KRRowFnReset) return;
    switch (kind) {
    case KRRowAdd: {
        [self capture:@"Press the key to remap" key:key lift:YES then:^(NSArray<NSNumber *> *src) {
            [self chooseTargetFor:src key:key anchor:anchor fn:NO];
        }];
        break;
    }
    case KRRowFnAdd: {
        [self capture:@"Press the key to remap while Fn is held" key:key lift:NO then:^(NSArray<NSNumber *> *src) {
            [self chooseTargetFor:src key:key anchor:anchor fn:YES];
        }];
        break;
    }
    case KRRowFnKey:
    case KRRowFnLock: {
        [self capture:kind == KRRowFnKey ? @"Press the key to use as Fn" : @"Press the key that, with Fn, toggles Fn lock"
                  key:key lift:kind == KRRowFnKey then:^(NSArray<NSNumber *> *codes) {
            NSMutableDictionary *fn = [[KRStore fnFor:key] mutableCopy];
            if (kind == KRRowFnKey && [fn[@KR_FN_ENABLED] boolValue]) {
                [self restoreRemovedFor:key from:fn];
                [self claimFnKey:codes.firstObject key:key into:fn];
            }
            fn[kind == KRRowFnKey ? @KR_FN_KEY : @KR_FN_LOCK_KEY] = codes.firstObject;
            [KRStore setFn:fn for:key];
            [self.tableView reloadData];
        }];
        break;
    }
    case KRRowFnReset: {
        NSMutableDictionary *fn = [[KRStore fnFor:key] mutableCopy];
        fn[@KR_FN_PAIRS] = [KRStore defaultFnPairs];
        [KRStore setFn:fn for:key];
        [self.tableView reloadData];
        break;
    }
    default:
        break;
    }
}

#pragma mark - Recording keys

/* lift: record the key as the keyboard sends it (iOS's remaps paused); else as it arrives
 * after them, which is what an Fn remap matches. */
- (void)capture:(NSString *)title key:(NSString *)key lift:(BOOL)lift then:(void (^)(NSArray<NSNumber *> *))done
{
    KRKeyboard *kb = self.connected[key];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:[NSString stringWithFormat:@"on %@.%@", kb.name, lift ? @" Its remaps are paused until you press it." : @""]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) {
        [KRHID.shared cancelCapture];
    }]];
    [self presentViewController:a animated:YES completion:nil];
    self.waiting = a;
    NSArray *live = lift ? ([KRStore isEnabled:key] ? [KRStore pairsFor:key] : @[]) : nil;
    [KRHID.shared captureKeyOn:kb restoring:live handler:^(NSArray<NSNumber *> *codes) {
        [self.waiting dismissViewControllerAnimated:YES completion:^{
            if (codes.count) done(codes);
            else [self alert:@"No key recorded" message:@"Press and release the key within 3 seconds."];
        }];
    }];
}

- (void)chooseTargetFor:(NSArray<NSNumber *> *)sources key:(NSString *)key anchor:(UIView *)anchor fn:(BOOL)fn
{
    NSMutableArray *names = [NSMutableArray array];
    for (NSNumber *s in sources) [names addObject:KRKeyName(s.unsignedLongLongValue)];
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"%@%@ becomes", fn ? @"Fn + " : @"",
                                  [names componentsJoinedByString:@" + "]]
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Press a Key…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self capture:@"Press the target key" key:key lift:YES then:^(NSArray<NSNumber *> *dst) {
            [self add:sources to:dst.firstObject key:key fn:fn];
        }];
    }]];
    for (NSArray *t in KRTargetKeys()) {
        [sheet addAction:[UIAlertAction actionWithTitle:t[0] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [self add:sources to:t[1] key:key fn:fn];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = anchor;
    sheet.popoverPresentationController.sourceRect = anchor.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/* One pair per code the key sends; a new pair replaces an older one for the same source. */
- (void)add:(NSArray<NSNumber *> *)sources to:(NSNumber *)dst key:(NSString *)key fn:(BOOL)fn
{
    if (!dst) return;
    NSDictionary *fnNow = [KRStore fnFor:key];
    if (!fn && [fnNow[@KR_FN_ENABLED] boolValue] && [sources containsObject:fnNow[@KR_FN_KEY]]) {
        /* It would turn the Fn key into another key before keyremapd sees it. */
        [self alert:[NSString stringWithFormat:@"%@ is the Fn key",
                     KRKeyName([fnNow[@KR_FN_KEY] unsignedLongLongValue])]
            message:@"Choose another Fn key, or switch the Fn layer off, to remap it. Switching the "
                    @"layer off also brings back the remap it replaced."];
        return;
    }
    NSMutableDictionary *fnCfg = fn ? [[KRStore fnFor:key] mutableCopy] : nil;
    NSMutableArray *pairs = [(fn ? fnCfg[@KR_FN_PAIRS] : [KRStore pairsFor:key]) mutableCopy];
    for (NSNumber *src in sources) {
        NSIndexSet *old = [pairs indexesOfObjectsPassingTest:^BOOL(NSDictionary *p, NSUInteger i, BOOL *stop) {
            return [p[kSrc] isEqual:src];
        }];
        [pairs removeObjectsAtIndexes:old];
        [pairs addObject:@{ kSrc: src, kDst: dst }];
    }
    if (fn) {
        fnCfg[@KR_FN_PAIRS] = pairs;
        [KRStore setFn:fnCfg for:key];
        [self.tableView reloadData];
        return;
    }
    [self apply:[KRStore setPairs:pairs for:key] to:key];
}

@end
