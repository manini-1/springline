// The looks to choose from in Settings, each as a small picture of itself with today's limits in it.
#import "shared.h"

// As drawn below, and how much larger it shows.
static const NSSize PICTURE = {76, 50};
static const CGFloat LARGER = 1.75;
static const CGFloat RING = 4, NAME = 18;

// A plan's colour, how full its picture is for the limit to worry about first, whether that has little left, and how
// full it would be at an even pace. That is below nothing where nobody knows it.
typedef struct { NSColor *__unsafe_unretained colour; double fill; BOOL low; double even; } Plan;

static NSBezierPath *rounded(NSRect r, double radius) {
    return [NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius];
}

// A part of a bar, with round ends.
static void draw_part(NSRect bar, double from, double to, double high, NSColor *ink) {
    double x = NSMinX(bar) + NSWidth(bar) * from, wide = MAX(high, NSWidth(bar) * (to - from));
    [ink setFill];
    [rounded(NSMakeRect(x, NSMidY(bar) - high / 2, wide, high), high / 2) fill];
}

// Rows with bars as in app/looks/classic/headroom_bar.blood: blue up to the mark of an even pace, amber beyond it, and
// a thin line for what there is until then.
static void draw_classic(NSRect r, const Plan *plans, NSUInteger n, BOOL counts_left) {
    NSColor *blue = SpringlineEither(0x037fed, 0x3295f6), *amber = SpringlineEither(0xdc9e12, 0xd19b2c);
    [NSColor.windowBackgroundColor setFill];
    NSRectFill(r);
    for (NSUInteger i = 0; i < MIN(n, 4); i++) {
        double y = NSMaxY(r) - 13 - 9.5 * i, wide = NSWidth(r) - 27;
        [plans[i].colour setFill];
        [rounded(NSMakeRect(NSMinX(r) + 8, y, 6, 6), 1.5) fill];
        NSRect bar = NSMakeRect(NSMinX(r) + 19, y + 1.5, wide, 3);
        double fill = plans[i].fill, even = plans[i].even;
        BOOL is_short = plans[i].low || (even >= 0 && (counts_left ? fill < even : fill > even));
        draw_part(bar, 0, 1, 3, NSColor.tertiarySystemFillColor);
        draw_part(bar, 0, fill, 3, is_short ? amber : blue);
        if (even < 0) continue;
        if (is_short && !counts_left) draw_part(bar, 0, MIN(fill, even), 3, blue);
        if (!is_short && !counts_left) draw_part(bar, fill, even, 1, blue);
        [NSColor.labelColor setFill];
        NSRectFill(NSMakeRect(NSMinX(bar) + wide * even - 0.4, y, 0.8, 6));
    }
}

// Tiles on strings in the sky.
static void draw_air(NSRect r, const Plan *plans, NSUInteger n, BOOL dark) {
    NSColor *top = dark ? [NSColor colorWithSRGBRed:0.08 green:0.17 blue:0.34 alpha:1]
                        : [NSColor colorWithSRGBRed:0.61 green:0.80 blue:0.97 alpha:1];
    NSColor *low = dark ? [NSColor colorWithSRGBRed:0.21 green:0.36 blue:0.55 alpha:1]
                        : [NSColor colorWithSRGBRed:0.92 green:0.96 blue:1 alpha:1];
    [[[NSGradient alloc] initWithStartingColor:low endingColor:top] drawInRect:r angle:90];
    NSRect ground = NSMakeRect(NSMinX(r), NSMinY(r), NSWidth(r), 9);
    [NSColor.windowBackgroundColor setFill];
    NSRectFill(ground);
    double step = (NSWidth(r) - 8) / MAX(MIN(n, 4), 1);
    for (NSUInteger i = 0; i < MIN(n, 4); i++) {
        double x = NSMinX(r) + 4 + step * (i + 0.5), y = NSMaxY(ground) + plans[i].fill * 24;
        NSBezierPath *string = [NSBezierPath bezierPath];
        [string moveToPoint:NSMakePoint(x, y)];
        [string curveToPoint:NSMakePoint(x, NSMaxY(ground)) controlPoint1:NSMakePoint(x - 3, y - (y - 9) * 0.4)
               controlPoint2:NSMakePoint(x + 3, y - (y - 9) * 0.6)];
        string.lineWidth = 1;
        [plans[i].colour set];
        [string stroke];
        [rounded(NSMakeRect(x - 5, y, 10, 10), 2.5) fill];
    }
}

static double needle_turn(double fill) { return (225 - 270 * fill) * M_PI / 180; }

static void draw_gauge(NSPoint mid, double r, Plan plan, BOOL dark) {
    NSRect round = NSMakeRect(mid.x - r, mid.y - r, 2 * r, 2 * r);
    [[NSColor colorWithSRGBRed:0.62 green:0.63 blue:0.66 alpha:1] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:round] fill];
    [(dark ? [NSColor colorWithSRGBRed:0.07 green:0.07 blue:0.08 alpha:1] : NSColor.whiteColor) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(round, 1, 1)] fill];
    NSBezierPath *arc = [NSBezierPath bezierPath];
    [arc appendBezierPathWithArcWithCenter:mid radius:r * 0.68 startAngle:225 endAngle:225 - 270 * plan.fill
                                 clockwise:YES];
    arc.lineWidth = r * 0.18;
    [(plan.low ? NSColor.systemOrangeColor : plan.colour) setStroke];
    if (plan.fill > 0) [arc stroke];
    NSBezierPath *needle = [NSBezierPath bezierPath];
    double turn = needle_turn(plan.fill);
    [needle moveToPoint:mid];
    [needle lineToPoint:NSMakePoint(mid.x + cos(turn) * r * 0.7, mid.y + sin(turn) * r * 0.7)];
    needle.lineWidth = MAX(1, r * 0.08);
    [(dark ? NSColor.whiteColor : NSColor.blackColor) setStroke];
    [needle stroke];
    [plan.colour setFill];
    [rounded(NSMakeRect(mid.x - r * 0.26, mid.y - r * 0.26, r * 0.52, r * 0.52), r * 0.12) fill];
}

// A large gauge for the plan to worry about first, and small ones for the others.
static void draw_instrument(NSRect r, const Plan *plans, NSUInteger n, NSUInteger first, BOOL dark) {
    NSColor *top = [NSColor colorWithSRGBRed:0.20 green:0.21 blue:0.24 alpha:1];
    NSColor *foot = [NSColor colorWithSRGBRed:0.11 green:0.12 blue:0.13 alpha:1];
    if (!dark) {
        top = [NSColor colorWithSRGBRed:0.95 green:0.95 blue:0.94 alpha:1];
        foot = [NSColor colorWithSRGBRed:0.85 green:0.85 blue:0.84 alpha:1];
    }
    [[[NSGradient alloc] initWithStartingColor:foot endingColor:top] drawInRect:r angle:90];
    if (!n) return;
    draw_gauge(NSMakePoint(NSMinX(r) + (n > 1 ? 26 : NSWidth(r) / 2), NSMidY(r)), 19, plans[first], dark);
    double y = NSMidY(r) + 14 * (MIN(n, 4) - 2) / 2.0;
    for (NSUInteger i = 0; i < MIN(n, 4); i++) {
        if (i == first) continue;
        draw_gauge(NSMakePoint(NSMaxX(r) - 17, y), 6, plans[i], dark);
        y -= 14;
    }
}

// A pile of pebbles.
static void draw_companion(NSRect r, const Plan *plans, NSUInteger n, BOOL dark) {
    [(dark ? [NSColor colorWithSRGBRed:0.13 green:0.11 blue:0.11 alpha:1]
           : [NSColor colorWithSRGBRed:1 green:0.97 blue:0.94 alpha:1]) setFill];
    NSRectFill(r);
    n = MIN(n, 4);
    for (NSUInteger i = 0; i < n; i++) {
        BOOL alone = n % 2 && i + 1 == n;
        double x = alone ? NSMidX(r) : NSMidX(r) + (i % 2 ? 12 : -11);
        double y = NSMidY(r) + (n > 2 ? (i / 2 ? -11 : 11) : 0) + (alone ? 0 : i % 2 ? 1 : -1);
        double side = 11 + 14 * sqrt(plans[i].fill);
        [[plans[i].colour blendedColorWithFraction:0.25 ofColor:NSColor.whiteColor] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x - side / 2 - 1, y - side / 2, side + 2, side)] fill];
    }
}

// A radio button only takes a click on its circle and its title, where they would be if AppKit drew them. Here
// the picture is the button, so all of it counts.
@interface SpringlineLookCell : NSButtonCell
@end
@implementation SpringlineLookCell
- (NSCellHitResult)hitTestForEvent:(NSEvent *)event inRect:(NSRect)frame ofView:(NSView *)view {
    return NSCellHitContentArea | NSCellHitTrackableArea;
}
@end

@implementation SpringlineLookTile {
    NSString *_name;
}

- (instancetype)initWithName:(NSString *)name {
    if ((self = [super initWithFrame:NSZeroRect])) {
        _name = name;
        self.title = name.capitalizedString;
        [self setButtonType:NSButtonTypeRadio];
        self.bordered = NO;
        self.focusRingType = NSFocusRingTypeExterior;
        self.accessibilityLabel = self.title;
    }
    return self;
}
+ (Class)cellClass { return SpringlineLookCell.class; }
// Also the click that brings the settings to the front.
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (NSString *)name { return _name; }
- (NSSize)intrinsicContentSize {
    return NSMakeSize(PICTURE.width * LARGER + 2 * RING, PICTURE.height * LARGER + 2 * RING + NAME);
}
- (NSRect)picture {
    NSRect b = self.bounds;
    double wide = PICTURE.width * LARGER, high = PICTURE.height * LARGER;
    return NSMakeRect(NSMidX(b) - wide / 2, NSHeight(b) - RING - high, wide, high);
}
- (NSRect)focusRingMaskBounds { return NSInsetRect(self.picture, -RING, -RING); }
- (void)drawFocusRingMask { [rounded(self.focusRingMaskBounds, 13) fill]; }
- (BOOL)isFlipped { return NO; }

- (void)drawRect:(NSRect)dirty {
    // Rows as in `Chrome.glimpse`: red, green, blue, what is left, and how much time has passed.
    NSArray<NSArray<NSNumber *> *> *told = SpringlineValue(@"glimpse");
    NSUInteger n = MIN(told.count, 4);
    // `plans` doesn't hold on to its colours, so this has to live as long as they are used.
    NS_VALID_UNTIL_END_OF_SCOPE NSMutableArray<NSColor *> *colours = [NSMutableArray new];
    Plan plans[4];
    // The same choice as in `State.counts_left`, for the look of this picture.
    BOOL counts_left = SpringlineHolds(SpringlineLeftAmounts)
        || (SpringlineHolds(SpringlineAutoAmounts) && ![_name isEqual:@"classic"]);
    NSUInteger first = 0;
    double least = 2;
    for (NSUInteger i = 0; i < n; i++) {
        [colours addObject:SpringlineLinearColour(told[i])];
        double left = told[i][3].doubleValue, even = told[i][4].doubleValue;
        plans[i] = (Plan){colours[i], left < 0 ? 0 : counts_left ? left : 1 - left, left >= 0 && left < 0.2,
                          even < 0 ? even : counts_left ? 1 - even : even};
        if (left >= 0 && left < least) { least = left; first = i; }
    }
    BOOL on = self.state == NSControlStateValueOn;
    BOOL dark = [[self.effectiveAppearance bestMatchFromAppearancesWithNames:
        @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
    NSRect r = self.picture;
    [NSGraphicsContext saveGraphicsState];
    [rounded(r, 9) addClip];
    // As one picture, or the clip leaves hairlines where two shapes meet.
    CGContextRef into = NSGraphicsContext.currentContext.CGContext;
    CGContextBeginTransparencyLayer(into, NULL);
    NSAffineTransform *larger = [NSAffineTransform transform];
    [larger translateXBy:NSMinX(r) yBy:NSMinY(r)];
    [larger scaleBy:LARGER];
    [larger concat];
    r = (NSRect){NSZeroPoint, PICTURE};
    if ([_name isEqual:@"air"]) draw_air(r, plans, n, dark);
    else if ([_name isEqual:@"instrument"]) draw_instrument(r, plans, n, first, dark);
    else if ([_name isEqual:@"companion"]) draw_companion(r, plans, n, dark);
    else draw_classic(r, plans, n, counts_left);
    if (self.cell.highlighted) {
        [[NSColor.blackColor colorWithAlphaComponent:dark ? 0.35 : 0.18] setFill];
        NSRectFillUsingOperation(r, NSCompositingOperationSourceOver);
    }
    CGContextEndTransparencyLayer(into);
    [NSGraphicsContext restoreGraphicsState];
    r = self.picture;
    NSBezierPath *edge = rounded(on ? NSInsetRect(r, -2.5, -2.5) : NSInsetRect(r, -0.25, -0.25), on ? 11.5 : 9);
    edge.lineWidth = on ? 3 : 0.5;
    [(on ? NSColor.controlAccentColor : NSColor.separatorColor) setStroke];
    [edge stroke];
    NSDictionary *face = @{
        NSFontAttributeName: [NSFont systemFontOfSize:11 weight:on ? NSFontWeightSemibold : NSFontWeightRegular],
        NSForegroundColorAttributeName: on ? NSColor.labelColor : NSColor.secondaryLabelColor
    };
    NSSize size = [self.title sizeWithAttributes:face];
    [self.title drawAtPoint:NSMakePoint(NSMidX(r) - size.width / 2, 0) withAttributes:face];
}
@end
