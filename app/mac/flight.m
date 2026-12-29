// The end of the first minute: Springline's arch leaves the window and lands on the menu bar item. macOS moves it by
// itself, so neither window is drawn meanwhile.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

static const double LASTS = 0.95;
// By then it has left the page and is on its way through the toolbar.
static const double LEAVES = 0.3;
// How long the arch stays on the item before the agent's icon takes its place, and from then until the panel opens.
static const double STAYS = 0.4, WAITS = 0.45;

static NSWindow *g_sky;

static CAShapeLayer *line(CGPathRef path, double width, NSColor *ink) {
    CAShapeLayer *l = [CAShapeLayer layer];
    l.path = path;
    l.fillColor = nil;
    l.strokeColor = ink.CGColor;
    l.lineWidth = width;
    l.lineCap = kCALineCapRound;
    return l;
}

// The arch with someone under it, by the icon's own measures. In the middle of a square with this side.
static CALayer *arch(double side, BOOL dark) {
    double k = side / 724;
    CGAffineTransform place = CGAffineTransformConcat(CGAffineTransformMakeTranslation(-150, -874), CGAffineTransformMakeScale(k, -k));
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, &place, 280, 770);
    CGPathAddLineToPoint(path, &place, 280, 480);
    CGPathAddArc(path, &place, 512, 480, 232, M_PI, 0, false);
    CGPathAddLineToPoint(path, &place, 744, 770);
    CALayer *whole = [CALayer layer];
    whole.bounds = CGRectMake(0, 0, side, side);
    [whole addSublayer:line(path, 124 * k, SpringlineEither(0x5aa744, 0x7cc863))];
    CGPathRelease(path);
    CAShapeLayer *head = [CAShapeLayer layer];
    CGPathRef disc = CGPathCreateWithEllipseInRect(CGRectMake(512 - 90, 742 - 90, 180, 180), &place);
    head.path = disc;
    CGPathRelease(disc);
    head.fillColor = (dark ? [NSColor colorWithSRGBRed:0.953 green:0.961 blue:0.941 alpha:1]
                           : [NSColor colorWithSRGBRed:0.169 green:0.18 blue:0.161 alpha:1]).CGColor;
    [whole addSublayer:head];
    return whole;
}

static CAMediaTimingFunction *curve(float a, float b, float c, float d) {
    return [CAMediaTimingFunction functionWithControlPoints:a :b :c :d];
}

static void after(double seconds, dispatch_block_t work) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), work);
}

static void landed(void) {
    [g_sky orderOut:nil];
    g_sky = nil;
    after(STAYS, ^{
        SpringlineDo(SpringlineArchLanded);
        after(WAITS, ^{ SpringlineDo(SpringlineShowOnce); });
    });
}

uint32_t springline_fly(float x, float y, float side) {
    if (!NSThread.isMainThread || g_sky) return 0;
    @autoreleasepool {
        NSWindow *w = SpringlineWindow();
        NSView *drawing = w ? SpringlineDrawing(w) : nil;
        NSRect goal;
        if (!drawing || side <= 0 || !SpringlineItemPlace(&goal)) return 0;
        NSPoint corner = NSMakePoint(x, NSHeight(drawing.bounds) - y - side);
        NSRect from = [w convertRectToScreen:NSMakeRect(corner.x, corner.y, side, side)];
        // One window over all of the way. It takes no clicks, and only the arch in it needs memory.
        NSRect sky = NSInsetRect(NSUnionRect(from, goal), -side, -side);
        g_sky = [[NSWindow alloc] initWithContentRect:sky styleMask:NSWindowStyleMaskBorderless
                                              backing:NSBackingStoreBuffered defer:NO];
        g_sky.releasedWhenClosed = NO;
        g_sky.opaque = NO;
        g_sky.backgroundColor = NSColor.clearColor;
        g_sky.ignoresMouseEvents = YES;
        g_sky.level = NSPopUpMenuWindowLevel;
        g_sky.collectionBehavior = NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorIgnoresCycle;
        g_sky.contentView.wantsLayer = YES;
        BOOL dark = [[w.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
            isEqual:NSAppearanceNameDarkAqua];
        __block CALayer *flyer;
        [w.effectiveAppearance performAsCurrentDrawingAppearance:^{ flyer = arch(side, dark); }];
        for (CALayer *part in flyer.sublayers) part.contentsScale = w.backingScaleFactor;
        [g_sky.contentView.layer addSublayer:flyer];

        double x0 = NSMidX(from) - NSMinX(sky), y0 = NSMidY(from) - NSMinY(sky);
        double x1 = NSMidX(goal) - NSMinX(sky), y1 = NSMidY(goal) - NSMinY(sky), small = NSWidth(goal) / side;
        CABasicAnimation *across = [CABasicAnimation animationWithKeyPath:@"position.x"];
        across.fromValue = @(x0);
        across.toValue = @(x1);
        across.timingFunction = curve(0.72f, 0, 0.28f, 1);
        // It crouches, rises past its goal's lower edge, and settles into it.
        CAKeyframeAnimation *up = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
        up.values = @[@(y0), @(y0 - 13), @(y1 - 20), @(y1)];
        CAKeyframeAnimation *wide = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.x"];
        wide.values = @[@1, @1.12, @0.72, @(small)];
        CAKeyframeAnimation *tall = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
        tall.values = @[@1, @0.88, @0.72, @(small)];
        for (CAKeyframeAnimation *a in @[up, wide, tall]) {
            a.keyTimes = @[@0, @0.14, @0.56, @1];
            a.timingFunctions = @[curve(0, 0, 0.58f, 1), curve(0.3f, 0.1f, 0.3f, 1), curve(0.4f, 0, 0.4f, 1)];
        }
        CAAnimationGroup *all = [CAAnimationGroup animation];
        all.animations = @[across, up, wide, tall];
        all.duration = LASTS;
        all.fillMode = kCAFillModeBoth;
        all.removedOnCompletion = NO;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [CATransaction setCompletionBlock:^{ landed(); }];
        flyer.position = CGPointMake(x0, y0);
        [flyer addAnimation:all forKey:@"fly"];
        [CATransaction commit];
        [g_sky orderFrontRegardless];
        after(LEAVES, ^{ SpringlineDo(SpringlineArchLeft); });
    }
    return 1;
}
