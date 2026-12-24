// The sidebar: a real source list, seen and clicked through the hole that Blood leaves for it.
#import "shared.h"

@interface HeadroomSidebar ()
@property NSTableView *table;
@property NSTextField *status;
@property NSImageView *dot;
// The selection follows the app right now, so it isn't someone's click.
@property BOOL following;
@end

// A screen's name for the app, its name for people and its symbol.
static NSArray<NSArray<NSString *> *> *pages(void) {
    return @[@[@"limits", @"Limits", @"gauge.with.dots.needle.33percent"],
             @[@"tokens", @"Tokens", @"chart.bar.xaxis"],
             @[@"sources", @"Sources", @"powerplug"]];
}

@implementation HeadroomSidebar
- (void)loadView {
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
    self.dot = [NSImageView imageViewWithImage:HeadroomSymbol(@"circle.fill", nil)];
    self.dot.accessibilityElement = NO;
    self.dot.cell.accessibilityElement = NO;
    self.dot.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:7 weight:NSFontWeightRegular];

    NSView *v = [NSView new];
    for (NSView *x in @[scroll, self.dot, self.status]) {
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
        [self.status.trailingAnchor constraintLessThanOrEqualToAnchor:v.trailingAnchor constant:-10],
        [self.status.bottomAnchor constraintEqualToAnchor:v.bottomAnchor constant:-14],
    ]];
    self.view = v;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return (NSInteger)pages().count; }

- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    NSArray<NSString *> *page = pages()[(NSUInteger)row];
    NSImageView *image = [NSImageView imageViewWithImage:HeadroomSymbol(page[2], nil)];
    image.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightRegular];
    NSTextField *label = [NSTextField labelWithString:page[1]];
    NSTableCellView *cell = [NSTableCellView new];
    for (NSView *x in @[image, label]) {
        x.translatesAutoresizingMaskIntoConstraints = NO;
        [cell addSubview:x];
    }
    cell.imageView = image;
    cell.textField = label;
    cell.accessibilityLabel = page[1];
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
    HeadroomDo([@"go " stringByAppendingString:pages()[(NSUInteger)self.table.selectedRow][0]]);
}

- (void)update {
    if (!HeadroomIsTold()) return;
    BOOL first = HeadroomYes(@"first");
    NSInteger want = -1;
    for (NSUInteger i = 0; i < pages().count && !first; i++) {
        if (HeadroomIs(@"screen", pages()[i][0])) want = (NSInteger)i;
    }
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
