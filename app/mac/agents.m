// A row for each agent in the settings: its icon, how it is, its switch, and what it unfolds onto. What the rows say
// comes from app/agent_rows.blood.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat INSET = 12, ICON = 26;
static const NSTimeInterval UNFOLD = 0.3;

// Lies over a row's words and icon, so that a click on any of them unfolds it.
@interface HeadroomUnfoldButton : NSButton
@end
@implementation HeadroomUnfoldButton
- (void)drawRect:(NSRect)dirty {
    if (!self.highlighted) return;
    [NSColor.quaternaryLabelColor setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill];
}
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill]; }
- (NSRect)focusRingMaskBounds { return self.bounds; }
@end

@interface HeadroomAgentRow : NSView
@property NSDictionary<NSString *, id> *told, *detailed;
@property NSImageView *arrow, *icon;
@property NSTextField *name, *state;
@property HeadroomUnfoldButton *unfold;
@property NSSwitch *on;
@property NSBox *line;
// What it unfolds onto. `room` is as high as shows of it.
@property NSView *room;
@property NSStackView *details;
@property NSLayoutConstraint *tall;
@end

@implementation HeadroomAgentRow
- (instancetype)init {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.arrow = [NSImageView imageViewWithImage:HeadroomSymbol(@"chevron.right", nil)];
    self.arrow.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightSemibold];
    self.arrow.contentTintColor = NSColor.secondaryLabelColor;
    self.icon = [NSImageView new];
    for (NSImageView *v in @[self.arrow, self.icon]) v.accessibilityElement = v.cell.accessibilityElement = NO;
    self.name = HeadroomLabel(@"");
    self.state = HeadroomLabel(@"");
    self.state.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    NSStackView *words = HeadroomColumn(@[self.name, self.state], 1);
    // The button says both.
    for (NSTextField *l in @[self.name, self.state]) {
        l.lineBreakMode = NSLineBreakByTruncatingTail;
        l.accessibilityElement = l.cell.accessibilityElement = NO;
    }
    self.unfold = [HeadroomUnfoldButton buttonWithTitle:@"" target:self action:@selector(turn:)];
    self.unfold.bordered = NO;
    self.on = [NSSwitch new];
    self.on.controlSize = NSControlSizeMini;
    self.on.target = self;
    self.on.action = @selector(flip:);
    self.line = [NSBox new];
    self.line.boxType = NSBoxSeparator;
    self.room = [NSView new];
    self.room.clipsToBounds = YES;
    self.tall = [self.room.heightAnchor constraintEqualToConstant:0];
    HeadroomAdd(self, @[self.arrow, self.icon, words, self.unfold, self.on, self.line, self.room]);
    [NSLayoutConstraint activateConstraints:@[
        [self.widthAnchor constraintEqualToConstant:HEADROOM_ROW + 2 * INSET],
        [self.unfold.topAnchor constraintEqualToAnchor:self.topAnchor constant:3],
        [self.unfold.heightAnchor constraintEqualToConstant:42],
        [self.unfold.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4],
        [self.unfold.trailingAnchor constraintEqualToAnchor:self.on.leadingAnchor constant:-8],
        [self.arrow.centerXAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + 4],
        [self.arrow.centerYAnchor constraintEqualToAnchor:self.unfold.centerYAnchor],
        [self.icon.centerXAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + 30],
        [self.icon.centerYAnchor constraintEqualToAnchor:self.unfold.centerYAnchor],
        [words.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET + 52],
        [words.trailingAnchor constraintLessThanOrEqualToAnchor:self.on.leadingAnchor constant:-10],
        [words.centerYAnchor constraintEqualToAnchor:self.unfold.centerYAnchor],
        [self.on.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-INSET],
        [self.on.centerYAnchor constraintEqualToAnchor:self.unfold.centerYAnchor],
        [self.line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:INSET],
        [self.line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-INSET],
        [self.line.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.line.heightAnchor constraintEqualToConstant:1],
        [self.room.topAnchor constraintEqualToAnchor:self.unfold.bottomAnchor constant:3],
        [self.room.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.room.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.room.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        self.tall,
    ]];
    return self;
}

- (NSString *)agent { return self.told[@"id"]; }
- (void)turn:(id)sender { HeadroomDoWith([self.told[@"open"] boolValue] ? HeadroomFold : HeadroomUnfold, self.agent); }
- (void)flip:(NSSwitch *)s {
    HeadroomDoWith(s.state == NSControlStateValueOn ? HeadroomAgentOn : HeadroomAgentOff, self.agent);
}
- (void)copyLines:(id)sender { HeadroomDoWith(HeadroomCopyLines, self.agent); }
- (void)dropKey:(id)sender { HeadroomDoWith(HeadroomDropKey, self.agent); }
- (void)pasteKey:(NSButton *)b {
    HeadroomDoWith(HeadroomPasteKey, [NSString stringWithFormat:@"%@ %@", self.agent, b.identifier]);
}

static NSTextField *quiet(NSString *text) {
    NSTextField *l = HeadroomParagraph(text, NSFont.systemFontSize, HEADROOM_ROW);
    l.textColor = NSColor.secondaryLabelColor;
    return l;
}

// `Limits`, and the word for where they come from on a coloured patch.
static NSView *tag(NSString *what, NSString *word) {
    NSTextField *head = HeadroomLabel(what), *text = HeadroomLabel(word);
    for (NSTextField *l in @[head, text]) l.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    head.textColor = NSColor.secondaryLabelColor;
    NSBox *patch = [NSBox new];
    patch.boxType = NSBoxCustom;
    patch.borderWidth = 0;
    patch.cornerRadius = 4;
    NSColor *colour = [word isEqual:@"Official"] ? NSColor.systemGreenColor
        : [word isEqual:@"Local files"] ? NSColor.systemBlueColor : NSColor.systemGrayColor;
    patch.fillColor = [colour colorWithAlphaComponent:0.2];
    HeadroomAdd(patch, @[text]);
    [NSLayoutConstraint activateConstraints:@[
        [patch.widthAnchor constraintEqualToAnchor:text.widthAnchor constant:12],
        [patch.heightAnchor constraintEqualToConstant:17],
        [text.centerXAnchor constraintEqualToAnchor:patch.centerXAnchor],
        [text.centerYAnchor constraintEqualToAnchor:patch.centerYAnchor],
    ]];
    NSStackView *both = [NSStackView stackViewWithViews:@[head, patch]];
    both.spacing = 6;
    return both;
}

static NSView *code(NSString *text) {
    NSTextField *l = HeadroomParagraph(text, 11, HEADROOM_ROW - 20);
    l.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    l.selectable = YES;
    // A path has no spaces to break at.
    l.lineBreakMode = NSLineBreakByCharWrapping;
    NSBox *box = [NSBox new];
    box.boxType = NSBoxCustom;
    box.borderWidth = 0;
    box.cornerRadius = 8;
    box.fillColor = NSColor.quaternarySystemFillColor;
    HeadroomAdd(box, @[l]);
    [NSLayoutConstraint activateConstraints:@[
        [box.widthAnchor constraintEqualToConstant:HEADROOM_ROW],
        [l.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:10],
        [l.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-10],
        [l.topAnchor constraintEqualToAnchor:box.topAnchor constant:8],
        [l.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-8],
    ]];
    return box;
}

- (void)fillDetails {
    NSDictionary<NSString *, id> *a = self.told;
    NSMutableArray<NSView *> *all = [NSMutableArray new];
    NSStackView *tags = [NSStackView stackViewWithViews:@[tag(@"Limits", a[@"limits"]), tag(@"Tokens", a[@"tokens"])]];
    tags.spacing = 16;
    [all addObject:tags];
    if ([a[@"error"] length]) {
        NSTextField *error = HeadroomParagraph(a[@"error"] ?: @"", NSFont.systemFontSize, HEADROOM_ROW);
        error.font = [NSFont systemFontOfSize:NSFont.systemFontSize weight:NSFontWeightMedium];
        [all addObject:error];
    }
    for (NSString *words in a[@"about"]) [all addObject:quiet(words)];
    if ([a[@"lines"] length]) {
        [all addObject:quiet([NSString stringWithFormat:@"Add this to %@", a[@"file"]])];
        [all addObject:code(a[@"lines"])];
        NSString *copy = [a[@"copied"] boolValue] ? @"Copied" : @"Copy";
        [all addObject:[NSButton buttonWithTitle:copy target:self action:@selector(copyLines:)]];
    }
    if ([a[@"key"] length]) [all addObject:quiet(a[@"key"])];
    if ([a[@"key"] length] && [a[@"has_key"] boolValue]) {
        [all addObject:[NSButton buttonWithTitle:@"Remove Key" target:self action:@selector(dropKey:)]];
    }
    for (NSArray<NSString *> *key in a[@"keys"]) {
        NSButton *b = [NSButton buttonWithTitle:key[1] target:self action:@selector(pasteKey:)];
        b.identifier = key[0];
        [all addObject:b];
    }
    if ([a[@"hint"] length]) [all addObject:quiet(a[@"hint"])];
    [self.details removeFromSuperview];
    self.details = HeadroomColumn(all, 10);
    HeadroomAdd(self.room, @[self.details]);
    [NSLayoutConstraint activateConstraints:@[
        [self.details.topAnchor constraintEqualToAnchor:self.room.topAnchor constant:4],
        [self.details.leadingAnchor constraintEqualToAnchor:self.room.leadingAnchor constant:INSET],
        [self.details.widthAnchor constraintEqualToConstant:HEADROOM_ROW],
    ]];
    self.detailed = a;
}

// Everything that shows in the details. The state above them changes with the clock.
- (BOOL)isDetailed {
    for (NSString *key in @[@"limits", @"tokens", @"error", @"about", @"lines", @"copied", @"key", @"has_key", @"keys"]) {
        if (![self.detailed[key] isEqual:self.told[key]]) return NO;
    }
    return self.details != nil;
}

- (void)show:(NSDictionary<NSString *, id> *)a first:(BOOL)first {
    self.line.hidden = first;
    if ([a isEqual:self.told]) return;
    BOOL was = [self.told[@"open"] boolValue], open = [a[@"open"] boolValue], is_new = !self.told;
    if (![a[@"app"] isEqual:self.told[@"app"]] || ![a[@"colour"] isEqual:self.told[@"colour"]]) {
        // An app's icon has air around it.
        self.icon.image = HeadroomAgentPicture(a, ICON / 0.805);
    }
    self.told = a;
    BOOL wrong = [a[@"error"] length] > 0;
    self.name.stringValue = a[@"name"] ?: @"";
    self.state.stringValue = a[@"state"] ?: @"";
    self.state.textColor = wrong ? NSColor.systemOrangeColor : NSColor.secondaryLabelColor;
    NSString *aloud = [NSString stringWithFormat:@"%@, %@", a[@"name"], a[@"state"]];
    self.unfold.accessibilityLabel = self.unfold.cell.accessibilityLabel = aloud;
    self.unfold.accessibilityExpanded = self.unfold.cell.accessibilityExpanded = open;
    self.arrow.image = HeadroomSymbol(open ? @"chevron.down" : @"chevron.right", nil);
    self.on.accessibilityLabel = self.on.cell.accessibilityLabel = [NSString stringWithFormat:@"%@ on", a[@"name"]];
    NSControlStateValue on = [a[@"on"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    if (self.on.state != on) (is_new ? self.on : self.on.animator).state = on;
    if (!open && !was) return;
    if (open && !self.isDetailed) [self fillDetails];
    [self unfoldTo:open ? ceil(self.details.fittingSize.height) + 4 + 14 : 0 now:is_new];
}

- (void)unfoldTo:(CGFloat)tall now:(BOOL)now {
    if (self.tall.constant == tall) return;
    BOOL still = now || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = still ? 0 : UNFOLD;
        c.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.9 :0.25 :1];
        if (still) self.tall.constant = tall;
        else self.tall.animator.constant = tall;
    } completionHandler:^{
        // What can't be seen has no place among what Tab and VoiceOver find.
        if ([self.told[@"open"] boolValue]) return;
        [self.details removeFromSuperview];
        self.details = nil;
    }];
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
