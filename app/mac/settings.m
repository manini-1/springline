// The settings window. All of it is AppKit: every control in it is one of the system's own.
#import "shared.h"

// The flat box that System Settings puts its rows in.
@interface HeadroomGroup : NSView
@end
@implementation HeadroomGroup
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    [NSColor.quaternarySystemFillColor setFill];
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12];
    [p fill];
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast) {
        [NSColor.separatorColor setStroke];
        [p stroke];
    }
}
@end

// Starts at its upper edge when it is too long for the screen.
@interface HeadroomPage : NSStackView
@end
@implementation HeadroomPage
- (BOOL)isFlipped { return YES; }
@end

@interface HeadroomSettings : NSObject
@property NSWindow *window;
@property HeadroomPage *page;
@property NSSwitch *icon, *dry, *near, *back, *count;
@property NSSlider *level;
@property NSTextField *percent, *status, *address, *file;
@property NSPopUpButton *tray;
@property NSSegmentedControl *appearance, *amounts;
@property NSArray<HeadroomLookTile *> *looks;
@property NSButton *restart;
// The row that says that macOS holds the alerts back. Hidden while it doesn't.
@property NSView *muted;
@end

// In the order of the segments.
static const HeadroomCommand APPEARANCES[] = {HeadroomAutoLook, HeadroomLightLook, HeadroomDarkLook};
static const HeadroomCommand AMOUNTS[] = {HeadroomAutoAmounts, HeadroomUsedAmounts, HeadroomLeftAmounts};

static NSTextField *label(NSString *text) {
    NSTextField *l = [NSTextField labelWithString:text];
    l.font = [NSFont systemFontOfSize:NSFont.systemFontSize];
    return l;
}

static void add(NSView *to, NSArray<NSView *> *views) {
    for (NSView *v in views) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [to addSubview:v];
    }
}

// One line of a group: words on the left, a control on the right, and a thin line below unless it's the last.
// The note is smaller and goes below the words.
static NSView *noted_row(NSString *text, NSString *note, NSView *control, BOOL last) {
    NSView *row = [NSView new];
    NSView *words = label(text);
    if (note) {
        NSTextField *small = [NSTextField wrappingLabelWithString:note];
        small.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        small.textColor = NSColor.secondaryLabelColor;
        small.selectable = NO;
        small.preferredMaxLayoutWidth = 390;
        NSStackView *both = [NSStackView stackViewWithViews:@[words, small]];
        both.orientation = NSUserInterfaceLayoutOrientationVertical;
        both.alignment = NSLayoutAttributeLeading;
        both.spacing = 2;
        words = both;
    }
    [words setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                    forOrientation:NSLayoutConstraintOrientationHorizontal];
    if ([control isKindOfClass:NSControl.class]) {
        control.accessibilityLabel = text;
        ((NSControl *)control).cell.accessibilityLabel = text;
    }
    add(row, @[words, control]);
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:38],
        [row.heightAnchor constraintGreaterThanOrEqualToAnchor:control.heightAnchor constant:16],
        [row.heightAnchor constraintGreaterThanOrEqualToAnchor:words.heightAnchor constant:16],
        [words.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:10],
        [words.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [control.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-10],
        [control.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [control.leadingAnchor constraintGreaterThanOrEqualToAnchor:words.trailingAnchor constant:12],
    ]];
    if (last) return row;
    NSBox *line = [NSBox new];
    line.boxType = NSBoxSeparator;
    add(row, @[line]);
    [NSLayoutConstraint activateConstraints:@[
        [line.leadingAnchor constraintEqualToAnchor:words.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:control.trailingAnchor],
        [line.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
        [line.heightAnchor constraintEqualToConstant:1],
    ]];
    return row;
}

static NSView *row(NSString *text, NSView *control, BOOL last) { return noted_row(text, nil, control, last); }

static NSView *group(NSArray<NSView *> *rows) {
    HeadroomGroup *g = [HeadroomGroup new];
    NSStackView *s = [NSStackView stackViewWithViews:rows];
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.spacing = 0;
    add(g, @[s]);
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [s.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [s.topAnchor constraintEqualToAnchor:g.topAnchor],
        [s.bottomAnchor constraintEqualToAnchor:g.bottomAnchor],
    ]];
    for (NSView *r in rows) [r.widthAnchor constraintEqualToAnchor:s.widthAnchor].active = YES;
    return g;
}

// A value that can be selected and copied.
static NSTextField *value(void) {
    NSTextField *f = label(@"");
    f.textColor = NSColor.secondaryLabelColor;
    f.selectable = YES;
    f.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [f setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow - 1
                                forOrientation:NSLayoutConstraintOrientationHorizontal];
    return f;
}

static NSString *const COUNT_NOTE = @"Looks for them every 10 seconds. When this is off, Headroom counts when it "
                                     "starts and when you press Refresh on the Tokens page.";

static NSString *const ICON_NOTE = @"Headroom then opens without its window. To see it, click the icon and choose "
                                    "Open Headroom.";

static NSString *const AMOUNTS_NOTE = @"Auto lets each look choose, and the menu bar shows what is left.";

@implementation HeadroomSettings
- (void)start:(NSSwitch *)s { HeadroomStartWithIcon(s.state == NSControlStateValueOn); }
- (void)press:(NSButton *)b { HeadroomDo(b.tag); }
- (void)changed:(NSControl *)c { HeadroomDoWith(c.tag, @(c.integerValue).stringValue); }
- (void)pick:(NSPopUpButton *)p { HeadroomDoWith(HeadroomTray, p.selectedItem.representedObject ?: @""); }
- (void)appear:(NSSegmentedControl *)s { HeadroomDo(APPEARANCES[s.selectedSegment]); }
- (void)count:(NSSegmentedControl *)s { HeadroomDo(AMOUNTS[s.selectedSegment]); }
- (void)look:(HeadroomLookTile *)tile { HeadroomDoWith(HeadroomLook, tile.name); }

// A switch whose command comes with 1 or 0.
- (NSSwitch *)toggle:(HeadroomCommand)command {
    NSSwitch *s = [NSSwitch new];
    s.controlSize = NSControlSizeMini;
    s.target = self;
    s.action = @selector(changed:);
    s.tag = command;
    return s;
}

- (NSButton *)button:(NSString *)title does:(HeadroomCommand)command {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:@selector(press:)];
    b.tag = command;
    return b;
}

- (NSView *)general {
    self.icon = [NSSwitch new];
    self.icon.controlSize = NSControlSizeMini;
    self.icon.target = self;
    self.icon.action = @selector(start:);
    self.icon.accessibilityHelp = ICON_NOTE;
    return group(@[noted_row(@"Start with only the menu bar icon", ICON_NOTE, self.icon, YES)]);
}

- (NSView *)alerts {
    NSButton *open = [self button:@"Open System Settings…" does:HeadroomAlertSettings];
    self.muted = row(@"macOS isn’t letting Headroom show alerts yet.", open, NO);
    self.dry = [self toggle:HeadroomAlertDry];
    self.near = [self toggle:HeadroomAlertNear];
    self.back = [self toggle:HeadroomAlertBack];
    self.level = [NSSlider sliderWithValue:80 minValue:50 maxValue:95 target:self action:@selector(changed:)];
    self.level.tag = HeadroomLevel;
    self.level.numberOfTickMarks = 10;
    self.level.allowsTickMarkValuesOnly = YES;
    self.level.accessibilityLabel = self.level.cell.accessibilityLabel = @"Level";
    self.percent = label(@"80% used");
    self.percent.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.systemFontSize weight:NSFontWeightRegular];
    self.percent.alignment = NSTextAlignmentRight;
    [self.level.widthAnchor constraintEqualToConstant:170].active = YES;
    [self.percent.widthAnchor constraintEqualToConstant:66].active = YES;
    return group(@[
        self.muted,
        row(@"When a limit will run out before it resets", self.dry, NO),
        row(@"When a limit passes a set level", self.near, NO),
        row(@"Level", [NSStackView stackViewWithViews:@[self.level, self.percent]], NO),
        row(@"When a used-up limit opens again", self.back, YES),
    ]);
}

- (NSView *)display {
    self.tray = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.tray.target = self;
    self.tray.action = @selector(pick:);
    self.appearance = [NSSegmentedControl segmentedControlWithLabels:@[@"Auto", @"Light", @"Dark"]
                                                        trackingMode:NSSegmentSwitchTrackingSelectOne
                                                              target:self action:@selector(appear:)];
    self.amounts = [NSSegmentedControl segmentedControlWithLabels:@[@"Auto", @"Used", @"Left"]
                                                     trackingMode:NSSegmentSwitchTrackingSelectOne
                                                           target:self action:@selector(count:)];
    self.amounts.accessibilityHelp = AMOUNTS_NOTE;
    return group(@[
        self.pictures, row(@"Appearance", self.appearance, NO),
        noted_row(@"Limits show", AMOUNTS_NOTE, self.amounts, NO), row(@"Menu bar shows", self.tray, YES),
    ]);
}

- (NSView *)tokens {
    self.count = [self toggle:HeadroomCount];
    self.count.accessibilityHelp = COUNT_NOTE;
    return group(@[noted_row(@"Count new tokens automatically", COUNT_NOTE, self.count, YES)]);
}

// The looks, side by side. They are radio buttons, so the arrow keys and VoiceOver know what to do.
- (NSView *)pictures {
    NSMutableArray<HeadroomLookTile *> *tiles = [NSMutableArray new];
    for (NSString *name in HeadroomValue(@"looks")) {
        HeadroomLookTile *tile = [[HeadroomLookTile alloc] initWithName:name];
        tile.target = self;
        tile.action = @selector(look:);
        [tiles addObject:tile];
    }
    self.looks = tiles;
    NSStackView *all = [NSStackView stackViewWithViews:tiles];
    all.spacing = 6;
    all.accessibilityElement = YES;
    all.accessibilityRole = NSAccessibilityRadioGroupRole;
    all.accessibilityLabel = @"Look";
    return row(@"Look", all, NO);
}

- (NSView *)server {
    self.status = value();
    self.address = value();
    self.file = value();
    self.restart = [self button:@"Restart" does:HeadroomRestart];
    return group(@[
        row(@"Status", self.status, NO), row(@"Address", self.address, NO), row(@"Data file", self.file, NO),
        row(@"Restart if something looks stuck", self.restart, YES),
    ]);
}

static void add_section(NSStackView *all, NSString *title, NSView *group) {
    NSTextField *h = label(title);
    h.font = [NSFont systemFontOfSize:NSFont.systemFontSize weight:NSFontWeightBold];
    NSStackView *indent = [NSStackView stackViewWithViews:@[h]];
    indent.edgeInsets = NSEdgeInsetsMake(0, 10, 0, 0);
    [all addArrangedSubview:indent];
    [all addArrangedSubview:group];
    [group.widthAnchor constraintEqualToConstant:480].active = YES;
    [group.trailingAnchor constraintEqualToAnchor:all.trailingAnchor constant:-20].active = YES;
    [all setCustomSpacing:18 afterView:group];
}

// As large as what is in it, or as the screen allows. Then it scrolls.
- (NSRect)fitting {
    NSSize size = self.page.fittingSize;
    NSRect frame = [self.window frameRectForContentRect:(NSRect){NSZeroPoint, size}];
    NSScreen *screen = self.window.screen ?: NSScreen.mainScreen;
    if (screen) frame.size.height = MIN(NSHeight(frame), NSHeight(screen.visibleFrame));
    frame.origin = NSMakePoint(NSMinX(self.window.frame), NSMaxY(self.window.frame) - NSHeight(frame));
    return frame;
}

- (void)build {
    HeadroomPage *all = [HeadroomPage new];
    all.orientation = NSUserInterfaceLayoutOrientationVertical;
    all.alignment = NSLayoutAttributeLeading;
    all.edgeInsets = NSEdgeInsetsMake(14, 20, 20, 20);
    all.spacing = 8;
    add_section(all, @"General", self.general);
    add_section(all, @"Alerts", self.alerts);
    add_section(all, @"Display", self.display);
    add_section(all, @"Tokens", self.tokens);
    add_section(all, @"Server", self.server);
    self.muted.hidden = !HeadroomYes(@"muted");

    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 520, 600)
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                backing:NSBackingStoreBuffered defer:YES];
    w.title = @"Headroom Settings";
    w.releasedWhenClosed = NO;
    w.restorable = NO;
    self.window = w;
    self.page = all;
    NSScrollView *scroll = [NSScrollView new];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.verticalScrollElasticity = NSScrollElasticityNone;
    scroll.documentView = all;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [all.topAnchor constraintEqualToAnchor:scroll.contentView.topAnchor].active = YES;
    [all.leadingAnchor constraintEqualToAnchor:scroll.contentView.leadingAnchor].active = YES;
    w.contentView = scroll;
    w.tabbingMode = NSWindowTabbingModeDisallowed;
    w.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary;
    [w setFrame:self.fitting display:NO];
    if (![w setFrameUsingName:@"Headroom Settings"]) [w center];
    [w setFrameAutosaveName:@"Headroom Settings"];
    // The remembered place can come with the height of a time when the muted row was the other way.
    [w setFrame:self.fitting display:NO];
}

// A switch slides only where someone can see it. In a window that is about to open it is just there.
static void set(NSSwitch *s, id on) {
    NSControlStateValue state = [on boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    if (s.state != state) (s.window.visible ? s.animator : s).state = state;
}

- (void)update {
    if (!self.window || !HeadroomIsTold()) return;
    NSDictionary *settings = HeadroomValue(@"settings");
    set(self.icon, @(HeadroomStartsWithIcon()));
    set(self.dry, settings[@"alert_dry"]);
    set(self.near, settings[@"alert_near"]);
    set(self.back, settings[@"alert_back"]);
    set(self.count, settings[@"counts_by_itself"]);
    NSInteger level = [settings[@"level"] integerValue];
    if (self.level.integerValue != level) self.level.integerValue = level;
    self.level.enabled = [settings[@"alert_near"] boolValue];
    // Always of use, whatever "Limits show" says: it is about when to worry.
    self.percent.stringValue = [NSString stringWithFormat:@"%ld%% used", (long)level];
    if (!self.tray.numberOfItems) for (NSArray<NSString *> *choice in HeadroomValue(@"trays")) {
        [self.tray addItemWithTitle:choice[1]];
        self.tray.lastItem.representedObject = choice[0];
    }
    for (NSMenuItem *i in self.tray.itemArray) {
        if ([i.representedObject isEqual:settings[@"tray"]] && self.tray.selectedItem != i) [self.tray selectItem:i];
    }
    for (NSInteger i = 0; i < 3; i++) {
        if (HeadroomHolds(APPEARANCES[i])) self.appearance.selectedSegment = i;
        if (HeadroomHolds(AMOUNTS[i])) self.amounts.selectedSegment = i;
    }
    for (HeadroomLookTile *tile in self.looks) {
        tile.state = HeadroomIs(@"look", tile.name) ? NSControlStateValueOn : NSControlStateValueOff;
        tile.needsDisplay = YES;
    }
    self.status.stringValue = HeadroomText(@"server");
    self.address.stringValue = HeadroomText(@"address");
    self.file.stringValue = HeadroomText(@"file");
    self.restart.title = HeadroomYes(@"up") ? @"Restart" : @"Start";
    BOOL muted = HeadroomYes(@"muted");
    if (self.muted.hidden != muted) return;
    // The window grows or shrinks by the row, and its upper edge stays where it is.
    self.muted.hidden = !muted;
    [self.window setFrame:self.fitting display:YES];
}
@end

static HeadroomSettings *g_settings;

// Kept, the window would hold 4 MB although it is seldom open. While it closes, macOS is still busy with it.
static id let_go_when_closed(void) {
    return [NSNotificationCenter.defaultCenter addObserverForName:NSWindowWillCloseNotification object:nil queue:nil
                                                       usingBlock:^(NSNotification *n) {
        if (n.object != g_settings.window) return;
        dispatch_async(dispatch_get_main_queue(), ^{ if (!g_settings.window.visible) g_settings = nil; });
    }];
}

void HeadroomUpdateSettings(void) { [g_settings update]; }
BOOL HeadroomSettingsShow(void) { return g_settings.window.visible; }

void headroom_open_settings(void) {
    @autoreleasepool {
        if (!g_settings) {
            g_settings = [HeadroomSettings new];
            [g_settings build];
            static id closing;
            if (!closing) closing = let_go_when_closed();
        }
        [g_settings update];
        // The app may have no Dock icon while its main window is closed.
        [NSApp activateIgnoringOtherApps:YES];
        [g_settings.window makeKeyAndOrderFront:nil];
    }
}
