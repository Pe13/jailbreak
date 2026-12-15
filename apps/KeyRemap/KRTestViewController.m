#import "KRTestViewController.h"
#import "KRHID.h"
#import "KRKeyNames.h"

/* A text view that also reports the presses UIKit hands it (what an app sees: the HID usage,
 * the characters and the modifier flags). */
@interface KRPressTextView : UITextView
@property (nonatomic, copy) void (^onPress)(UIPress *press, BOOL down);
@end

@implementation KRPressTextView
- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event
{
    for (UIPress *p in presses) if (self.onPress) self.onPress(p, YES);
    [super pressesBegan:presses withEvent:event];
}
- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event
{
    for (UIPress *p in presses) if (self.onPress) self.onPress(p, NO);
    [super pressesEnded:presses withEvent:event];
}
@end

static NSString *modifierNames(UIKeyModifierFlags f)
{
    NSMutableArray *m = [NSMutableArray array];
    if (f & UIKeyModifierAlphaShift) [m addObject:@"Caps"];
    if (f & UIKeyModifierShift) [m addObject:@"Shift"];
    if (f & UIKeyModifierControl) [m addObject:@"Ctrl"];
    if (f & UIKeyModifierAlternate) [m addObject:@"Option"];
    if (f & UIKeyModifierCommand) [m addObject:@"Cmd"];
    if (f & UIKeyModifierNumericPad) [m addObject:@"NumPad"];
    return m.count ? [m componentsJoinedByString:@"+"] : @"-";
}

@interface KRTestViewController ()
@property (nonatomic, strong) KRPressTextView *input;
@property (nonatomic, strong) UITextView *log;
@property (nonatomic, strong) NSMutableArray<NSString *> *lines;
@end

@implementation KRTestViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"Key Tester";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.lines = [NSMutableArray array];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain target:self action:@selector(clear)];

    UILabel *hint = [UILabel new];
    hint.numberOfLines = 0;
    hint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    hint.textColor = UIColor.secondaryLabelColor;
    hint.text = @"Type in the box. \"app\" lines are what an app receives from UIKit while this box "
                @"has the focus (keys iOS handles itself, such as Home or volume, never get here). "
                @"\"hid\" lines are every key from every keyboard as the system delivers it, after "
                @"iOS's remaps and the Fn layer.";

    self.input = [KRPressTextView new];
    self.input.font = [UIFont monospacedSystemFontOfSize:17 weight:UIFontWeightRegular];
    self.input.layer.cornerRadius = 10;
    self.input.autocorrectionType = UITextAutocorrectionTypeNo;
    self.input.autocapitalizationType = UITextAutocapitalizationTypeNone;
    __weak typeof(self) weakSelf = self;
    self.input.onPress = ^(UIPress *p, BOOL down) {
        UIKey *k = p.key;
        if (!k) return;
        [weakSelf add:[NSString stringWithFormat:@"app %@ usage 0x%lx \"%@\" mods %@",
                       down ? @"down" : @"up  ", (long)k.keyCode,
                       [k.charactersIgnoringModifiers stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"],
                       modifierNames(k.modifierFlags)]];
    };

    self.log = [UITextView new];
    self.log.editable = NO;
    self.log.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    self.log.layer.cornerRadius = 10;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[hint, self.input, self.log]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:g.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-12],
        [self.input.heightAnchor constraintEqualToConstant:90],
    ]];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    __weak typeof(self) weakSelf = self;
    [KRHID.shared watchKeys:^(uint64_t code, BOOL down, NSString *keyboard) {
        [weakSelf add:[NSString stringWithFormat:@"hid %@ %@ (0x%llx) from %@", down ? @"down" : @"up  ",
                       KRKeyName(code), code, keyboard]];
    }];
    [self.input becomeFirstResponder];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [KRHID.shared stopWatchingKeys];
}

- (void)add:(NSString *)line
{
    [self.lines addObject:line];
    if (self.lines.count > 300) [self.lines removeObjectsInRange:NSMakeRange(0, self.lines.count - 300)];
    self.log.text = [self.lines componentsJoinedByString:@"\n"];
    [self.log scrollRangeToVisible:NSMakeRange(self.log.text.length, 0)];
}

- (void)clear
{
    [self.lines removeAllObjects];
    self.log.text = @"";
    self.input.text = @"";
}

@end
