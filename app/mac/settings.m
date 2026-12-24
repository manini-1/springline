// The settings window. All of it is AppKit: every control in it is one of the system's own.
#import "chrome.h"

@interface HRGroup : NSView
@end
@implementation HRGroup
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    [NSColor.quaternarySystemFillColor setFill];
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12];
    [p fill];
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast) { [NSColor.separatorColor setStroke]; [p stroke]; }
}
@end

@interface HRSettings : NSObject <NSWindowDelegate>
@property NSWindow *window;
@property NSMutableDictionary<NSString *, NSControl *> *parts;
@property NSView *muted;
@end

@implementation HRSettings
static NSTextField *label(NSString *text) {
    NSTextField *l = [NSTextField labelWithString:text];
    l.font = [NSFont systemFontOfSize:NSFont.systemFontSize];
    return l;
}

- (NSView *)row:(NSString *)text control:(NSView *)control last:(BOOL)last {
    NSView *row = [NSView new];
    NSTextField *l = label(text);
    [l setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    if ([control isKindOfClass:NSControl.class]) control.accessibilityLabel = text;
    for (NSView *v in @[l, control]) { v.translatesAutoresizingMaskIntoConstraints = NO; [row addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:38], [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:10], [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [control.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-10], [control.centerYAnchor constraintEqualToAnchor:row.centerYAnchor], [control.leadingAnchor constraintGreaterThanOrEqualToAnchor:l.trailingAnchor constant:12]]];
    if (!last) {
        NSBox *line = [NSBox new];
        line.boxType = NSBoxSeparator;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:line];
        [NSLayoutConstraint activateConstraints:@[[line.leadingAnchor constraintEqualToAnchor:l.leadingAnchor], [line.trailingAnchor constraintEqualToAnchor:control.trailingAnchor], [line.bottomAnchor constraintEqualToAnchor:row.bottomAnchor], [line.heightAnchor constraintEqualToConstant:1]]];
    }
    return row;
}

- (NSView *)group:(NSArray<NSView *> *)rows {
    HRGroup *g = [HRGroup new];
    NSStackView *s = [NSStackView stackViewWithViews:rows];
    s.orientation = NSUserInterfaceLayoutOrientationVertical;
    s.spacing = 0;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [g addSubview:s];
    [NSLayoutConstraint activateConstraints:@[[s.leadingAnchor constraintEqualToAnchor:g.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:g.trailingAnchor], [s.topAnchor constraintEqualToAnchor:g.topAnchor], [s.bottomAnchor constraintEqualToAnchor:g.bottomAnchor]]];
    for (NSView *r in rows) [r.widthAnchor constraintEqualToAnchor:s.widthAnchor].active = YES;
    return g;
}

- (NSSwitch *)toggle:(NSString *)key {
    NSSwitch *s = [NSSwitch new];
    s.controlSize = NSControlSizeMini;
    s.target = self;
    s.action = @selector(changed:);
    s.identifier = key;
    self.parts[key] = s;
    return s;
}
- (NSButton *)button:(NSString *)title line:(NSString *)line {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:@selector(press:)];
    b.identifier = line;
    return b;
}
// A value that can be selected and copied.
- (NSTextField *)value:(NSString *)key {
    NSTextField *f = label(@"");
    f.textColor = NSColor.secondaryLabelColor;
    f.selectable = YES;
    f.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [f setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow - 1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.parts[key] = f;
    return f;
}

- (void)press:(NSButton *)b { HRDo(b.identifier); }
- (void)changed:(NSControl *)c { HRDo([NSString stringWithFormat:@"%@ %ld", c.identifier, (long)c.integerValue]); }
- (void)pick:(NSPopUpButton *)p { HRDo([@"tray " stringByAppendingString:p.selectedItem.representedObject]); }
- (void)look:(NSSegmentedControl *)s { HRDo([@"appearance " stringByAppendingString:@[@"auto", @"light", @"dark"][(NSUInteger)s.selectedSegment]]); }

- (void)build {
    self.parts = [NSMutableDictionary new];
    NSSlider *level = [NSSlider sliderWithValue:80 minValue:50 maxValue:95 target:self action:@selector(changed:)];
    level.identifier = @"level";
    level.numberOfTickMarks = 10;
    level.allowsTickMarkValuesOnly = YES;
    level.accessibilityLabel = @"Level";
    self.parts[@"level"] = level;
    NSTextField *percent = label(@"80%");
    percent.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.systemFontSize weight:NSFontWeightRegular];
    percent.alignment = NSTextAlignmentRight;
    self.parts[@"percent"] = percent;
    NSStackView *slide = [NSStackView stackViewWithViews:@[level, percent]];
    [level.widthAnchor constraintEqualToConstant:170].active = YES;
    [percent.widthAnchor constraintEqualToConstant:36].active = YES;

    NSPopUpButton *tray = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    tray.target = self;
    tray.action = @selector(pick:);
    self.parts[@"tray"] = tray;
    NSSegmentedControl *look = [NSSegmentedControl segmentedControlWithLabels:@[@"Auto", @"Light", @"Dark"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(look:)];
    self.parts[@"appearance"] = look;
    NSButton *restart = [self button:@"Restart" line:@"restart"];
    self.parts[@"restart"] = restart;

    self.muted = [self row:@"macOS isn’t letting Headroom show alerts yet." control:[self button:@"Open System Settings…" line:@"notes"] last:NO];
    NSArray *sections = @[
        @[@"Alerts", [self group:@[self.muted, [self row:@"When a limit will run out before it resets" control:[self toggle:@"dry"] last:NO], [self row:@"When a limit passes a set level" control:[self toggle:@"near"] last:NO],
            [self row:@"Level" control:slide last:NO], [self row:@"When a used-up limit opens again" control:[self toggle:@"back"] last:YES]]]],
        @[@"Display", [self group:@[[self row:@"Menu bar shows" control:tray last:NO], [self row:@"Appearance" control:look last:YES]]]],
        @[@"Phone", [self group:@[[self row:@"No phone is paired" control:({ NSTextField *f = label(@"The phone app comes later"); f.textColor = NSColor.secondaryLabelColor; f; }) last:YES]]]],
        @[@"Server", [self group:@[[self row:@"Status" control:[self value:@"status"] last:NO], [self row:@"Address" control:[self value:@"address"] last:NO], [self row:@"Data file" control:[self value:@"file"] last:NO], [self row:@"Restart if something looks stuck" control:restart last:YES]]]],
    ];
    NSStackView *all = [NSStackView new];
    all.orientation = NSUserInterfaceLayoutOrientationVertical;
    all.alignment = NSLayoutAttributeLeading;
    all.edgeInsets = NSEdgeInsetsMake(14, 20, 20, 20);
    all.spacing = 8;
    for (NSArray *s in sections) {
        NSTextField *h = label(s[0]);
        h.font = [NSFont systemFontOfSize:NSFont.systemFontSize weight:NSFontWeightBold];
        NSStackView *indent = [NSStackView stackViewWithViews:@[h]];
        indent.edgeInsets = NSEdgeInsetsMake(0, 10, 0, 0);
        [all addArrangedSubview:indent];
        [all addArrangedSubview:s[1]];
        [((NSView *)s[1]).widthAnchor constraintEqualToConstant:480].active = YES;
        [((NSView *)s[1]).trailingAnchor constraintEqualToAnchor:all.trailingAnchor constant:-20].active = YES;
        [all setCustomSpacing:18 afterView:s[1]];
    }
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 520, 600) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:YES];
    w.title = @"Headroom Settings";
    w.releasedWhenClosed = NO;
    w.restorable = NO;
    w.contentView = all;
    w.tabbingMode = NSWindowTabbingModeDisallowed;
    w.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary;
    [w setContentSize:all.fittingSize];
    if (![w setFrameUsingName:@"Headroom Settings"]) [w center];
    [w setFrameAutosaveName:@"Headroom Settings"];
    self.window = w;
}

- (void)update {
    if (!self.window || !HRShown) return;
    NSDictionary *d = HRShown[@"settings"];
    for (NSArray *k in @[@[@"dry", @"alert_dry"], @[@"near", @"alert_near"], @[@"back", @"alert_back"]]) {
        NSSwitch *s = (NSSwitch *)self.parts[k[0]];
        NSControlStateValue v = [d[k[1]] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
        if (s.state != v) s.animator.state = v;
    }
    NSInteger level = [d[@"level"] integerValue];
    if (self.parts[@"level"].integerValue != level) self.parts[@"level"].integerValue = level;
    self.parts[@"level"].enabled = [d[@"alert_near"] boolValue];
    self.parts[@"percent"].stringValue = [NSString stringWithFormat:@"%ld%%", (long)level];
    NSPopUpButton *tray = (NSPopUpButton *)self.parts[@"tray"];
    if (!tray.numberOfItems) for (NSArray *t in HRShown[@"trays"]) { [tray addItemWithTitle:t[1]]; tray.lastItem.representedObject = t[0]; }
    for (NSMenuItem *i in tray.itemArray) if ([i.representedObject isEqual:d[@"tray"]] && tray.selectedItem != i) [tray selectItem:i];
    ((NSSegmentedControl *)self.parts[@"appearance"]).selectedSegment = (NSInteger)[@[@"auto", @"light", @"dark"] indexOfObject:d[@"appearance"]];
    self.parts[@"status"].stringValue = HRShown[@"server"];
    self.parts[@"address"].stringValue = HRShown[@"address"];
    self.parts[@"file"].stringValue = HRShown[@"file"];
    ((NSButton *)self.parts[@"restart"]).title = [HRShown[@"up"] boolValue] ? @"Restart" : @"Start";
    BOOL muted = [HRShown[@"muted"] boolValue];
    if (self.muted.hidden == muted) {
        self.muted.hidden = !muted;
        NSRect f = [self.window frameRectForContentRect:(NSRect){NSZeroPoint, self.window.contentView.fittingSize}], now = self.window.frame;
        [self.window setFrame:NSMakeRect(now.origin.x, NSMaxY(now) - f.size.height, f.size.width, f.size.height) display:YES];
    }
}
@end

static HRSettings *g_settings;

void HRSettingsUpdate(void) { [g_settings update]; }

void headroom_open_settings(void) {
    @autoreleasepool {
        if (!g_settings) {
            g_settings = [HRSettings new];
            [g_settings build];
            g_settings.muted.hidden = ![HRShown[@"muted"] boolValue];
            [g_settings.window setContentSize:g_settings.window.contentView.fittingSize];
        }
        [g_settings update];
        // The app may have no Dock icon while its main window is closed.
        [NSApp activateIgnoringOtherApps:YES];
        [g_settings.window makeKeyAndOrderFront:nil];
    }
}
