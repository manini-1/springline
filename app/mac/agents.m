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
    HeadroomAdd(self, @[self.icon, words, self.open, self.on, self.line]);
    [NSLayoutConstraint activateConstraints:@[
        [self.widthAnchor constraintEqualToConstant:HEADROOM_ROW + 2 * INSET],
        [self.heightAnchor constraintEqualToConstant:TALL],
        [self.open.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.open.heightAnchor constraintEqualToConstant:TALL - 6],
        [self.open.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4],
        [self.open.trailingAnchor constraintEqualToAnchor:self.on.leadingAnchor constant:-8],
        [self.icon.centerXAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + ICON / 2],
        [self.icon.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [words.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + ICON + 10],
        [words.trailingAnchor constraintLessThanOrEqualToAnchor:self.on.leadingAnchor constant:-10],
        [words.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.on.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-INSET],
        [self.on.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET],
        [self.line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-INSET],
        [self.line.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.line.heightAnchor constraintEqualToConstant:1],
    ]];
    return self;
}

- (void)show:(id)sender { HeadroomDoWith(HeadroomOpenAgent, self.told[@"id"] ?: @""); }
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
