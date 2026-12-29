// A row for each agent in the settings: its icon, how it is, and its switch. A click opens its page, which has the
// rest. What the rows say comes from app/agent_rows.blood.
#import "shared.h"

static const CGFloat INSET = 12, ICON = 26, TALL = 48;

// Lies over a row's words and icon, so that a click on any of them opens the page.
@interface HeadroomOpenButton : NSButton
@end
@implementation HeadroomOpenButton
- (void)drawRect:(NSRect)dirty {
    if (!self.highlighted) return;
    [NSColor.quaternaryLabelColor setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill];
}
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill]; }
- (NSRect)focusRingMaskBounds { return self.bounds; }
@end

@interface HeadroomAgentRow : NSView
@property NSDictionary<NSString *, id> *told;
@property NSImageView *icon;
@property NSTextField *name, *state;
@property HeadroomOpenButton *open;
@property NSSwitch *on;
@property NSBox *line;
@property NSButton *pays;
@property NSStackView *more;
@property HeadroomPay *pay;
@end

@implementation HeadroomAgentRow
- (instancetype)init {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    NSImageView *arrow = [NSImageView imageViewWithImage:HeadroomSymbol(@"chevron.right", nil)];
    arrow.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:9 weight:NSFontWeightSemibold];
    arrow.contentTintColor = NSColor.tertiaryLabelColor;
    self.icon = [NSImageView new];
    for (NSImageView *v in @[arrow, self.icon]) v.accessibilityElement = v.cell.accessibilityElement = NO;
    self.name = HeadroomLabel(@"");
    self.state = HeadroomLabel(@"");
    self.state.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    // The button says both.
    for (NSTextField *l in @[self.name, self.state]) {
        l.lineBreakMode = NSLineBreakByTruncatingTail;
        l.accessibilityElement = l.cell.accessibilityElement = NO;
    }
    NSStackView *title = [NSStackView stackViewWithViews:@[self.name, arrow]];
    title.spacing = 5;
    NSStackView *words = HeadroomColumn(@[title, self.state], 1);
    self.open = [HeadroomOpenButton buttonWithTitle:@"" target:self action:@selector(show:)];
    self.open.bordered = NO;
    self.on = [NSSwitch new];
    self.on.controlSize = NSControlSizeMini;
    self.on.target = self;
    self.on.action = @selector(flip:);
    self.line = [NSBox new];
    self.line.boxType = NSBoxSeparator;
    // What its plan costs, on a line of its own, and all of that below when it is unfolded.
    self.pays = [NSButton buttonWithTitle:@"" target:self action:@selector(unfold:)];
    self.pays.bordered = NO;
    self.pays.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    self.pays.contentTintColor = NSColor.secondaryLabelColor;
    self.pays.imagePosition = NSImageTrailing;
    self.pays.imageHugsTitle = YES;
    self.pays.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:8 weight:NSFontWeightSemibold];
    self.more = HeadroomColumn(@[self.pays], 6);
    self.more.edgeInsets = NSEdgeInsetsMake(0, 0, 8, 0);
    NSLayoutGuide *top = [NSLayoutGuide new];
    [self addLayoutGuide:top];
    HeadroomAdd(self, @[self.icon, words, self.open, self.on, self.line, self.more]);
    [NSLayoutConstraint activateConstraints:@[
        [self.widthAnchor constraintEqualToConstant:HEADROOM_ROW + 2 * INSET],
        [top.topAnchor constraintEqualToAnchor:self.topAnchor],
        [top.heightAnchor constraintEqualToConstant:TALL],
        [self.more.topAnchor constraintEqualToAnchor:top.bottomAnchor constant:-5],
        // A button without a border has two points of air at its left.
        [self.more.leadingAnchor constraintEqualToAnchor:words.leadingAnchor constant:-2],
        [self.more.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [self.open.centerYAnchor constraintEqualToAnchor:top.centerYAnchor],
        [self.open.heightAnchor constraintEqualToConstant:TALL - 6],
        [self.open.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4],
        [self.open.trailingAnchor constraintEqualToAnchor:self.on.leadingAnchor constant:-8],
        [self.icon.centerXAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + ICON / 2],
        [self.icon.centerYAnchor constraintEqualToAnchor:top.centerYAnchor],
        [words.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + ICON + 10],
        [words.trailingAnchor constraintLessThanOrEqualToAnchor:self.on.leadingAnchor constant:-10],
        [words.centerYAnchor constraintEqualToAnchor:top.centerYAnchor],
        [self.on.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-INSET],
        [self.on.centerYAnchor constraintEqualToAnchor:top.centerYAnchor],
        [self.line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET],
        [self.line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-INSET],
        [self.line.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.line.heightAnchor constraintEqualToConstant:1],
    ]];
    return self;
}

- (void)show:(id)sender { HeadroomDoWith(HeadroomOpenAgent, self.told[@"id"] ?: @""); }
- (void)unfold:(id)sender { HeadroomDoWith(HeadroomPayUnfold, self.told[@"id"] ?: @""); }
- (void)flip:(NSSwitch *)s {
    HeadroomDoWith(s.state == NSControlStateValueOn ? HeadroomAgentOn : HeadroomAgentOff, self.told[@"id"] ?: @"");
}

- (void)show:(NSDictionary<NSString *, id> *)a first:(BOOL)first {
    self.line.hidden = first;
    if ([a isEqual:self.told]) return;
    BOOL is_new = !self.told;
    if (![a[@"app"] isEqual:self.told[@"app"]] || ![a[@"colour"] isEqual:self.told[@"colour"]]) {
        // An app's icon has air around it.
        self.icon.image = HeadroomAgentPicture(a, ICON / 0.805);
    }
    self.told = a;
    self.name.stringValue = a[@"name"] ?: @"";
    self.state.stringValue = a[@"state"] ?: @"";
    self.state.textColor = [a[@"is_wrong"] boolValue] ? NSColor.systemOrangeColor : NSColor.secondaryLabelColor;
    self.open.accessibilityLabel = self.open.cell.accessibilityLabel =
        [NSString stringWithFormat:@"%@, %@", a[@"name"], a[@"state"]];
    self.open.accessibilityHelp = self.open.cell.accessibilityHelp = @"Opens its page";
    self.on.accessibilityLabel = self.on.cell.accessibilityLabel = [NSString stringWithFormat:@"%@ on", a[@"name"]];
    NSControlStateValue on = [a[@"on"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    if (self.on.state != on) (is_new ? self.on : self.on.animator).state = on;
    [self showPay];
}

- (void)showPay {
    NSString *words = self.told[@"pays"];
    NSDictionary<NSString *, id> *pay = [self.told[@"pay"] isKindOfClass:NSDictionary.class] ? self.told[@"pay"] : nil;
    self.pays.title = words;
    self.pays.image = HeadroomSymbol(pay ? @"chevron.up" : @"chevron.down", nil);
    self.pays.accessibilityLabel = self.pays.cell.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", self.told[@"name"], words];
    self.pays.accessibilityExpanded = self.pays.cell.accessibilityExpanded = pay != nil;
    if (!pay) {
        [self.pay removeFromSuperview];
        self.pay = nil;
        return;
    }
    BOOL is_new = !self.pay;
    if (is_new) {
        self.pay = [[HeadroomPay alloc] initWithAgent:self.told[@"id"] ?: @""];
        [self.more addArrangedSubview:self.pay];
    }
    [self.pay show:pay];
    // Typing can begin at once. The row has to be in the window for that.
    if (is_new) {
        HeadroomPay *here = self.pay;
        dispatch_async(dispatch_get_main_queue(), ^{ if (here.window) [here begin]; });
    }
}
@end

@implementation HeadroomAgents
- (instancetype)init {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.alignment = NSLayoutAttributeLeading;
    self.spacing = 0;
    return self;
}

- (void)update {
    NSArray<NSDictionary<NSString *, id> *> *agents = HeadroomValue(@"agents");
    while (self.arrangedSubviews.count > agents.count) [self.arrangedSubviews.lastObject removeFromSuperview];
    while (self.arrangedSubviews.count < agents.count) [self addArrangedSubview:[HeadroomAgentRow new]];
    for (NSUInteger i = 0; i < agents.count; i++) [(HeadroomAgentRow *)self.arrangedSubviews[i] show:agents[i] first:!i];
}
@end
