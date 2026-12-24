// The sidebar: a real source list, seen and clicked through the hole that Blood leaves for it.
#import "shared.h"

@interface HeadroomSidebar ()
@property NSTableView *table;
@property NSTextField *status;
@property NSImageView *dot;
@property NSButton *settings;
// The selection follows the app right now, so it isn't someone's click.
@property BOOL following;
@end

// Blood gives every key to the page, so this list never takes the keyboard. It would only turn the chosen
// row into the accent colour until the next click on the page. The View menu has a key for each screen.
@interface HeadroomPages : NSTableView
@end

@implementation HeadroomPages
- (BOOL)acceptsFirstResponder { return NO; }
@end

// A plain NSButton at this place takes the press but doesn't send its action on release: scripts/check-window.py
// clicked it and nothing opened. So this one follows the pointer itself.
@interface HeadroomFootButton : NSButton
@end

@implementation HeadroomFootButton
- (void)mouseDown:(NSEvent *)event {
    __block BOOL inside = YES;
    [self highlight:YES];
    [self.window trackEventsMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged
                                 timeout:NSEventDurationForever mode:NSEventTrackingRunLoopMode
                                 handler:^(NSEvent *e, BOOL *stop) {
        inside = NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds);
        [self highlight:inside];
        *stop = e.type == NSEventTypeLeftMouseUp;
    }];
    [self highlight:NO];
    if (inside) [self sendAction:self.action to:self.target];
}
@end

// A screen's name, its symbol and the command that opens it.
typedef struct { NSString *name, *symbol; HeadroomCommand open; } Page;
static const Page PAGES[] = {
    {@"Limits", @"gauge.with.dots.needle.33percent", HeadroomGoLimits},
    {@"Tokens", @"chart.bar.xaxis", HeadroomGoTokens},
    {@"Sources", @"powerplug", HeadroomGoSources},
};
static const NSInteger PAGE_COUNT = sizeof PAGES / sizeof *PAGES;

@implementation HeadroomSidebar
- (void)loadView {
    self.table = [HeadroomPages new];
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
    self.dot = [NSImageView imageViewWithImage:HeadroomSymbol(@"circle.fill", nil)];
    self.dot.accessibilityElement = NO;
    self.dot.cell.accessibilityElement = NO;
    self.dot.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:7 weight:NSFontWeightRegular];

    self.status.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.status setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                          forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.settings = [HeadroomFootButton buttonWithImage:HeadroomSymbol(@"gearshape", nil) target:self action:@selector(open:)];
    self.settings.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:14
                                                                                        weight:NSFontWeightRegular];
    self.settings.contentTintColor = NSColor.secondaryLabelColor;
    self.settings.bezelStyle = NSBezelStyleAccessoryBar;
    self.settings.showsBorderOnlyWhileMouseInside = YES;
    // Like the list: the keyboard stays with the page, and Settings has a key of its own.
    self.settings.refusesFirstResponder = YES;
    self.settings.toolTip = @"Settings (⌘,)";
    self.settings.accessibilityLabel = self.settings.cell.accessibilityLabel = @"Settings";

    NSView *v = [NSView new];
    for (NSView *x in @[scroll, self.dot, self.status, self.settings]) {
        x.translatesAutoresizingMaskIntoConstraints = NO;
        [v addSubview:x];
    }
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:v.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:v.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.status.topAnchor constant:-8],
        [self.dot.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:20],
        [self.dot.centerYAnchor constraintEqualToAnchor:self.status.centerYAnchor],
        [self.status.leadingAnchor constraintEqualToAnchor:self.dot.trailingAnchor constant:7],
        [self.status.trailingAnchor constraintLessThanOrEqualToAnchor:self.settings.leadingAnchor constant:-6],
        [self.settings.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-12],
        [self.settings.centerYAnchor constraintEqualToAnchor:self.status.centerYAnchor],
        [self.settings.widthAnchor constraintEqualToConstant:28],
        [self.settings.heightAnchor constraintEqualToConstant:24],
        [self.status.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-14],
    ]];
    self.view = v;
}

- (void)open:(NSButton *)b { HeadroomDo(HeadroomSettingsWindow); }

- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return PAGE_COUNT; }

- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    Page page = PAGES[row];
    NSImageView *image = [NSImageView imageViewWithImage:HeadroomSymbol(page.symbol, nil)];
    image.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightRegular];
    NSTextField *label = [NSTextField labelWithString:page.name];
    NSTableCellView *cell = [NSTableCellView new];
    for (NSView *x in @[image, label]) {
        x.translatesAutoresizingMaskIntoConstraints = NO;
        [cell addSubview:x];
    }
    cell.imageView = image;
    cell.textField = label;
    cell.accessibilityLabel = page.name;
    [NSLayoutConstraint activateConstraints:@[
        [image.centerXAnchor constraintEqualToAnchor:cell.leadingAnchor constant:12],
        [image.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
        [label.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:29],
        [label.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
    ]];
    return cell;
}

// There is nowhere to go before the first start is done.
- (BOOL)tableView:(NSTableView *)t shouldSelectRow:(NSInteger)row { return !HeadroomYes(@"first"); }

- (void)tableViewSelectionDidChange:(NSNotification *)n {
    if (self.following || self.table.selectedRow < 0) return;
    HeadroomDo(PAGES[self.table.selectedRow].open);
}

- (void)update {
    if (!HeadroomIsTold()) return;
    BOOL first = HeadroomYes(@"first");
    NSInteger want = -1;
    for (NSInteger i = 0; i < PAGE_COUNT && !first; i++) if (HeadroomHolds(PAGES[i].open)) want = i;
    self.table.alphaValue = first ? 0.4 : 1;
    if (want != self.table.selectedRow) {
        self.following = YES;
        if (want < 0) [self.table deselectAll:nil];
        else [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)want] byExtendingSelection:NO];
        self.following = NO;
    }
    if (!HeadroomIs(@"status", self.status.stringValue)) self.status.stringValue = HeadroomText(@"status");
    self.dot.contentTintColor = HeadroomIs(@"light", @"up") ? NSColor.systemGreenColor
        : HeadroomIs(@"light", @"starting") ? NSColor.systemOrangeColor : NSColor.systemRedColor;
}
@end
