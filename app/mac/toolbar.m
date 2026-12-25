// The toolbar: what is new or wrong at its left, the two pages in its middle, and Refresh and Settings at its right.
// What belongs to one page is on that page.
#import "shared.h"

static NSToolbarItemIdentifier const STATUS = @"headroom.status";
static NSToolbarItemIdentifier const BACK = @"headroom.back";
static NSToolbarItemIdentifier const PAGES = @"headroom.pages";
static NSToolbarItemIdentifier const REFRESH = @"headroom.refresh";
static NSToolbarItemIdentifier const SETTINGS = @"headroom.settings";

// More would push the pages out of the middle of the smallest window.
static const CGFloat STATUS_WIDE = 190;

// In the order of the segments.
static const HeadroomCommand OPENS[] = {HeadroomGoLimits, HeadroomGoTokens};

@interface HeadroomToolbar ()
@property NSToolbar *bar;
@property NSArray<NSToolbarItemIdentifier> *layout;
@property NSButton *status;
@property NSSegmentedControl *pages;
// The settings lie over the page. What is left of it is too narrow for the words of the status.
@property BOOL tight;
@property NSLayoutConstraint *dot;
@property (weak) NSWindow *window;
@end

@implementation HeadroomToolbar
- (void)addTo:(NSWindow *)window {
    self.bar = [[NSToolbar alloc] initWithIdentifier:@"headroom.main"];
    self.bar.delegate = self;
    self.bar.displayMode = NSToolbarDisplayModeIconOnly;
    self.bar.allowsUserCustomization = NO;
    self.bar.centeredItemIdentifiers = [NSSet setWithObject:PAGES];
    self.window = window;
    self.layout = self.wanted;
    window.toolbar = self.bar;
    window.toolbarStyle = NSWindowToolbarStyleUnified;
}

- (NSArray<NSToolbarItemIdentifier> *)wanted {
    NSToolbarItemIdentifier const flexible = NSToolbarFlexibleSpaceItemIdentifier;
    // There is nowhere to go before the first start is done.
    if (HeadroomYes(@"first")) return @[flexible, SETTINGS];
    NSToolbarItemIdentifier const left = HeadroomIs(@"agent", @"") ? STATUS : BACK;
    if (self.tight) return @[left, PAGES, flexible, REFRESH, SETTINGS];
    return @[left, flexible, PAGES, flexible, REFRESH, SETTINGS];
}
- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)bar { return self.wanted; }
- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)bar {
    return @[STATUS, BACK, PAGES, REFRESH, SETTINGS, NSToolbarFlexibleSpaceItemIdentifier];
}

- (NSToolbarItem *)statusItem {
    self.status = [NSButton buttonWithTitle:@"" target:self action:@selector(press:)];
    self.status.bezelStyle = NSBezelStyleAccessoryBar;
    self.status.showsBorderOnlyWhileMouseInside = YES;
    self.status.imagePosition = NSImageLeading;
    self.status.imageHugsTitle = YES;
    self.status.lineBreakMode = NSLineBreakByTruncatingTail;
    self.status.toolTip = @"Show the agents and where their numbers come from";
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:STATUS];
    // On its own, the button would get a plate of glass like the ones that do something with the page.
    NSView *plain = [NSView new];
    HeadroomAdd(plain, @[self.status]);
    [NSLayoutConstraint activateConstraints:@[
        [plain.heightAnchor constraintEqualToConstant:28],
        [self.status.leadingAnchor constraintEqualToAnchor:plain.leadingAnchor],
        [self.status.trailingAnchor constraintEqualToAnchor:plain.trailingAnchor],
        [self.status.centerYAnchor constraintEqualToAnchor:plain.centerYAnchor],
        [self.status.widthAnchor constraintLessThanOrEqualToConstant:STATUS_WIDE],
    ]];
    self.dot = [self.status.widthAnchor constraintEqualToConstant:26];
    self.dot.active = self.tight;
    item.view = plain;
    item.label = @"Status";
    if (@available(macOS 26.0, *)) item.style = NSToolbarItemStylePlain;
    item.bordered = NO;
    return item;
}

- (NSToolbarItem *)pagesItem {
    NSArray<NSString *> *names = @[@"Limits", @"Tokens"];
    self.pages = [NSSegmentedControl segmentedControlWithLabels:names trackingMode:NSSegmentSwitchTrackingSelectOne
                                                         target:self action:@selector(page:)];
    self.pages.accessibilityLabel = @"Page";
    for (NSInteger i = 0; i < 2; i++) [self.pages setWidth:78 forSegment:i];
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:PAGES];
    item.view = self.pages;
    item.label = @"Page";
    item.visibilityPriority = NSToolbarItemVisibilityPriorityUser;
    return item;
}

- (NSToolbarItem *)button:(NSToolbarItemIdentifier)ident symbol:(NSString *)symbol label:(NSString *)label
                   action:(SEL)action {
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:ident];
    item.bordered = YES;
    item.image = HeadroomSymbol(symbol, label);
    item.label = label;
    item.target = self;
    item.action = action;
    item.visibilityPriority = NSToolbarItemVisibilityPriorityHigh;
    return item;
}

- (NSToolbarItem *)toolbar:(NSToolbar *)bar itemForItemIdentifier:(NSToolbarItemIdentifier)ident
 willBeInsertedIntoToolbar:(BOOL)flag {
    if ([ident isEqual:STATUS]) return self.statusItem;
    if ([ident isEqual:PAGES]) return self.pagesItem;
    if ([ident isEqual:BACK]) {
        NSToolbarItem *back = [self button:ident symbol:@"chevron.left" label:@"Back" action:@selector(back:)];
        back.toolTip = @"Back (⌘[)";
        back.navigational = YES;
        return back;
    }
    if ([ident isEqual:SETTINGS]) {
        NSToolbarItem *gear = [self button:ident symbol:@"gearshape" label:@"Settings" action:@selector(settings:)];
        gear.toolTip = @"Settings (⌘,)";
        return gear;
    }
    return [self button:ident symbol:@"arrow.clockwise" label:@"Refresh" action:@selector(refresh:)];
}

- (void)press:(id)sender { HeadroomDo(HeadroomPressStatus); }
- (void)back:(id)sender { HeadroomDo(HeadroomBack); }
- (void)page:(NSSegmentedControl *)s { HeadroomDo(OPENS[s.selectedSegment]); }
- (void)settings:(id)sender {
    HeadroomDo(HeadroomYes(@"settings_open") ? HeadroomCloseSettings : HeadroomOpenSettings);
}
- (void)refresh:(id)sender { HeadroomDo(HeadroomRefreshHere()); }

- (BOOL)validateToolbarItem:(NSToolbarItem *)i {
    return ![i.itemIdentifier isEqual:REFRESH] || HeadroomCanRefresh(HeadroomRefreshHere());
}

- (void)updateStatus {
    NSString *words = HeadroomText(@"status"), *light = HeadroomText(@"light");
    NSString *now = [NSString stringWithFormat:@"%@ %@ %d", light, words, self.tight];
    if (!self.status || [self.status.identifier isEqual:now]) return;
    self.status.identifier = now;
    self.dot.active = self.tight;
    NSColor *colour = [light isEqual:@"up"] ? NSColor.systemGreenColor
        : [light isEqual:@"down"] ? NSColor.systemRedColor : NSColor.systemOrangeColor;
    NSImageSymbolConfiguration *dot = [[NSImageSymbolConfiguration configurationWithPointSize:7 weight:NSFontWeightRegular]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[colour]]];
    self.status.image = [HeadroomSymbol(@"circle.fill", nil) imageWithSymbolConfiguration:dot];
    BOOL calm = [light isEqual:@"up"];
    self.status.attributedTitle = [[NSAttributedString alloc] initWithString:self.tight ? @"" : [@" " stringByAppendingString:words] attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:calm ? NSFontWeightRegular : NSFontWeightMedium],
        NSForegroundColorAttributeName: calm ? NSColor.secondaryLabelColor : NSColor.labelColor,
    }];
    self.status.accessibilityLabel = self.status.cell.accessibilityLabel = words;
    self.status.toolTip = self.tight ? words : @"Show the agents and where their numbers come from";
}

- (void)fit {
    if (HeadroomSettingsCover(self.window) != self.tight) [self update];
}

- (void)update {
    BOOL tight = HeadroomSettingsCover(self.window);
    if (tight != self.tight) {
        self.tight = tight;
        self.bar.centeredItemIdentifiers = tight ? [NSSet set] : [NSSet setWithObject:PAGES];
    }
    NSArray<NSToolbarItemIdentifier> *wanted = self.wanted;
    if (![wanted isEqual:self.layout]) {
        self.layout = wanted;
        // Only what differs, or the tabs would blink when an agent's page opens.
        for (NSInteger i = (NSInteger)self.bar.items.count - 1; i >= 0; i--) {
            if (![wanted containsObject:self.bar.items[(NSUInteger)i].itemIdentifier]) [self.bar removeItemAtIndex:i];
        }
        for (NSUInteger i = 0; i < wanted.count; i++) {
            BOOL there = i < self.bar.items.count && [self.bar.items[i].itemIdentifier isEqual:wanted[i]];
            if (there) continue;
            if (self.bar.items.count > wanted.count) [self.bar removeItemAtIndex:(NSInteger)i--];
            else [self.bar insertItemWithItemIdentifier:wanted[i] atIndex:(NSInteger)i];
        }
    }
    [self updateStatus];
    for (NSInteger i = 0; i < 2; i++) if (HeadroomHolds(OPENS[i])) self.pages.selectedSegment = i;
    for (NSToolbarItem *i in self.bar.items) {
        if (![i.itemIdentifier isEqual:REFRESH]) continue;
        i.enabled = [self validateToolbarItem:i];
        switch (HeadroomRefreshHere()) {
            case HeadroomRefreshTokens: i.toolTip = @"Count new tokens in the agents’ files now"; break;
            case HeadroomRefreshBoth: i.toolTip = @"Ask every agent for its limits and count new tokens now"; break;
            default: i.toolTip = @"Ask every agent for its limits now";
        }
    }
}
@end
