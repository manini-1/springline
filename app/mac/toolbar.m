// The toolbar. Which controls it has depends on the screen, and each control does the
// command that its choice stands for.
#import "shared.h"

static NSToolbarItemIdentifier const SIDE = @"headroom.side";
static NSToolbarItemIdentifier const GAP = @"headroom.gap";
static NSToolbarItemIdentifier const MODE = @"headroom.mode";
static NSToolbarItemIdentifier const DAYS = @"headroom.days";
static NSToolbarItemIdentifier const BY = @"headroom.by";
static NSToolbarItemIdentifier const VIEW = @"headroom.view";
static NSToolbarItemIdentifier const REFRESH = @"headroom.refresh";

// A row of segments, each with its command.
@interface HeadroomSegments : NSObject
@property NSString *name;
@property NSArray<NSString *> *labels;
@property NSArray<NSNumber *> *commands;
@property (nullable) NSArray<NSImage *> *symbols;
@end
@implementation HeadroomSegments
+ (HeadroomSegments *)name:(NSString *)name labels:(NSArray *)labels does:(NSArray *)commands {
    HeadroomSegments *s = [HeadroomSegments new];
    s.name = name;
    s.labels = labels;
    s.commands = commands;
    return s;
}
@end

@interface HeadroomToolbar ()
@property NSDictionary<NSToolbarItemIdentifier, HeadroomSegments *> *segments;
@property NSToolbar *bar;
@property NSSplitView *split;
@property NSArray<NSToolbarItemIdentifier> *layout;
@end

@implementation HeadroomToolbar
- (void)addTo:(NSWindow *)window split:(NSSplitView *)split {
    HeadroomSegments *view = [HeadroomSegments name:@"View" labels:@[@"Show as Chart", @"Show as Table"]
                                               does:@[@(HeadroomViewChart), @(HeadroomViewTable)]];
    view.symbols = @[HeadroomSymbol(@"chart.bar.xaxis", @"Chart"), HeadroomSymbol(@"tablecells", @"Table")];
    self.segments = @{
        MODE: [HeadroomSegments name:@"Show" labels:@[@"Used So Far", @"Will It Last"]
                                does:@[@(HeadroomModeUsed), @(HeadroomModeLast)]],
        DAYS: [HeadroomSegments name:@"Period" labels:@[@"Today", @"7 Days", @"30 Days", @"All"]
                                does:@[@(HeadroomDaysToday), @(HeadroomDays7), @(HeadroomDays30), @(HeadroomDaysAll)]],
        VIEW: view,
    };
    self.split = split;
    self.bar = [[NSToolbar alloc] initWithIdentifier:@"headroom.main"];
    self.bar.delegate = self;
    self.bar.displayMode = NSToolbarDisplayModeIconOnly;
    self.bar.allowsUserCustomization = NO;
    self.layout = self.wanted;
    window.toolbar = self.bar;
    window.toolbarStyle = NSWindowToolbarStyleUnified;
}

- (NSArray<NSToolbarItemIdentifier> *)wanted {
    NSToolbarItemIdentifier const flexible = NSToolbarFlexibleSpaceItemIdentifier;
    NSToolbarItemIdentifier const space = NSToolbarSpaceItemIdentifier;
    NSArray *left = @[flexible, SIDE, GAP, flexible];
    if (HeadroomYes(@"first")) return left;
    if (HeadroomIs(@"screen", @"limits")) {
        // A look that shows its limits in one way only has none to choose from.
        NSArray *right = HeadroomIs(@"mode", @"") ? @[REFRESH] : @[MODE, space, REFRESH];
        return [left arrayByAddingObjectsFromArray:right];
    }
    if (HeadroomIs(@"screen", @"tokens")) {
        return [left arrayByAddingObjectsFromArray:@[DAYS, space, BY, VIEW, space, REFRESH]];
    }
    return left;
}
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)bar { return self.wanted; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)bar {
    return @[SIDE, GAP, MODE, DAYS, BY, VIEW, REFRESH,
             NSToolbarFlexibleSpaceItemIdentifier, NSToolbarSpaceItemIdentifier];
}

- (NSToolbarItem *)segmentsItem:(NSToolbarItemIdentifier)ident {
    HeadroomSegments *from = self.segments[ident];
    NSSegmentSwitchTracking one = NSSegmentSwitchTrackingSelectOne;
    SEL act = @selector(segment:);
    NSArray<NSImage *> *symbols = from.symbols;
    NSSegmentedControl *s = symbols
        ? [NSSegmentedControl segmentedControlWithImages:symbols trackingMode:one target:self action:act]
        : [NSSegmentedControl segmentedControlWithLabels:from.labels trackingMode:one target:self action:act];
    s.identifier = ident;
    s.accessibilityLabel = from.name;
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:ident];
    item.view = s;
    item.label = from.name;
    // What the overflow menu shows when the window is too narrow.
    NSMenuItem *menu = [[NSMenuItem alloc] initWithTitle:from.name action:nil keyEquivalent:@""];
    NSMenu *choices = [NSMenu new];
    for (NSUInteger i = 0; i < from.labels.count; i++) {
        if (from.symbols) [s setToolTip:from.labels[i] forSegment:(NSInteger)i];
        [choices addItem:[HeadroomMenus.shared choice:from.labels[i] does:from.commands[i].integerValue]];
    }
    menu.submenu = choices;
    item.menuFormRepresentation = menu;
    return item;
}

- (NSToolbarItem *)button:(NSToolbarItemIdentifier)ident symbol:(NSString *)symbol label:(NSString *)label
                      tip:(NSString *)tip action:(SEL)action {
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:ident];
    item.bordered = YES;
    item.image = HeadroomSymbol(symbol, label);
    item.label = label;
    item.toolTip = tip;
    item.target = self;
    item.action = action;
    return item;
}

- (NSToolbarItem *)toolbar:(NSToolbar *)bar itemForItemIdentifier:(NSToolbarItemIdentifier)ident
 willBeInsertedIntoToolbar:(BOOL)flag {
    if (self.segments[ident]) return [self segmentsItem:ident];
    if ([ident isEqual:GAP]) {
        return [NSTrackingSeparatorToolbarItem trackingSeparatorToolbarItemWithIdentifier:GAP splitView:self.split
                                                                             dividerIndex:0];
    }
    if ([ident isEqual:BY]) {
        NSMenuToolbarItem *m = [[NSMenuToolbarItem alloc] initWithItemIdentifier:ident];
        m.menu = HeadroomMenus.shared.groups;
        m.showsIndicator = YES;
        m.label = @"Group By";
        m.toolTip = @"Group tokens by agent, model or project";
        m.title = @"By Agent";
        return m;
    }
    if ([ident isEqual:SIDE]) {
        return [self button:ident symbol:@"sidebar.leading" label:@"Sidebar" tip:@"Hide or show the sidebar"
                     action:@selector(side:)];
    }
    // The items are made anew for each page.
    NSString *tip = HeadroomRefreshHere() == HeadroomRefreshTokens ? @"Count new tokens in the agents’ files now"
                                                                   : @"Ask every source for its limits now";
    NSToolbarItem *refresh = [self button:ident symbol:@"arrow.clockwise" label:@"Refresh" tip:tip
                                   action:@selector(refresh:)];
    // In a narrow window the others go into the overflow menu first.
    refresh.visibilityPriority = NSToolbarItemVisibilityPriorityHigh;
    return refresh;
}

- (void)segment:(NSSegmentedControl *)s {
    HeadroomSegments *from = self.segments[s.identifier ?: @""];
    if (from) HeadroomDo(from.commands[(NSUInteger)s.selectedSegment].integerValue);
}
- (void)side:(id)sender { HeadroomToggleSidebar(); }
- (void)refresh:(id)sender { HeadroomDo(HeadroomRefreshHere()); }

- (BOOL)validateToolbarItem:(NSToolbarItem *)i {
    return ![i.itemIdentifier isEqual:REFRESH] || HeadroomCanRefresh(HeadroomRefreshHere());
}

- (void)update {
    NSArray<NSToolbarItemIdentifier> *wanted = self.wanted;
    if (![wanted isEqual:self.layout]) {
        self.layout = wanted;
        while (self.bar.items.count) [self.bar removeItemAtIndex:(NSInteger)self.bar.items.count - 1];
        for (NSToolbarItemIdentifier ident in wanted) {
            [self.bar insertItemWithItemIdentifier:ident atIndex:(NSInteger)self.bar.items.count];
        }
    }
    for (NSToolbarItem *i in self.bar.items) {
        HeadroomSegments *from = self.segments[i.itemIdentifier];
        if ([i.itemIdentifier isEqual:MODE]) [(NSSegmentedControl *)i.view setLabel:HeadroomAmountsMode() forSegment:0];
        for (NSUInteger at = 0; at < from.commands.count; at++) {
            if (HeadroomHolds(from.commands[at].integerValue)) ((NSSegmentedControl *)i.view).selectedSegment = (NSInteger)at;
        }
        if ([i.itemIdentifier isEqual:BY]) {
            ((NSMenuToolbarItem *)i).title = [@"By " stringByAppendingString:HeadroomText(@"by").capitalizedString];
        }
        if ([i.itemIdentifier isEqual:REFRESH]) i.enabled = [self validateToolbarItem:i];
    }
}
@end
