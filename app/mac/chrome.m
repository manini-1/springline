// The main window's frame: the split view with the system's sidebar material behind Blood's
// drawing, the toolbar above it, and the menus.
#import "chrome.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

NSDictionary *HRShown;
static NSMutableArray<NSString *> *g_lines;
static __weak NSWindow *g_window;
static NSSplitViewController *g_split;
static id g_chrome;

void HRDo(NSString *line) {
    if (!g_lines) g_lines = [NSMutableArray new];
    [g_lines addObject:line];
    headroom_wake();
}

uint64_t headroom_action(uint8_t *out, uint64_t cap) {
    if (!g_lines.count) return 0;
    @autoreleasepool {
    NSData *d = [g_lines.firstObject dataUsingEncoding:NSUTF8StringEncoding];
    [g_lines removeObjectAtIndex:0];
    uint64_t n = MIN(d.length, cap);
    memcpy(out, d.bytes, n);
    return n;
    }
}

static BOOL is(NSString *key, NSString *value) { return [HRShown[key] isEqual:value]; }
static BOOL yes(NSString *key) { return [HRShown[key] boolValue]; }

// One control of the toolbar. Its choices send `VERB VALUE`.
@interface HRChoice : NSObject
@property NSString *verb, *key;
@property NSArray<NSString *> *values;
@end
@implementation HRChoice
@end

static NSString *const SIDE = @"headroom.side", *const GAP = @"headroom.gap", *const MODE = @"headroom.mode", *const DAYS = @"headroom.days",
                       *const BY = @"headroom.by", *const VIEW = @"headroom.view", *const AGAIN = @"headroom.refresh";

@interface HRChrome : NSObject <NSToolbarDelegate, NSMenuItemValidation, NSToolbarItemValidation>
@property NSMutableDictionary<NSString *, HRChoice *> *choices;
@property NSToolbar *bar;
@property NSString *layout;
@end

@implementation HRChrome
- (NSArray<NSString *> *)wanted {
    NSMutableArray *a = [@[NSToolbarFlexibleSpaceItemIdentifier, SIDE, GAP, NSToolbarFlexibleSpaceItemIdentifier] mutableCopy];
    if (yes(@"first")) return a;
    if (is(@"screen", @"limits")) [a addObjectsFromArray:@[MODE, NSToolbarSpaceItemIdentifier, AGAIN]];
    if (is(@"screen", @"tokens")) [a addObjectsFromArray:@[DAYS, NSToolbarSpaceItemIdentifier, BY, VIEW]];
    return a;
}
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)bar { return self.wanted; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)bar {
    return @[SIDE, GAP, MODE, DAYS, BY, VIEW, AGAIN, NSToolbarFlexibleSpaceItemIdentifier, NSToolbarSpaceItemIdentifier];
}

- (NSToolbarItem *)segments:(NSString *)ident verb:(NSString *)verb key:(NSString *)key labels:(NSArray *)labels symbols:(NSArray *)symbols values:(NSArray *)values name:(NSString *)name {
    HRChoice *c = [HRChoice new];
    c.verb = verb; c.key = key; c.values = values;
    self.choices[ident] = c;
    NSSegmentedControl *s = symbols ? [NSSegmentedControl segmentedControlWithImages:symbols trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(segment:)]
                                    : [NSSegmentedControl segmentedControlWithLabels:labels trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(segment:)];
    s.identifier = ident;
    s.accessibilityLabel = name;
    if (symbols) for (NSUInteger i = 0; i < labels.count; i++) [s setToolTip:labels[i] forSegment:(NSInteger)i];
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:ident];
    item.view = s;
    item.label = name;
    // What the overflow menu shows when the window is too narrow.
    NSMenuItem *menu = [[NSMenuItem alloc] initWithTitle:name action:nil keyEquivalent:@""];
    menu.submenu = [NSMenu new];
    for (NSUInteger i = 0; i < labels.count; i++) {
        NSMenuItem *m = [menu.submenu addItemWithTitle:labels[i] action:@selector(choose:) keyEquivalent:@""];
        m.target = self;
        m.representedObject = @[key, values[i], [NSString stringWithFormat:@"%@ %@", verb, values[i]]];
    }
    item.menuFormRepresentation = menu;
    return item;
}

- (NSToolbarItem *)toolbar:(NSToolbar *)bar itemForItemIdentifier:(NSToolbarItemIdentifier)ident willBeInsertedIntoToolbar:(BOOL)flag {
    if ([ident isEqual:GAP]) return [NSTrackingSeparatorToolbarItem trackingSeparatorToolbarItemWithIdentifier:GAP splitView:g_split.splitView dividerIndex:0];
    if ([ident isEqual:MODE]) return [self segments:ident verb:@"mode" key:@"mode" labels:@[@"Used So Far", @"Will It Last"] symbols:nil values:@[@"used", @"last"] name:@"Show"];
    if ([ident isEqual:DAYS]) return [self segments:ident verb:@"days" key:@"days" labels:@[@"Today", @"7 Days", @"30 Days", @"All"] symbols:nil values:@[@"1", @"7", @"30", @"0"] name:@"Period"];
    if ([ident isEqual:VIEW]) {
        NSArray *symbols = @[[NSImage imageWithSystemSymbolName:@"chart.bar.xaxis" accessibilityDescription:@"Chart"], [NSImage imageWithSystemSymbolName:@"tablecells" accessibilityDescription:@"Table"]];
        return [self segments:ident verb:@"view" key:@"view" labels:@[@"Show as Chart", @"Show as Table"] symbols:symbols values:@[@"chart", @"table"] name:@"View"];
    }
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:ident];
    item.target = self;
    item.bordered = YES;
    if ([ident isEqual:BY]) {
        NSMenuToolbarItem *m = [[NSMenuToolbarItem alloc] initWithItemIdentifier:ident];
        m.menu = [self groups];
        m.showsIndicator = YES;
        m.label = @"Group By";
        m.toolTip = @"Group tokens by agent, model or project";
        m.title = @"By Agent";
        return m;
    }
    if ([ident isEqual:SIDE]) {
        item.image = [NSImage imageWithSystemSymbolName:@"sidebar.leading" accessibilityDescription:@"Sidebar"];
        item.label = @"Sidebar";
        item.toolTip = @"Hide or show the sidebar";
        item.action = @selector(side:);
    } else {
        item.image = [NSImage imageWithSystemSymbolName:@"arrow.clockwise" accessibilityDescription:@"Refresh"];
        item.label = @"Refresh";
        item.toolTip = @"Ask every source for its limits now";
        item.action = @selector(refresh:);
    }
    return item;
}

- (NSMenu *)groups {
    NSMenu *m = [NSMenu new];
    for (NSString *v in @[@"agent", @"model", @"project"]) {
        NSMenuItem *i = [m addItemWithTitle:[@"By " stringByAppendingString:v.capitalizedString] action:@selector(choose:) keyEquivalent:@""];
        i.target = self;
        i.representedObject = @[@"by", v, [@"by " stringByAppendingString:v]];
    }
    return m;
}

- (NSMenuItem *)group {
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:@"Group Tokens" action:nil keyEquivalent:@""];
    i.submenu = self.groups;
    return i;
}

- (void)segment:(NSSegmentedControl *)s {
    HRChoice *c = self.choices[s.identifier];
    HRDo([NSString stringWithFormat:@"%@ %@", c.verb, c.values[(NSUInteger)s.selectedSegment]]);
}
- (void)choose:(NSMenuItem *)i { HRDo([i.representedObject lastObject]); }
- (void)refresh:(id)sender { HRDo(@"refresh"); }
- (void)settings:(id)sender { HRDo(@"settings"); }
- (void)about:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp orderFrontStandardAboutPanelWithOptions:@{
        NSAboutPanelOptionCredits: [[NSAttributedString alloc] initWithString:@"What is left on every AI plan, and where your tokens go. Nothing leaves this Mac but the questions to your own agents."
            attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:11], NSForegroundColorAttributeName: NSColor.secondaryLabelColor, NSParagraphStyleAttributeName: ({ NSMutableParagraphStyle *p = [NSMutableParagraphStyle new]; p.alignment = NSTextAlignmentCenter; p; })}]
    }];
}
- (void)side:(id)sender {
    if (!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) { [g_split toggleSidebar:nil]; return; }
    NSSplitViewItem *i = g_split.splitViewItems.firstObject;
    i.collapsed = !i.collapsed;
}
- (void)resized:(NSNotification *)note { headroom_wake(); }

- (BOOL)validateMenuItem:(NSMenuItem *)i {
    NSArray *r = i.representedObject;
    if ([r isKindOfClass:NSArray.class] && r.count == 3) i.state = [[HRShown[r[0]] description] isEqual:r[1]] ? NSControlStateValueOn : NSControlStateValueOff;
    if (i.action == @selector(side:)) i.title = g_split.splitViewItems.firstObject.collapsed ? @"Show Sidebar" : @"Hide Sidebar";
    if (i.action == @selector(refresh:)) return yes(@"up") && !yes(@"asking") && !yes(@"first");
    if (i.action == @selector(choose:) && ![i.menu isEqual:nil]) return !yes(@"first");
    return YES;
}
- (BOOL)validateToolbarItem:(NSToolbarItem *)i {
    return ![i.itemIdentifier isEqual:AGAIN] || (yes(@"up") && !yes(@"asking"));
}

- (void)update {
    NSWindow *w = g_window;
    if (!w || !HRShown) return;
    NSString *title = HRShown[@"title"], *sub = HRShown[@"subtitle"];
    if (![w.title isEqual:title]) w.title = title;
    if (![w.subtitle isEqual:sub]) w.subtitle = sub;
    NSString *layout = [self.wanted componentsJoinedByString:@" "];
    if (![layout isEqual:self.layout]) {
        self.layout = layout;
        NSArray *want = self.wanted;
        while (self.bar.items.count) [self.bar removeItemAtIndex:(NSInteger)self.bar.items.count - 1];
        for (NSString *ident in want) [self.bar insertItemWithItemIdentifier:ident atIndex:(NSInteger)self.bar.items.count];
    }
    for (NSToolbarItem *i in self.bar.items) {
        HRChoice *c = self.choices[i.itemIdentifier];
        if (c) {
            NSUInteger at = [c.values indexOfObject:[HRShown[c.key] description]];
            if (at != NSNotFound && [i.view isKindOfClass:NSSegmentedControl.class]) ((NSSegmentedControl *)i.view).selectedSegment = (NSInteger)at;
        }
        if ([i.itemIdentifier isEqual:BY]) ((NSMenuToolbarItem *)i).title = [@"By " stringByAppendingString:[HRShown[@"by"] capitalizedString]];
        if ([i.itemIdentifier isEqual:AGAIN]) i.enabled = [self validateToolbarItem:i];
    }
}

- (NSMenuItem *)item:(NSString *)title action:(SEL)action key:(NSString *)key {
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    i.target = self;
    return i;
}
- (NSMenuItem *)choice:(NSString *)title key:(NSString *)key of:(NSString *)what value:(NSString *)value line:(NSString *)line {
    NSMenuItem *i = [self item:title action:@selector(choose:) key:key];
    i.representedObject = @[what, value, line];
    return i;
}

- (NSArray<NSMenuItem *> *)pages {
    return @[[self choice:@"Limits" key:@"1" of:@"screen" value:@"limits" line:@"go limits"], [self choice:@"Tokens" key:@"2" of:@"screen" value:@"tokens" line:@"go tokens"],
             [self choice:@"Sources" key:@"3" of:@"screen" value:@"sources" line:@"go sources"]];
}

// Blood makes a small menu bar of its own. This fills it up to what a Mac app has.
- (void)menus {
    static __weak NSMenu *seen;
    NSMenu *main = NSApp.mainMenu;
    if (!main || seen == main) return;
    seen = main;
    NSMenu *app = main.itemArray.firstObject.submenu, *view = nil, *window = NSApp.windowsMenu;
    for (NSMenuItem *i in main.itemArray) if ([i.submenu.title isEqual:@"View"]) view = i.submenu;
    NSMenuItem *services = [[NSMenuItem alloc] initWithTitle:@"Services" action:nil keyEquivalent:@""];
    services.submenu = [[NSMenu alloc] initWithTitle:@"Services"];
    NSApp.servicesMenu = services.submenu;
    NSArray *top = @[[self item:@"About Headroom" action:@selector(about:) key:@""], NSMenuItem.separatorItem, [self item:@"Settings…" action:@selector(settings:) key:@","], NSMenuItem.separatorItem, services, NSMenuItem.separatorItem];
    for (NSUInteger i = 0; i < top.count; i++) [app insertItem:top[i] atIndex:(NSInteger)i];

    NSMenuItem *file = [[NSMenuItem alloc] initWithTitle:@"File" action:nil keyEquivalent:@""];
    file.submenu = [[NSMenu alloc] initWithTitle:@"File"];
    for (NSMenuItem *i in window.itemArray.copy) if ([i.keyEquivalent isEqual:@"w"]) [window removeItem:i];
    [file.submenu addItemWithTitle:@"Close Window" action:@selector(performClose:) keyEquivalent:@"w"];
    [main insertItem:file atIndex:1];

    NSMutableArray *items = [self.pages mutableCopy];
    [items addObjectsFromArray:@[NSMenuItem.separatorItem, [self choice:@"Used So Far" key:@"" of:@"mode" value:@"used" line:@"mode used"], [self choice:@"Will It Last" key:@"" of:@"mode" value:@"last" line:@"mode last"], NSMenuItem.separatorItem,
        [self choice:@"As Chart" key:@"" of:@"view" value:@"chart" line:@"view chart"], [self choice:@"As Table" key:@"" of:@"view" value:@"table" line:@"view table"], [self choice:@"Count Cache Reads" key:@"" of:@"cache" value:@"1" line:@"cache"], [self group], NSMenuItem.separatorItem,
        [self item:@"Refresh Limits" action:@selector(refresh:) key:@"r"], NSMenuItem.separatorItem]];
    NSMenuItem *side = [self item:@"Hide Sidebar" action:@selector(side:) key:@"s"];
    side.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    [items addObject:side];
    for (NSUInteger i = 0; i < items.count; i++) [view insertItem:items[i] atIndex:(NSInteger)i];
}

- (NSMenu *)context {
    NSMenu *m = [NSMenu new];
    if (yes(@"first")) return m;
    if (is(@"screen", @"limits")) {
        [m addItem:[self item:@"Refresh Limits" action:@selector(refresh:) key:@""]];
        [m addItem:NSMenuItem.separatorItem];
        [m addItem:[self choice:@"Used So Far" key:@"" of:@"mode" value:@"used" line:@"mode used"]];
        [m addItem:[self choice:@"Will It Last" key:@"" of:@"mode" value:@"last" line:@"mode last"]];
        [m addItem:NSMenuItem.separatorItem];
        [m addItem:[self choice:@"Copy Limits" key:@"" of:@"" value:@"-" line:@"copy"]];
    } else if (is(@"screen", @"tokens")) {
        for (NSMenuItem *i in self.groups.itemArray.copy) { [i.menu removeItem:i]; [m addItem:i]; }
        [m addItem:NSMenuItem.separatorItem];
        [m addItem:[self choice:@"As Chart" key:@"" of:@"view" value:@"chart" line:@"view chart"]];
        [m addItem:[self choice:@"As Table" key:@"" of:@"view" value:@"table" line:@"view table"]];
        [m addItem:[self choice:@"Count Cache Reads" key:@"" of:@"cache" value:@"1" line:@"cache"]];
        [m addItem:NSMenuItem.separatorItem];
        [m addItem:[self choice:@"Copy Tokens" key:@"" of:@"" value:@"-" line:@"copy"]];
    }
    return m;
}
@end

// The sidebar: a real source list, seen and clicked through the hole that Blood leaves for it.
@interface HRSidebar : NSViewController <NSTableViewDataSource, NSTableViewDelegate>
@property NSTableView *table;
@property NSTextField *status;
@property NSImageView *dot;
@property BOOL telling;
@end

@implementation HRSidebar
static NSArray<NSArray<NSString *> *> *pages(void) {
    return @[@[@"limits", @"Limits", @"gauge.with.dots.needle.33percent"], @[@"tokens", @"Tokens", @"chart.bar.xaxis"], @[@"sources", @"Sources", @"powerplug"]];
}
- (void)loadView {
    NSView *v = [NSView new];
    self.table = [NSTableView new];
    [self.table addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"page"]];
    self.table.headerView = nil;
    self.table.style = NSTableViewStyleSourceList;
    self.table.rowHeight = 32;
    self.table.intercellSpacing = NSMakeSize(0, 0);
    self.table.backgroundColor = NSColor.clearColor;
    self.table.allowsEmptySelection = YES;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.accessibilityLabel = @"Screens";
    NSScrollView *scroll = [NSScrollView new];
    scroll.documentView = self.table;
    scroll.drawsBackground = NO;
    scroll.verticalScrollElasticity = NSScrollElasticityNone;
    self.status = [NSTextField labelWithString:@""];
    self.status.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    self.status.textColor = NSColor.secondaryLabelColor;
    self.dot = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"circle.fill" accessibilityDescription:nil]];
    self.dot.accessibilityElement = NO;
    self.dot.cell.accessibilityElement = NO;
    self.dot.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:7 weight:NSFontWeightRegular];
    for (NSView *x in @[scroll, self.dot, self.status]) { x.translatesAutoresizingMaskIntoConstraints = NO; [v addSubview:x]; }
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [scroll.trailingAnchor constraintEqualToAnchor:v.trailingAnchor], [scroll.topAnchor constraintEqualToAnchor:v.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.status.topAnchor constant:-8],
        [self.dot.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:20], [self.dot.centerYAnchor constraintEqualToAnchor:self.status.centerYAnchor],
        [self.status.leadingAnchor constraintEqualToAnchor:self.dot.trailingAnchor constant:7], [self.status.trailingAnchor constraintLessThanOrEqualToAnchor:v.trailingAnchor constant:-10], [self.status.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-14]]];
    self.view = v;
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return (NSInteger)pages().count; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    NSArray *p = pages()[(NSUInteger)row];
    NSTableCellView *cell = [NSTableCellView new];
    NSImageView *image = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:p[2] accessibilityDescription:nil]];
    NSTextField *label = [NSTextField labelWithString:p[1]];
    image.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightRegular];
    for (NSView *x in @[image, label]) { x.translatesAutoresizingMaskIntoConstraints = NO; [cell addSubview:x]; }
    cell.imageView = image;
    cell.textField = label;
    cell.accessibilityLabel = p[1];
    [NSLayoutConstraint activateConstraints:@[
        [image.centerXAnchor constraintEqualToAnchor:cell.leadingAnchor constant:12], [image.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
        [label.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:29], [label.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor]]];
    return cell;
}
- (BOOL)tableView:(NSTableView *)t shouldSelectRow:(NSInteger)row { return !yes(@"first"); }
- (void)tableViewSelectionDidChange:(NSNotification *)n {
    if (self.telling || self.table.selectedRow < 0) return;
    HRDo([@"go " stringByAppendingString:pages()[(NSUInteger)self.table.selectedRow][0]]);
}
- (void)update {
    if (!HRShown) return;
    NSInteger want = -1;
    if (!yes(@"first")) for (NSUInteger i = 0; i < pages().count; i++) if (is(@"screen", pages()[i][0])) want = (NSInteger)i;
    // There is nowhere to go before the first start is done.
    self.table.alphaValue = yes(@"first") ? 0.4 : 1;
    if (want != self.table.selectedRow) {
        self.telling = YES;
        if (want < 0) [self.table deselectAll:nil]; else [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)want] byExtendingSelection:NO];
        self.telling = NO;
    }
    if (![self.status.stringValue isEqual:HRShown[@"status"]]) self.status.stringValue = HRShown[@"status"];
    NSString *light = HRShown[@"light"];
    self.dot.contentTintColor = [light isEqual:@"up"] ? NSColor.systemGreenColor : [light isEqual:@"starting"] ? NSColor.systemOrangeColor : NSColor.systemRedColor;
}
@end

static HRSidebar *g_side;

// Clicks on the sidebar go through Blood's view, which covers the whole window, to the list.
static NSView *(*g_hit)(id, SEL, NSPoint);
static NSView *hit(NSView *self, SEL cmd, NSPoint p) {
    if (self.window == g_window) {
        NSPoint at = [self.superview convertPoint:p toView:g_split.view];
        if (!g_split.splitViewItems.firstObject.collapsed && at.x < NSMaxX([g_side.view convertRect:g_side.view.bounds toView:g_split.view])) return nil;
    }
    return g_hit(self, cmd, p);
}

static HRChrome *chrome(void) {
    if (!g_chrome) {
        HRChrome *c = [HRChrome new];
        c.choices = [NSMutableDictionary new];
        g_chrome = c;
    }
    return g_chrome;
}

void headroom_show(const uint8_t *json, uint64_t len) {
    @autoreleasepool {
        NSDictionary *d = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:json length:(NSUInteger)len] options:0 error:nil];
        if (![d isKindOfClass:NSDictionary.class]) return;
        HRShown = d;
        [chrome() update];
        [g_side update];
        HRSettingsUpdate();
    }
}

static NSViewController *blank(void) {
    NSViewController *c = [NSViewController new];
    c.view = [NSView new];
    return c;
}

// Blood draws the whole window in one view with holes where the sidebar is. Behind it goes a real
// split view, which brings the system's sidebar and tells the toolbar where the title starts.
void headroom_dress(void) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        [chrome() menus];
        if (g_window) return;
        for (NSWindow *w in NSApp.windows) {
            if ([w isKindOfClass:NSPanel.class] || ![w.title isEqual:@"Headroom"]) continue;
            NSView *drawing = nil;
            for (NSView *v in w.contentView.subviews) if ([NSStringFromClass(v.class) hasPrefix:@"UiMetal"]) drawing = v;
            if (!drawing) continue;
            g_window = w;
            for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
            g_split = [NSSplitViewController new];
            g_side = [HRSidebar new];
            if (!g_hit) {
                Method m = class_getInstanceMethod(drawing.class, @selector(hitTest:));
                g_hit = (void *)method_getImplementation(m);
                if (!class_addMethod(drawing.class, @selector(hitTest:), (IMP)hit, method_getTypeEncoding(m))) method_setImplementation(m, (IMP)hit);
            }
            NSSplitViewItem *side = [NSSplitViewItem sidebarWithViewController:g_side];
            side.minimumThickness = side.maximumThickness = 200;
            side.allowsFullHeightLayout = YES;
            [g_split addSplitViewItem:side];
            [g_split addSplitViewItem:[NSSplitViewItem splitViewItemWithViewController:blank()]];
            g_split.view.frame = w.contentView.bounds;
            g_split.view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
            g_split.splitView.autosaveName = @"Headroom Sidebar";
            [w.contentView addSubview:g_split.view positioned:NSWindowBelow relativeTo:drawing];
            [NSNotificationCenter.defaultCenter addObserver:chrome() selector:@selector(resized:) name:NSSplitViewDidResizeSubviewsNotification object:g_split.splitView];
            for (NSNotificationName n in @[NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification, NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification])
                [NSNotificationCenter.defaultCenter addObserver:chrome() selector:@selector(resized:) name:n object:w];
            for (NSNotificationName n in @[NSSystemColorsDidChangeNotification]) [NSNotificationCenter.defaultCenter addObserver:chrome() selector:@selector(resized:) name:n object:nil];
            [NSWorkspace.sharedWorkspace.notificationCenter addObserver:chrome() selector:@selector(resized:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];

            NSToolbar *bar = [[NSToolbar alloc] initWithIdentifier:@"headroom.main"];
            bar.delegate = chrome();
            bar.displayMode = NSToolbarDisplayModeIconOnly;
            bar.allowsUserCustomization = NO;
            chrome().bar = bar;
            chrome().layout = [chrome().wanted componentsJoinedByString:@" "];
            w.toolbar = bar;
            w.toolbarStyle = NSWindowToolbarStyleUnified;
            w.titleVisibility = NSWindowTitleVisible;
            w.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
            w.tabbingMode = NSWindowTabbingModeDisallowed;
            // Its place is remembered below, and the app opens this window itself.
            w.restorable = NO;
            if (![w setFrameUsingName:@"Headroom Main"]) [w center];
            [w setFrameAutosaveName:@"Headroom Main"];
            [chrome() update];
            [g_side update];

            [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown | NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *e) {
                BOOL second = e.type == NSEventTypeRightMouseDown || (e.modifierFlags & NSEventModifierFlagControl);
                if (!second || e.window != g_window || e.locationInWindow.y > NSMaxY(g_window.contentLayoutRect)) return e;
                NSMenu *m = [chrome() context];
                if (!m.numberOfItems) return e;
                [NSMenu popUpContextMenu:m withEvent:e forView:drawing];
                return nil;
            }];
            break;
        }
    }
}

// The panel under the menu bar item: the system's own menu material, with the corners of its panels.
// Blood's loop has no pool of its own: without one here, every closed panel would stay in memory.
void headroom_dress_panel(void) { @autoreleasepool {
    static char dressed;
    for (NSWindow *w in NSApp.windows) {
        if (![w isKindOfClass:NSPanel.class] || ![NSStringFromClass(w.class) hasPrefix:@"Ui"] || !w.visible || objc_getAssociatedObject(w, &dressed)) continue;
        NSView *drawing = nil;
        for (NSView *v in w.contentView.subviews) if ([NSStringFromClass(v.class) hasPrefix:@"UiMetal"]) drawing = v;
        if (!drawing) continue;
        objc_setAssociatedObject(w, &dressed, @YES, OBJC_ASSOCIATION_RETAIN);
        __weak NSWindow *panel = w;
        for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
        NSView *back;
        if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency) {
            NSBox *g = [NSBox new];
            g.boxType = NSBoxCustom;
            g.cornerRadius = 18;
            g.fillColor = NSColor.windowBackgroundColor;
            g.borderColor = NSColor.separatorColor;
            back = g;
        } else if (@available(macOS 26.0, *)) {
            NSGlassEffectView *g = [NSGlassEffectView new];
            g.cornerRadius = 18;
            // Enough of the window's own colour to read small text over any wallpaper.
            g.tintColor = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *a) { return [NSColor.windowBackgroundColor colorWithAlphaComponent:0.72]; }];
            back = g;
        } else {
            NSVisualEffectView *g = [NSVisualEffectView new];
            g.material = NSVisualEffectMaterialPopover;
            g.state = NSVisualEffectStateActive;
            g.wantsLayer = YES;
            g.layer.cornerRadius = 12;
            g.layer.masksToBounds = YES;
            back = g;
        }
        back.frame = w.contentView.bounds;
        back.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [w.contentView addSubview:back positioned:NSWindowBelow relativeTo:drawing];
        w.opaque = NO;
        w.backgroundColor = NSColor.clearColor;
        w.contentView.wantsLayer = YES;
        w.contentView.layer.cornerRadius = 18;
        w.contentView.layer.cornerCurve = kCACornerCurveContinuous;
        w.contentView.layer.masksToBounds = YES;
        // The shadow follows the round corners once Blood has drawn, which is a moment later.
        for (int i = 1; i <= 4; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, i * 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [panel invalidateShadow]; });
    }
} }

uint32_t headroom_wishes(float *side, uint32_t *accent) {
    @autoreleasepool {
        NSAppearance *now = NSApp ? NSApp.effectiveAppearance : NSAppearance.currentDrawingAppearance;
        NSAppearanceName best = [now bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        NSWorkspace *ws = NSWorkspace.sharedWorkspace;
        uint32_t w = [best isEqualToString:NSAppearanceNameDarkAqua] ? 1u : 0u;
        if (ws.accessibilityDisplayShouldIncreaseContrast) w |= 2;
        if (ws.accessibilityDisplayShouldReduceTransparency) w |= 4;
        if (ws.accessibilityDisplayShouldReduceMotion) w |= 8;
        if (g_window.isKeyWindow || g_window.isMainWindow) w |= 16;
        if (g_window.styleMask & NSWindowStyleMaskFullScreen) w |= 32;
        NSSplitView *s = g_split.splitView;
        *side = 200;
        if (s.subviews.count > 1) {
            // Mid-animation the sidebar slides out to the left, and the page follows its right edge.
            NSRect f = [s.arrangedSubviews[0] convertRect:s.arrangedSubviews[0].bounds toView:s];
            *side = g_split.splitViewItems.firstObject.collapsed && s.arrangedSubviews[0].hidden ? 0 : (float)MAX(0, MIN(200, NSMaxX(f)));
        }
        __block uint32_t rgb = 0x0088ff;
        [now performAsCurrentDrawingAppearance:^{
            NSColor *c = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
            rgb = (uint32_t)lround(c.redComponent * 255) << 16 | (uint32_t)lround(c.greenComponent * 255) << 8 | (uint32_t)lround(c.blueComponent * 255);
        }];
        *accent = rgb;
        return w;
    }
}
