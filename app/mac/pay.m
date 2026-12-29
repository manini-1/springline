// What an agent's plan costs, under its row in the settings: a line for each price, the makers' own prices to take over,
// and a way back. Nothing is decided here: what someone types goes to app/paying.blood as it is.
#import "shared.h"

static const CGFloat WIDE = SPRINGLINE_ROW - 36;

static NSFont *small(void) { return [NSFont systemFontOfSize:NSFont.smallSystemFontSize]; }

static NSDateFormatter *days(void) {
    static NSDateFormatter *f;
    if (!f) {
        f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        f.dateFormat = @"yyyy-MM-dd";
    }
    f.timeZone = NSTimeZone.localTimeZone;
    return f;
}

static NSButton *plain(NSString *title, id target, SEL action) {
    NSButton *b = [NSButton buttonWithTitle:title target:target action:action];
    b.controlSize = NSControlSizeSmall;
    b.font = small();
    return b;
}

// One price: the amount, for a month or a year, and since when, unless it is the oldest.
@interface SpringlinePriceLine : NSStackView <NSTextFieldDelegate>
@property (copy) NSString *agent, *told, *toldDay;
@property NSInteger at;
@property NSTextField *amount, *before;
@property NSPopUpButton *span;
@property NSButton *drop;
@property NSDatePicker *since;
@property NSStackView *when;
@end

@implementation SpringlinePriceLine
- (instancetype)initAt:(NSInteger)at of:(NSString *)agent {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.at = at;
    self.agent = agent;
    self.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.alignment = NSLayoutAttributeLeading;
    self.spacing = 5;
    self.amount = [NSTextField textFieldWithString:@""];
    self.amount.placeholderString = @"0.00";
    self.amount.alignment = NSTextAlignmentRight;
    self.amount.accessibilityLabel = self.amount.cell.accessibilityLabel = @"Amount in US dollars";
    self.amount.target = self;
    self.amount.action = @selector(typed:);
    // Also when they go on to something else without pressing Return.
    ((NSTextFieldCell *)self.amount.cell).sendsActionOnEndEditing = YES;
    [self.amount.widthAnchor constraintEqualToConstant:74].active = YES;
    self.span = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.span addItemsWithTitles:@[@"a month", @"a year"]];
    self.span.accessibilityLabel = self.span.cell.accessibilityLabel = @"How often you pay it";
    self.span.target = self;
    self.span.action = @selector(typed:);
    self.drop = [NSButton buttonWithImage:SpringlineSymbol(@"minus.circle", @"Remove this price") target:self action:@selector(remove:)];
    self.drop.bordered = NO;
    self.drop.contentTintColor = NSColor.secondaryLabelColor;
    self.drop.accessibilityLabel = self.drop.cell.accessibilityLabel = @"Remove this price";
    NSStackView *first = [NSStackView stackViewWithViews:@[SpringlineLabel(@"$"), self.amount, self.span, self.drop]];
    first.spacing = 6;
    [self addArrangedSubview:first];
    self.since = [NSDatePicker new];
    self.since.datePickerStyle = NSDatePickerStyleTextFieldAndStepper;
    self.since.datePickerElements = NSDatePickerElementFlagYearMonthDay;
    self.since.controlSize = NSControlSizeSmall;
    self.since.font = small();
    self.since.accessibilityLabel = self.since.cell.accessibilityLabel = @"The first day of this price";
    self.since.target = self;
    self.since.action = @selector(dated:);
    self.before = SpringlineLabel(@"since");
    self.before.font = small();
    self.before.textColor = NSColor.secondaryLabelColor;
    self.when = [NSStackView stackViewWithViews:@[self.before, self.since]];
    self.when.spacing = 6;
    self.when.edgeInsets = NSEdgeInsetsMake(0, 14, 3, 0);
    [self addArrangedSubview:self.when];
    return self;
}

- (NSString *)place { return [NSString stringWithFormat:@"%@ %ld", self.agent, (long)self.at]; }

- (void)typed:(id)sender {
    NSString *text = [self.amount.stringValue stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (text.length > 24) text = [text substringToIndex:24];
    NSString *now = [NSString stringWithFormat:@"%ld %@", (long)self.span.indexOfSelectedItem, text];
    // Leaving the field without a change is none. Without an amount yet, the month or year waits for it.
    if ([now isEqual:self.told] || (!text.length && [self.told hasSuffix:@" "])) return;
    SpringlineDoWith(SpringlinePayAmount, [NSString stringWithFormat:@"%@ %@", self.place, now]);
    // What isn't an amount goes back to what was there.
    self.told = @"";
}
- (void)dated:(NSDatePicker *)d {
    NSString *day = [days() stringFromDate:d.dateValue];
    if ([day isEqual:self.toldDay]) return;
    self.toldDay = @"";
    SpringlineDoWith(SpringlinePayFrom, [NSString stringWithFormat:@"%@ %@", self.place, day]);
}
- (void)remove:(id)sender { SpringlineDoWith(SpringlinePayDrop, self.place); }

- (void)show:(NSArray<NSString *> *)price of:(NSUInteger)count today:(NSString *)today {
    NSString *amount = price ? price[0] : @"";
    NSInteger yearly = price ? price[1].integerValue : 0;
    NSString *now = [NSString stringWithFormat:@"%ld %@", (long)yearly, amount];
    BOOL writes = self.amount.currentEditor != nil;
    if (![now isEqual:self.told]) {
        // Not under the hands of someone who types.
        if (!writes || self.told.length == 0) {
            if (![self.amount.stringValue isEqual:amount]) self.amount.stringValue = amount;
            if (price || self.told) [self.span selectItemAtIndex:yearly];
            self.told = now;
        }
    }
    NSString *day = price ? price[2] : @"";
    self.when.hidden = count < 2;
    self.since.hidden = !day.length;
    self.before.stringValue = day.length ? @"since" : @"before that";
    self.drop.hidden = !price;
    if (day.length && ![day isEqual:self.toldDay]) {
        self.since.maxDate = [days() dateFromString:today];
        self.since.dateValue = [days() dateFromString:day] ?: NSDate.date;
        self.toldDay = day;
    }
}
@end

@interface SpringlinePay ()
@property (copy) NSString *agent;
@property NSStackView *lines, *offers, *ends;
@property NSTextField *note, *source;
@property NSButton *add, *back, *page;
@property NSArray<NSString *> *offered;
@end

@implementation SpringlinePay
- (instancetype)initWithAgent:(NSString *)agent {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.agent = agent;
    self.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.alignment = NSLayoutAttributeLeading;
    self.spacing = 8;
    self.edgeInsets = NSEdgeInsetsMake(2, 2, 8, 0);
    self.lines = SpringlineColumn(@[], 6);
    self.note = SpringlineParagraph(@"", NSFont.smallSystemFontSize, WIDE);
    self.offers = SpringlineColumn(@[], 5);
    self.source = SpringlineLabel(@"");
    self.source.font = small();
    self.source.textColor = NSColor.secondaryLabelColor;
    self.page = [NSButton buttonWithImage:SpringlineSymbol(@"arrow.up.right", @"Open the page") target:self action:@selector(open:)];
    self.page.bordered = NO;
    self.page.contentTintColor = NSColor.secondaryLabelColor;
    self.page.accessibilityLabel = self.page.cell.accessibilityLabel = @"Open the page with these prices";
    self.add = plain(@"Add an Earlier Price", self, @selector(earlier:));
    self.back = plain(@"Undo", self, @selector(undoPrice:));
    self.ends = [NSStackView stackViewWithViews:@[self.add, self.back]];
    NSStackView *from = [NSStackView stackViewWithViews:@[self.source, self.page]];
    from.spacing = 4;
    NSTextField *about = SpringlineParagraph(@"In US dollars. It stays on this Mac.", NSFont.smallSystemFontSize, WIDE);
    about.textColor = NSColor.secondaryLabelColor;
    for (NSView *v in @[self.lines, self.note, self.offers, from, self.ends, about]) [self addArrangedSubview:v];
    [self setCustomSpacing:4 afterView:self.offers];
    self.accessibilityElement = YES;
    self.accessibilityRole = NSAccessibilityGroupRole;
    self.accessibilityLabel = @"What you pay";
    return self;
}

- (void)earlier:(id)sender { [self settle]; SpringlineDoWith(SpringlinePayEarlier, self.agent); }
- (void)undoPrice:(id)sender { [self settle]; SpringlineDoWith(SpringlinePayUndo, self.agent); }
- (void)open:(id)sender { SpringlineDoWith(SpringlinePayPage, self.agent); }
- (void)take:(NSButton *)b {
    SpringlineDoWith(SpringlinePayOffer, [NSString stringWithFormat:@"%@ %ld", self.agent, (long)b.tag]);
}

// Ends typing, so that what stands in a field counts before what comes next.
- (void)settle {
    NSResponder *has = self.window.firstResponder;
    if ([has isKindOfClass:NSText.class] && [(NSText *)has isDescendantOf:self]) [self.window makeFirstResponder:self.superview];
}

- (void)begin {
    SpringlinePriceLine *first = self.lines.arrangedSubviews.firstObject;
    [self.window makeFirstResponder:first.amount];
}

// Springline has no Edit menu, whose items a field would get these from.
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    NSResponder *has = self.window.firstResponder;
    BOOL writes = [has isKindOfClass:NSTextView.class] && [(NSView *)has isDescendantOf:self];
    if (!writes || (e.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask & ~NSEventModifierFlagCapsLock) != NSEventModifierFlagCommand)
        return [super performKeyEquivalent:e];
    NSTextView *text = (NSTextView *)has;
    NSString *key = e.charactersIgnoringModifiers;
    if ([key isEqual:@"c"]) [text copy:nil];
    else if ([key isEqual:@"x"]) [text cut:nil];
    else if ([key isEqual:@"v"]) [text pasteAsPlainText:nil];
    else if ([key isEqual:@"a"]) [text selectAll:nil];
    else if ([key isEqual:@"z"] && text.undoManager.canUndo) [text.undoManager undo];
    else if ([key isEqual:@"z"] && !self.back.hidden) [self undoPrice:nil];
    else return [super performKeyEquivalent:e];
    return YES;
}

- (void)show:(NSDictionary<NSString *, id> *)pay {
    NSArray<NSArray<NSString *> *> *prices = pay[@"prices"];
    // An empty line when there is no price yet.
    NSUInteger count = MAX(1, prices.count);
    while (self.lines.arrangedSubviews.count > count) [self.lines.arrangedSubviews.lastObject removeFromSuperview];
    while (self.lines.arrangedSubviews.count < count) {
        [self.lines addArrangedSubview:[[SpringlinePriceLine alloc] initAt:self.lines.arrangedSubviews.count of:self.agent]];
    }
    for (NSUInteger i = 0; i < count; i++) {
        [(SpringlinePriceLine *)self.lines.arrangedSubviews[i] show:i < prices.count ? prices[i] : nil of:prices.count today:pay[@"today"]];
    }
    NSString *note = pay[@"note"];
    if (note.length && ![note isEqual:self.note.stringValue]) SpringlineSay(note);
    self.note.stringValue = note;
    self.note.textColor = NSColor.systemOrangeColor;
    self.note.hidden = !note.length;
    NSArray<NSString *> *offers = pay[@"offers"];
    if (![offers isEqual:self.offered]) {
        self.offered = offers;
        for (NSView *v in self.offers.arrangedSubviews.copy) [v removeFromSuperview];
        for (NSUInteger i = 0; i < offers.count; i++) {
            NSButton *b = plain(offers[i], self, @selector(take:));
            b.tag = i;
            b.accessibilityHelp = b.cell.accessibilityHelp = @"Enters this price";
            [self.offers addArrangedSubview:b];
        }
    }
    self.offers.hidden = !offers.count;
    self.source.stringValue = pay[@"source"] ?: @"";
    self.source.superview.hidden = !offers.count;
    self.add.hidden = ![pay[@"can_add"] boolValue];
    self.back.hidden = ![pay[@"can_undo"] boolValue];
    self.ends.hidden = self.add.hidden && self.back.hidden;
}
@end
