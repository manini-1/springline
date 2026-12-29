// The settings: a panel at the right side of the main window, over the view that Blood draws in. Every control in it is
// one of the system's own. Blood sends such a view its clicks, and its keys while it has the keyboard.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat WIDE = 344, MARGIN = 14, INSET = 12;
// What a page needs beside it. With less, the panel lies over the page.
static const CGFloat PAGE = 520;
static const CGFloat TOOLBAR = 52;
static const CFTimeInterval SLIDE = 0.4;

NSColor *SpringlineEither(uint32_t light, uint32_t dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *look) {
        BOOL is_dark = [[look bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
            isEqual:NSAppearanceNameDarkAqua];
        uint32_t c = is_dark ? dark : light;
        return [NSColor colorWithSRGBRed:(c >> 16) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1];
    }];
}

static double linear(double c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }
static double curved(double c) { return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055; }
// White has 4.7 to 1 on a colour as bright as this.
static const double DEEP = 0.1734;

// The Mac's accent colour, as dark as white words on it need to be read easily. `Palette.deep` is the same in Blood.
static NSColor *deep_accent(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *look) {
        __block NSColor *c;
        [look performAsCurrentDrawingAppearance:^{
            c = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        }];
        double r = linear(c.redComponent), g = linear(c.greenComponent), b = linear(c.blueComponent);
        double k = MIN(1, DEEP / (0.2126 * r + 0.7152 * g + 0.0722 * b));
        return [NSColor colorWithSRGBRed:curved(r * k) green:curved(g * k) blue:curved(b * k) alpha:1];
    }];
}

// The flat box that System Settings puts its rows in.
@interface SpringlineGroup : NSView
@end
@implementation SpringlineGroup
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    [SpringlineEither(0xffffff, 0x363638) setFill];
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12];
    [p fill];
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast) {
        [NSColor.separatorColor setStroke];
        [p stroke];
    }
}
@end

// Starts at its upper edge when it is too long for the window.
@interface SpringlinePage : NSStackView
@end
@implementation SpringlinePage
- (BOOL)isFlipped { return YES; }
@end

@interface SpringlineSettings : NSView
@property SpringlinePage *page;
@property NSScrollView *scroll;
@property SpringlineAgents *agents;
@property NSArray<NSView *> *agentsSection;
@property NSSwitch *login, *icon, *dry, *near, *back, *count;
@property NSSlider *level;
@property NSTextField *percent, *status, *address, *file;
@property NSPopUpButton *tray;
@property NSSegmentedControl *colours, *amounts;
@property NSPopUpButton *checks;
@property NSTextField *checkNote;
@property NSString *checkWords;
@property NSArray<SpringlineLookTile *> *looks;
@property NSButton *restart;
// The row that says that macOS holds the alerts back. Hidden while it doesn't.
@property NSView *muted;
// Whether it is open or on its way to that, and how far it has come: 0 is outside of the window.
@property BOOL open;
@property double part;
@end

// In the order of the segments.
static const SpringlineCommand APPEARANCES[] = {SpringlineAutoLook, SpringlineLightLook, SpringlineDarkLook};
static const SpringlineCommand AMOUNTS[] = {SpringlineAutoAmounts, SpringlineUsedAmounts, SpringlineLeftAmounts};

NSTextField *SpringlineLabel(NSString *text) {
    NSTextField *l = [NSTextField labelWithString:text];
    l.font = [NSFont systemFontOfSize:NSFont.systemFontSize];
    return l;
}

NSTextField *SpringlineParagraph(NSString *text, CGFloat size, CGFloat width) {
    NSTextField *l = [NSTextField wrappingLabelWithString:text];
    l.font = [NSFont systemFontOfSize:size];
    l.selectable = NO;
    l.preferredMaxLayoutWidth = width;
    return l;
}

NSStackView *SpringlineColumn(NSArray<NSView *> *views, CGFloat spacing) {
    NSStackView *s = [NSStackView stackViewWithViews:views];
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.alignment = NSLayoutAttributeLeading;
    s.spacing = spacing;
    return s;
}

void SpringlineAdd(NSView *to, NSArray<NSView *> *views) {
    for (NSView *v in views) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [to addSubview:v];
    }
}

static void name(NSView *control, NSString *text) {
    control.accessibilityLabel = text;
    if ([control isKindOfClass:NSControl.class]) ((NSControl *)control).cell.accessibilityLabel = text;
}

// One line of a group, with a thin line above unless it's the first.
static NSView *framed(NSView *content, BOOL first) {
    NSView *row = [NSView new];
    SpringlineAdd(row, @[content]);
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:40],
        [content.topAnchor constraintGreaterThanOrEqualToAnchor:row.topAnchor constant:9],
        [content.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [content.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:INSET],
        [content.widthAnchor constraintEqualToConstant:SPRINGLINE_ROW],
        [row.widthAnchor constraintEqualToConstant:SPRINGLINE_ROW + 2 * INSET],
    ]];
    if (first) return row;
    NSBox *line = [NSBox new];
    line.boxType = NSBoxSeparator;
    SpringlineAdd(row, @[line]);
    [NSLayoutConstraint activateConstraints:@[
        [line.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [line.topAnchor constraintEqualToAnchor:row.topAnchor],
        [line.heightAnchor constraintEqualToConstant:1],
    ]];
    return row;
}

// Words at the left, which break where they must, and a control at the right. The note is smaller and goes below both.
static NSView *row_over(NSTextField *small, NSString *text, NSView *control, BOOL first) {
    name(control, text);
    CGFloat left = SPRINGLINE_ROW - ceil(control.fittingSize.width) - INSET;
    NSTextField *words = SpringlineParagraph(text, NSFont.systemFontSize, left);
    [words setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    NSView *both = [NSView new];
    SpringlineAdd(both, @[words, control]);
    [NSLayoutConstraint activateConstraints:@[
        [both.widthAnchor constraintEqualToConstant:SPRINGLINE_ROW],
        [both.heightAnchor constraintGreaterThanOrEqualToAnchor:control.heightAnchor],
        [both.heightAnchor constraintGreaterThanOrEqualToAnchor:words.heightAnchor],
        [words.leadingAnchor constraintEqualToAnchor:both.leadingAnchor],
        [words.widthAnchor constraintLessThanOrEqualToConstant:left],
        [words.centerYAnchor constraintEqualToAnchor:both.centerYAnchor],
        [control.trailingAnchor constraintEqualToAnchor:both.trailingAnchor],
        [control.centerYAnchor constraintEqualToAnchor:both.centerYAnchor],
    ]];
    if (!small) return framed(both, first);
    small.textColor = NSColor.secondaryLabelColor;
    return framed(SpringlineColumn(@[both, small], 4), first);
}

static NSView *noted_row(NSString *text, NSString *note, NSView *control, BOOL first) {
    control.accessibilityHelp = note;
    return row_over(SpringlineParagraph(note, NSFont.smallSystemFontSize, SPRINGLINE_ROW), text, control, first);
}

static NSView *row(NSString *text, NSView *control, BOOL first) { return row_over(nil, text, control, first); }

// For a control that needs the whole width: it goes under its words.
static NSView *tall_row(NSString *text, NSView *control, BOOL first) {
    name(control, text);
    [control.widthAnchor constraintLessThanOrEqualToConstant:SPRINGLINE_ROW].active = YES;
    NSTextField *words = SpringlineParagraph(text, NSFont.systemFontSize, SPRINGLINE_ROW);
    return framed(SpringlineColumn(@[words, control], 6), first);
}

static NSView *group(NSArray<NSView *> *rows) {
    SpringlineGroup *g = [SpringlineGroup new];
    NSStackView *s = SpringlineColumn(rows, 0);
    SpringlineAdd(g, @[s]);
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [s.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [s.topAnchor constraintEqualToAnchor:g.topAnchor],
        [s.bottomAnchor constraintEqualToAnchor:g.bottomAnchor],
    ]];
    return g;
}

// A value that can be selected and copied.
static NSTextField *value(void) {
    NSTextField *f = SpringlineLabel(@"");
    f.textColor = NSColor.secondaryLabelColor;
    f.alignment = NSTextAlignmentRight;
    f.selectable = YES;
    f.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [f.widthAnchor constraintEqualToConstant:200].active = YES;
    return f;
}

static NSString *const COUNT_NOTE = @"Looks for them every 10 seconds. When this is off, Springline counts when it "
                                     "starts and when you press Refresh on the Tokens page.";

static NSString *const ICON_NOTE = @"Springline then opens without its window. To see it, click the icon and choose "
                                    "Open Springline.";

static NSString *const LOGIN_NOTE = @"Only the icon in the menu bar, without a window.";
static NSString *const AMOUNTS_NOTE = @"Auto lets each look choose, and the menu bar shows what is left.";

@implementation SpringlineSettings
- (void)start:(NSSwitch *)s { SpringlineStartWithIcon(s.state == NSControlStateValueOn); }
- (void)logIn:(NSSwitch *)s {
    uint32_t now = springline_open_at_login(s.state == NSControlStateValueOn);
    if (now == SPRINGLINE_LOGIN_WAITS) springline_login_settings();
    if (now == SPRINGLINE_LOGIN_FAILED) NSBeep();
    [self set:self.login to:@(now == SPRINGLINE_LOGIN_ON)];
    [self set:self.icon to:@(SpringlineStartsWithIcon())];
}
- (void)press:(NSButton *)b { SpringlineDo(b.tag); }
- (void)changed:(NSControl *)c { SpringlineDoWith(c.tag, @(c.integerValue).stringValue); }
- (void)pick:(NSPopUpButton *)p { SpringlineDoWith(SpringlineTray, p.selectedItem.representedObject ?: @""); }
- (void)check:(NSPopUpButton *)p { SpringlineDoWith(SpringlineCheckEvery, p.selectedItem.representedObject ?: @""); }
- (void)appear:(NSSegmentedControl *)s { SpringlineDo(APPEARANCES[s.selectedSegment]); }
- (void)count:(NSSegmentedControl *)s { SpringlineDo(AMOUNTS[s.selectedSegment]); }
- (void)look:(SpringlineLookTile *)tile { SpringlineDoWith(SpringlineLook, tile.name); }

// A switch whose command comes with 1 or 0.
- (NSSwitch *)toggle:(SpringlineCommand)command {
    NSSwitch *s = [NSSwitch new];
    s.controlSize = NSControlSizeMini;
    s.target = self;
    s.action = @selector(changed:);
    s.tag = command;
    return s;
}

- (NSButton *)button:(NSString *)title does:(SpringlineCommand)command {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:@selector(press:)];
    b.tag = command;
    return b;
}

// The room for two lines is always there, so that nothing moves when the warning comes.
- (NSView *)checkRow {
    self.checks = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.checks.target = self;
    self.checks.action = @selector(check:);
    for (NSArray<NSString *> *choice in SpringlineValue(@"checks")) {
        [self.checks addItemWithTitle:choice[1]];
        self.checks.lastItem.representedObject = choice[0];
    }
    self.checkNote = SpringlineParagraph(@"\n", NSFont.smallSystemFontSize, SPRINGLINE_ROW);
    self.checkNote.wantsLayer = YES;
    [self.checkNote.heightAnchor constraintGreaterThanOrEqualToConstant:ceil(self.checkNote.fittingSize.height)].active = YES;
    return row_over(self.checkNote, @"Check limits", self.checks, NO);
}

- (void)updateChecks {
    NSString *every = [SpringlineValue(@"settings")[@"check_every"] stringValue];
    for (NSMenuItem *i in self.checks.itemArray) {
        if ([i.representedObject isEqual:every] && self.checks.selectedItem != i) [self.checks selectItem:i];
    }
    BOOL careful = SpringlineYes(@"is_careful");
    NSString *rests = SpringlineText(@"break_note"), *note = SpringlineText(@"check_note");
    NSString *words = rests.length ? [NSString stringWithFormat:@"%@\n%@", note, rests] : note;
    if ([self.checkWords isEqual:words]) return;
    BOOL isNew = self.checkWords != nil;
    self.checkWords = words;
    self.checks.accessibilityHelp = words;
    NSFont *font = self.checkNote.font ?: [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    NSDictionary *how = @{NSFontAttributeName: font, NSForegroundColorAttributeName: NSColor.secondaryLabelColor};
    NSMutableAttributedString *all = [[NSMutableAttributedString alloc] initWithString:words attributes:how];
    if (careful) {
        NSTextAttachment *sign = [NSTextAttachment new];
        NSImageSymbolConfiguration *orange = [NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.systemOrangeColor]];
        NSImageSymbolConfiguration *small = [NSImageSymbolConfiguration configurationWithPointSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];
        sign.image = [SpringlineSymbol(@"exclamationmark.triangle", nil) imageWithSymbolConfiguration:[small configurationByApplyingConfiguration:orange]];
        [all insertAttributedString:[[NSAttributedString alloc] initWithString:@" " attributes:how] atIndex:0];
        [all insertAttributedString:[NSAttributedString attributedStringWithAttachment:sign] atIndex:0];
    }
    self.checkNote.attributedStringValue = all;
    self.checkNote.accessibilityLabel = words;
    if (!isNew || self.part <= 0) return;
    CATransition *fade = [CATransition animation];
    fade.duration = 0.25;
    [self.checkNote.layer addAnimation:fade forKey:@"words"];
    if (careful) SpringlineSay(words);
}

- (NSView *)generalGroup {
    self.icon = [NSSwitch new];
    self.icon.controlSize = NSControlSizeMini;
    self.icon.target = self;
    self.icon.action = @selector(start:);
    self.login = [NSSwitch new];
    self.login.controlSize = NSControlSizeMini;
    self.login.target = self;
    self.login.action = @selector(logIn:);
    self.count = [self toggle:SpringlineCount];
    self.status = value();
    self.address = value();
    self.file = value();
    self.restart = [self button:@"Restart" does:SpringlineRestart];
    return group(@[
        noted_row(@"Open when I log in", LOGIN_NOTE, self.login, YES),
        noted_row(@"Start with only the menu bar icon", ICON_NOTE, self.icon, NO),
        noted_row(@"Count new tokens automatically", COUNT_NOTE, self.count, NO),
        row(@"Server", self.status, NO), row(@"Address", self.address, NO), row(@"Data file", self.file, NO),
        row(@"Restart if something looks stuck", self.restart, NO),
    ]);
}

- (NSView *)alertsGroup {
    NSButton *open = [self button:@"Open System Settings…" does:SpringlineAlertSettings];
    self.muted = tall_row(@"macOS isn’t letting Springline show alerts yet.", open, YES);
    self.dry = [self toggle:SpringlineAlertDry];
    self.near = [self toggle:SpringlineAlertNear];
    self.back = [self toggle:SpringlineAlertBack];
    self.level = [NSSlider sliderWithValue:80 minValue:50 maxValue:95 target:self action:@selector(changed:)];
    self.level.tag = SpringlineLevel;
    self.level.numberOfTickMarks = 10;
    self.level.allowsTickMarkValuesOnly = YES;
    self.level.accessibilityLabel = self.level.cell.accessibilityLabel = @"Level";
    self.percent = SpringlineLabel(@"80% used");
    self.percent.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.systemFontSize weight:NSFontWeightRegular];
    self.percent.alignment = NSTextAlignmentRight;
    [self.level.widthAnchor constraintEqualToConstant:160].active = YES;
    [self.percent.widthAnchor constraintEqualToConstant:66].active = YES;
    return group(@[
        self.muted,
        row(@"When a limit will run out before it resets", self.dry, YES),
        row(@"When a limit passes a set level", self.near, NO),
        row(@"Level", [NSStackView stackViewWithViews:@[self.level, self.percent]], NO),
        row(@"When a used-up limit opens again", self.back, NO),
    ]);
}

- (NSView *)displayGroup {
    self.tray = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.tray.target = self;
    self.tray.action = @selector(pick:);
    self.colours = [NSSegmentedControl segmentedControlWithLabels:@[@"Auto", @"Light", @"Dark"]
                                                        trackingMode:NSSegmentSwitchTrackingSelectOne
                                                              target:self action:@selector(appear:)];
    self.amounts = [NSSegmentedControl segmentedControlWithLabels:@[@"Auto", @"Used", @"Left"]
                                                     trackingMode:NSSegmentSwitchTrackingSelectOne
                                                           target:self action:@selector(count:)];
    self.colours.selectedSegmentBezelColor = self.amounts.selectedSegmentBezelColor = deep_accent();
    return group(@[
        self.pictures, row(@"Appearance", self.colours, NO),
        noted_row(@"Limits show", AMOUNTS_NOTE, self.amounts, NO), tall_row(@"Menu bar shows", self.tray, NO),
    ]);
}

// The looks, two in a row. They are radio buttons, so the arrow keys and VoiceOver know what to do.
- (NSView *)pictures {
    NSMutableArray<SpringlineLookTile *> *tiles = [NSMutableArray new];
    for (NSString *name in SpringlineValue(@"looks")) {
        SpringlineLookTile *tile = [[SpringlineLookTile alloc] initWithName:name];
        tile.target = self;
        tile.action = @selector(look:);
        [tiles addObject:tile];
    }
    self.looks = tiles;
    NSMutableArray<NSView *> *pairs = [NSMutableArray new];
    for (NSUInteger i = 0; i < tiles.count; i += 2) {
        NSStackView *pair = [NSStackView stackViewWithViews:[tiles subarrayWithRange:NSMakeRange(i, MIN(2, tiles.count - i))]];
        pair.spacing = SPRINGLINE_ROW - 2 * tiles[0].intrinsicContentSize.width;
        [pairs addObject:pair];
    }
    NSStackView *all = SpringlineColumn(pairs, 8);
    all.accessibilityElement = YES;
    all.accessibilityRole = NSAccessibilityRadioGroupRole;
    all.accessibilityLabel = @"Look";
    return framed(all, YES);
}

// A title and its group. Answers both, so that they can be hidden.
- (NSArray<NSView *> *)section:(NSString *)title with:(NSView *)group {
    NSTextField *h = SpringlineLabel(title);
    h.font = [NSFont systemFontOfSize:NSFont.systemFontSize weight:NSFontWeightBold];
    NSStackView *indent = [NSStackView stackViewWithViews:@[h]];
    indent.edgeInsets = NSEdgeInsetsMake(0, INSET, 0, 0);
    [self.page addArrangedSubview:indent];
    [self.page addArrangedSubview:group];
    [self.page setCustomSpacing:20 afterView:group];
    return @[indent, group];
}

- (void)build {
    NSBox *back = [NSBox new];
    back.boxType = NSBoxCustom;
    back.borderWidth = 0;
    back.cornerRadius = 0;
    back.fillColor = SpringlineEither(0xf3f3f5, 0x29292b);
    NSBox *edge = [NSBox new];
    edge.boxType = NSBoxSeparator;
    NSTextField *title = SpringlineLabel(@"Settings");
    title.font = [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold];
    NSButton *done = [self button:@"Done" does:SpringlineCloseSettings];
    done.bezelColor = deep_accent();

    self.page = [SpringlinePage new];
    self.page.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.page.alignment = NSLayoutAttributeLeading;
    self.page.edgeInsets = NSEdgeInsetsMake(6, MARGIN, 20, MARGIN);
    self.page.spacing = 8;
    self.page.translatesAutoresizingMaskIntoConstraints = NO;
    [self section:@"Display" with:self.displayGroup];
    self.agents = [SpringlineAgents new];
    self.agentsSection = [self section:@"Agents" with:group(@[self.agents, self.checkRow])];
    [self section:@"Alerts" with:self.alertsGroup];
    [self section:@"General" with:self.generalGroup];
    self.muted.hidden = !SpringlineYes(@"muted");
    [self set:self.login to:@(springline_at_login() == SPRINGLINE_LOGIN_ON)];

    self.scroll = [NSScrollView new];
    self.scroll.drawsBackground = NO;
    self.scroll.hasVerticalScroller = YES;
    self.scroll.scrollerStyle = NSScrollerStyleOverlay;
    self.scroll.automaticallyAdjustsContentInsets = NO;
    self.scroll.documentView = self.page;
    SpringlineAdd(self, @[back, self.scroll, title, done, edge]);
    [NSLayoutConstraint activateConstraints:@[
        [back.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [back.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [back.topAnchor constraintEqualToAnchor:self.topAnchor],
        [back.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [edge.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [edge.widthAnchor constraintEqualToConstant:1],
        [edge.topAnchor constraintEqualToAnchor:self.topAnchor],
        [edge.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [title.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:MARGIN + INSET],
        [title.topAnchor constraintEqualToAnchor:self.topAnchor constant:TOOLBAR + 10],
        [done.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-MARGIN],
        [done.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.scroll.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [self.page.topAnchor constraintEqualToAnchor:self.scroll.contentView.topAnchor],
        [self.page.leadingAnchor constraintEqualToAnchor:self.scroll.contentView.leadingAnchor],
        [self.page.widthAnchor constraintEqualToConstant:WIDE],
    ]];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityGroupRole;
    self.accessibilityLabel = @"Settings";
}

// A switch slides only where someone can see it. In settings that are about to open it is just there.
- (void)set:(NSSwitch *)s to:(id)on {
    NSControlStateValue state = [on boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    if (s.state != state) (self.part > 0 ? s.animator : s).state = state;
}

- (void)update {
    NSDictionary *settings = SpringlineValue(@"settings");
    [self set:self.icon to:@(SpringlineStartsWithIcon())];
    // With sample numbers only what shows may change, not how the Mac starts Springline.
    self.icon.enabled = self.login.enabled = !SpringlineYes(@"sample");
    [self set:self.dry to:settings[@"alert_dry"]];
    [self set:self.near to:settings[@"alert_near"]];
    [self set:self.back to:settings[@"alert_back"]];
    [self set:self.count to:settings[@"counts_by_itself"]];
    [self updateChecks];
    NSInteger level = [settings[@"level"] integerValue];
    if (self.level.integerValue != level) self.level.integerValue = level;
    self.level.enabled = [settings[@"alert_near"] boolValue];
    // Always of use, whatever "Limits show" says: it is about when to worry.
    self.percent.stringValue = [NSString stringWithFormat:@"%ld%% used", (long)level];
    if (!self.tray.numberOfItems) for (NSArray<NSString *> *choice in SpringlineValue(@"trays")) {
        [self.tray addItemWithTitle:choice[1]];
        self.tray.lastItem.representedObject = choice[0];
    }
    for (NSMenuItem *i in self.tray.itemArray) {
        if ([i.representedObject isEqual:settings[@"tray"]] && self.tray.selectedItem != i) [self.tray selectItem:i];
    }
    for (NSInteger i = 0; i < 3; i++) {
        if (SpringlineHolds(APPEARANCES[i])) self.colours.selectedSegment = i;
        if (SpringlineHolds(AMOUNTS[i])) self.amounts.selectedSegment = i;
    }
    for (SpringlineLookTile *tile in self.looks) {
        tile.state = SpringlineIs(@"look", tile.name) ? NSControlStateValueOn : NSControlStateValueOff;
        tile.needsDisplay = YES;
    }
    self.status.stringValue = SpringlineText(@"server");
    self.address.stringValue = SpringlineText(@"address");
    self.file.stringValue = SpringlineText(@"file");
    self.restart.title = SpringlineYes(@"up") ? @"Restart" : @"Start";
    self.muted.hidden = !SpringlineYes(@"muted");
    // The first start's own page asks the same.
    for (NSView *v in self.agentsSection) v.hidden = SpringlineYes(@"first");
    [self.agents update];
}

// Escape reaches this from any control in it that has no use for it.
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)e {
    if (e.keyCode == 53) SpringlineDo(SpringlineCloseSettings);
    else [super keyDown:e];
}
// A click beside the controls isn't one on the page under them.
- (void)mouseDown:(NSEvent *)e {}

- (BOOL)liesOver { return NSWidth(self.superview.bounds) - WIDE < PAGE; }

- (void)place {
    NSRect all = self.superview.bounds;
    self.frame = NSMakeRect(NSMaxX(all) - round(WIDE * self.part), 0, WIDE, NSHeight(all));
    self.layer.shadowOpacity = self.liesOver ? 0.25 : 0;
}
- (void)resizeWithOldSuperviewSize:(NSSize)old { [self place]; SpringlineFitToolbar(); }
@end

static SpringlineSettings *g_settings;
static CADisplayLink *g_link;

void SpringlineDropSettings(void) {
    [g_link invalidate];
    g_link = nil;
    [g_settings removeFromSuperview];
    g_settings = nil;
}

// Slides the panel. The page goes by its edge, see `springline_wishes`, and needs a turn of the app for each step.
@interface SpringlineSlide : NSObject
@property double from;
@property CFTimeInterval began;
@end
@implementation SpringlineSlide
- (void)step:(CADisplayLink *)link {
    if (!self.began) self.began = link.timestamp;
    double to = g_settings.open ? 1 : 0;
    double t = MIN(1, (link.targetTimestamp - self.began) / SLIDE);
    g_settings.part = to + (self.from - to) * pow(1 - t, 4);
    if (t >= 1) {
        g_settings.part = to;
        [link invalidate];
        g_link = nil;
    }
    [g_settings place];
    // Kept, they would hold some MB although they are seldom open.
    if (t >= 1 && !to) SpringlineDropSettings();
    springline_wake();
}
@end

static void slide(NSWindow *w) {
    [g_link invalidate];
    g_link = nil;
    if (!w.visible || w.alphaValue < 1 || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) {
        g_settings.part = g_settings.open ? 1 : 0;
        [g_settings place];
        if (!g_settings.open) SpringlineDropSettings();
        springline_wake();
        return;
    }
    SpringlineSlide *way = [SpringlineSlide new];
    way.from = g_settings.part;
    g_link = [g_settings displayLinkWithTarget:way selector:@selector(step:)];
    [g_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

BOOL SpringlineSettingsCover(NSWindow *w) {
    return SpringlineYes(@"settings_open") && NSWidth(w.contentView.bounds) - WIDE < PAGE;
}

CGFloat SpringlineSettingsWide(void) { return WIDE; }

CGFloat SpringlineSettingsSide(void) { return !g_settings || g_settings.liesOver ? 0 : round(WIDE * g_settings.part); }

void SpringlineUpdateSettings(NSWindow *w) {
    BOOL open = SpringlineYes(@"settings_open");
    NSView *drawing = SpringlineDrawing(w);
    if ((!g_settings && !open) || !drawing) return;
    if (!g_settings) {
        g_settings = [SpringlineSettings new];
        g_settings.wantsLayer = YES;
        g_settings.shadow = [NSShadow new];
        g_settings.layer.shadowRadius = 20;
        [w.contentView addSubview:g_settings positioned:NSWindowAbove relativeTo:drawing];
        [g_settings build];
        [g_settings place];
        [g_settings update];
        [g_settings layoutSubtreeIfNeeded];
    } else if (open) {
        [g_settings update];
    }
    if (g_settings.open == open) return;
    g_settings.open = open;
    // The keys go to the settings while they are open, so that Tab goes through them and Escape closes them.
    NSResponder *has = w.firstResponder;
    if (open) [w makeFirstResponder:g_settings];
    else if ([has isKindOfClass:NSView.class] && [(NSView *)has isDescendantOf:g_settings]) [w makeFirstResponder:drawing];
    slide(w);
}

void springline_show_agents(void) {
    @autoreleasepool {
        if (!g_settings) return;
        [g_settings layoutSubtreeIfNeeded];
        NSView *title = g_settings.agentsSection[0];
        NSClipView *clip = g_settings.scroll.contentView;
        CGFloat most = MAX(0, NSHeight(g_settings.page.frame) - NSHeight(clip.bounds));
        NSPoint to = NSMakePoint(0, MIN(most, MAX(0, NSMinY(title.frame) - 6)));
        BOOL still = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion || g_settings.part < 1;
        [NSAnimationContext beginGrouping];
        NSAnimationContext.currentContext.duration = still ? 0 : 0.3;
        if (still) [clip setBoundsOrigin:to];
        else [clip.animator setBoundsOrigin:to];
        [NSAnimationContext endGrouping];
        [g_settings.scroll reflectScrolledClipView:clip];
    }
}
