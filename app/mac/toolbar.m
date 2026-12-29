// The toolbar: what is new or wrong at its left, the two pages in its middle, and Refresh and Settings at its right.
// What belongs to one page is on that page.
#import "shared.h"

static NSToolbarItemIdentifier const STATUS = @"springline.status";
static NSToolbarItemIdentifier const BACK = @"springline.back";
static NSToolbarItemIdentifier const PAGES = @"springline.pages";
static NSToolbarItemIdentifier const REFRESH = @"springline.refresh";
static NSToolbarItemIdentifier const SETTINGS = @"springline.settings";

// The air between the status and the pages, and what its button adds to its words: the dot and the edges.
static const CGFloat STATUS_AIR = 14, STATUS_MORE = 26;
// How wide only the dot is, for a window without room for any words.
static const CGFloat DOT_WIDE = 26;

// In the order of the segments.
static const SpringlineCommand OPENS[] = {SpringlineGoLimits, SpringlineGoTokens};

@interface SpringlineToolbar ()
@property NSToolbar *bar;
@property NSArray<NSToolbarItemIdentifier> *layout;
@property NSButton *status;
@property NSSegmentedControl *pages;
// The settings lie over the page, and the pages stand right after the status.
@property BOOL tight;
@property NSLayoutConstraint *wide;
@property NSButton *again;
@property SpringlineWheel *wheel;
@property (weak) NSWindow *window;
@end

@implementation SpringlineToolbar
- (void)addTo:(NSWindow *)window {
    self.bar = [[NSToolbar alloc] initWithIdentifier:@"springline.main"];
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
    if (SpringlineYes(@"first")) return @[flexible, SETTINGS];
    NSToolbarItemIdentifier const left = SpringlineIs(@"agent", @"") ? STATUS : BACK;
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
    SpringlineAdd(plain, @[self.status]);
    [NSLayoutConstraint activateConstraints:@[
        [plain.heightAnchor constraintEqualToConstant:28],
        [self.status.leadingAnchor constraintEqualToAnchor:plain.leadingAnchor],
        [self.status.trailingAnchor constraintEqualToAnchor:plain.trailingAnchor],
        [self.status.centerYAnchor constraintEqualToAnchor:plain.centerYAnchor],
    ]];
    self.wide = [self.status.widthAnchor constraintLessThanOrEqualToConstant:DOT_WIDE];
    self.wide.active = YES;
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
    item.image = SpringlineSymbol(symbol, label);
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
    return self.refreshItem;
}

// The wheel over the button draws its arrow, also at rest, so that nothing jumps when it begins to turn.
- (NSToolbarItem *)refreshItem {
    NSImage *arrow = SpringlineSymbol(@"arrow.clockwise", @"Refresh");
    NSImage *nothing = [NSImage imageWithSize:arrow.size flipped:NO drawingHandler:^BOOL(NSRect r) { return YES; }];
    NSButton *button = [NSButton buttonWithImage:nothing target:self action:@selector(refresh:)];
    button.bezelStyle = NSBezelStyleToolbar;
    button.accessibilityLabel = @"Refresh";
    SpringlineWheel *wheel = [[SpringlineWheel alloc] initWithFrame:NSOffsetRect(button.bounds, 1, button.flipped ? -1 : 1)];
    wheel.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    // As a toolbar shows its symbols.
    wheel.points = 17;
    wheel.weight = NSFontWeightRegular;
    wheel.ink = SpringlineEither(0x262626, 0xffffff);
    wheel.pales = YES;
    [button addSubview:wheel];
    self.again = button;
    self.wheel = wheel;
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:REFRESH];
    item.view = button;
    item.label = @"Refresh";
    item.visibilityPriority = NSToolbarItemVisibilityPriorityHigh;
    return item;
}

- (void)press:(id)sender { SpringlineDo(SpringlinePressStatus); }
- (void)back:(id)sender { SpringlineDo(SpringlineBack); }
- (void)page:(NSSegmentedControl *)s { SpringlineDo(OPENS[s.selectedSegment]); }
- (void)settings:(id)sender {
    SpringlineDo(SpringlineYes(@"settings_open") ? SpringlineCloseSettings : SpringlineOpenSettings);
}
- (void)refresh:(id)sender { SpringlineDo(SpringlineRefreshHere()); }

- (NSDictionary<NSAttributedStringKey, id> *)statusLook {
    BOOL calm = SpringlineIs(@"light", @"up");
    return @{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:calm ? NSFontWeightRegular : NSFontWeightMedium],
        NSForegroundColorAttributeName: calm ? NSColor.secondaryLabelColor : NSColor.labelColor,
    };
}

// How wide the status can be until it meets the pages.
- (CGFloat)statusRoom {
    if (!self.status.window) return 0;
    CGFloat left = NSMinX([self.status convertRect:self.status.bounds toView:nil]);
    CGFloat pages = self.pages.fittingSize.width, whole = NSWidth(self.window.frame);
    if (!self.tight) return (whole - pages) / 2 - left - STATUS_AIR;
    // The settings hide the right side of the page, and there the pages move along with the status.
    return whole - SpringlineSettingsWide() - left - pages - 2 * STATUS_AIR;
}

// How old the figures are and what is wrong, in the longest words that there is room for. The shortest are only the age.
- (void)updateStatus {
    if (!self.status) return;
    NSArray<NSString *> *all = SpringlineValue(@"status");
    if (!all.count) return;
    NSDictionary *look = self.statusLook;
    CGFloat room = self.statusRoom;
    NSString *words = @"";
    for (NSString *one in all) {
        if (ceil([one sizeWithAttributes:look].width) + STATUS_MORE > room) continue;
        words = one;
        break;
    }
    self.wide.constant = MAX(room, DOT_WIDE);
    NSString *light = SpringlineText(@"light"), *note = SpringlineText(@"status_note");
    NSString *now = [NSString stringWithFormat:@"%@ %@ %@ %@", light, words, all[0], note];
    if ([self.status.identifier isEqual:now]) return;
    self.status.identifier = now;
    NSColor *colour = [light isEqual:@"up"] ? NSColor.systemGreenColor
        : [light isEqual:@"down"] ? NSColor.systemRedColor : NSColor.systemOrangeColor;
    NSImageSymbolConfiguration *dot = [[NSImageSymbolConfiguration configurationWithPointSize:7 weight:NSFontWeightRegular]
        configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[colour]]];
    self.status.image = [SpringlineSymbol(@"circle.fill", nil) imageWithSymbolConfiguration:dot];
    self.status.attributedTitle = [[NSAttributedString alloc]
        initWithString:words.length ? [@" " stringByAppendingString:words] : @"" attributes:look];
    self.status.accessibilityLabel = self.status.cell.accessibilityLabel = all[0];
    if (!note.length) note = @"Show the agents and where their numbers come from";
    self.status.toolTip = [words isEqual:all[0]] ? note : [NSString stringWithFormat:@"%@\n%@", all[0], note];
}

- (void)fit {
    if (SpringlineSettingsCover(self.window) != self.tight) [self update]; else [self updateStatus];
}

- (void)update {
    BOOL tight = SpringlineSettingsCover(self.window);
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
    for (NSInteger i = 0; i < 2; i++) if (SpringlineHolds(OPENS[i])) self.pages.selectedSegment = i;
    for (NSToolbarItem *i in self.bar.items) {
        if (![i.itemIdentifier isEqual:REFRESH]) continue;
        i.enabled = self.again.enabled = SpringlineCanRefresh(SpringlineRefreshHere());
        self.wheel.state = SpringlineText(@"wheel");
        switch (SpringlineRefreshHere()) {
            case SpringlineRefreshTokens: i.toolTip = @"Count new tokens in the agents’ files now"; break;
            case SpringlineRefreshBoth: i.toolTip = @"Ask every agent for its limits and count new tokens now"; break;
            default: i.toolTip = @"Ask every agent for its limits now";
        }
    }
}
@end
