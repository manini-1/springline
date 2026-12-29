// The panel's way in and out: it grows out of the menu bar item, whose icon flies to its place in the
// panel, and closing takes both back. A click halfway turns them round where they are.
//
// Three windows take part. Blood's own has the words, and the glass behind them. Ours above it has the
// flying icon, and ours below it the shadow, because both reach out of the panel. Clicks go through ours.
// Springs move everything, one step for each picture of the display, and nothing runs once they rest.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

static const double PANEL_RADIUS = 20;
// What the panel grows out of: a drop below the icon.
static const NSSize DROP = {30, 20};
static const double DROP_RADIUS = 10;
// The air around an app's icon: only this much of its picture is what the eye sees.
static const double ICON_FILLED = 0.8;
// How large the flying icon's picture is. It is drawn once and never changed in itself.
static const double ICON_PIXELS = 256;

typedef struct { double at, speed, goal; } Spring;

static Spring resting(double at) { return (Spring){at, 0, at}; }

// `response` is about how many seconds it takes. With a `damping` of 1 it stops without swinging over.
static void step(Spring *s, double response, double damping, double seconds) {
    double w = 2 * M_PI / response, part = seconds / 8;
    for (int i = 0; i < 8; i++) {
        s->speed += (w * w * (s->goal - s->at) - 2 * damping * w * s->speed) * part;
        s->at += s->speed * part;
    }
}

static BOOL rests(Spring s, double near) { return fabs(s.at - s.goal) < near && fabs(s.speed) < near * 20; }
static double mix(double a, double b, double part) { return a + (b - a) * part; }
// How far `x` is on its way between the two, from 0 to 1.
static double way(double x, double from, double to) { return MAX(0, MIN(1, (x - from) / (to - from))); }

static BOOL is_still(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

// A sky over its ground, for a look that has them in place of glass. Blood draws the same over it, a moment
// later.
@interface SpringlineSky : NSView
@property (nonatomic) NSArray *colours; // the top, the horizon and the ground
@property (nonatomic) double horizon;   // how far down it is, as a part of the height
@end

@implementation SpringlineSky {
    CAGradientLayer *_air;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.wantsLayer = YES;
        _air = [CAGradientLayer layer];
        _air.startPoint = CGPointMake(0.5, 1);
        _air.endPoint = CGPointMake(0.5, 0);
        [self.layer addSublayer:_air];
    }
    return self;
}
- (void)setColours:(NSArray *)colours {
    _colours = colours;
    _air.colors = [colours subarrayWithRange:NSMakeRange(0, 2)];
    self.layer.backgroundColor = (__bridge CGColorRef)colours[2];
}
- (void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    double high = size.height * _horizon;
    _air.frame = NSMakeRect(0, size.height - high, size.width, high);
}
@end

@interface SpringlineStage : NSObject
+ (SpringlineStage *)shared;
// Where the panel and the icon in it come to rest, on the screen. Without an icon `hero` is empty.
@property (nonatomic) NSRect panel, hero;
// The sky behind the panel, or nil for glass.
@property (nonatomic) SpringlineSky *sky;
@end

@implementation SpringlineStage {
    NSWindow *_above, *_below;
    CALayer *_icon, *_shadow;
    CAShapeLayer *_shadowCut;
    // Blood's window with its glass and the shape that is cut out of it. It comes a moment after ours.
    __weak NSWindow *_words;
    NSView *_glass;
    CALayer *_cut;
    // The panel's width and height, as parts of the whole, and the icon's middle and side.
    Spring _width, _height, _x, _y, _side;
    NSRect _item; // the icon's place in the menu bar
    CADisplayLink *_link;
    CFTimeInterval _last, _openedAt, _drawnAt;
    // On the way in rather than out. Blood's window is cut to shape. Its words are drawn.
    // The panel has the icon and draws it itself.
    BOOL _opens, _isCut, _isDrawn, _landed;
}

+ (SpringlineStage *)shared {
    static SpringlineStage *stage;
    if (!stage) stage = [SpringlineStage new];
    return stage;
}

#pragma mark In and out

- (void)open {
    NSImage *picture;
    _item = SpringlineItemIcon(&picture);
    BOOL turns = _above != nil;
    if (!turns) [self raise];
    NSRect square = NSMakeRect(0, 0, ICON_PIXELS, ICON_PIXELS);
    _icon.contents = (__bridge id)[picture CGImageForProposedRect:&square context:nil hints:nil];
    _icon.hidden = NSIsEmptyRect(_hero);
    _opens = YES;
    _openedAt = CACurrentMediaTime();
    _landed = NO;
    _words.ignoresMouseEvents = NO;
    [self aim];
    [self place];
    if (!turns) {
        [_below orderFrontRegardless];
        [_above orderFrontRegardless];
    }
    SpringlineItemIsAway(!is_still() && !NSIsEmptyRect(_hero));
    [self run];
}

- (void)close {
    if (!_above || !_opens) return;
    _opens = NO;
    _words.ignoresMouseEvents = YES;
    if (_landed) {
        // The panel may have moved it since.
        _x = resting(NSMidX(_hero));
        _y = resting(NSMidY(_hero));
        _side = resting(NSWidth(_hero));
        _icon.hidden = NSIsEmptyRect(_hero);
        _landed = NO;
        [self place];
    }
    [self aim];
    [self run];
}

- (void)aim {
    NSRect goal = _opens ? _hero : _item;
    _width.goal = _height.goal = _opens ? 1 : 0;
    // Without motion the panel only fades, with everything in its place.
    if (is_still() && !_opens) return;
    _x.goal = NSMidX(goal);
    _y.goal = NSMidY(goal);
    _side.goal = NSWidth(goal);
    if (is_still()) {
        _x = resting(_x.goal);
        _y = resting(_y.goal);
        _side = resting(_side.goal);
    }
}

// The panel draws the icon from now on. Both do for a moment, in the same place, so that it never blinks.
- (void)land {
    if (_landed) return;
    _landed = YES;
    SpringlineHappened(SPRINGLINE_LANDED);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (self->_landed) self->_icon.hidden = YES;
    });
}

- (void)leave {
    SpringlineItemIsAway(NO);
    // The menu bar needs a moment to have its icon back.
    NSWindow *above = _above, *below = _below;
    _above = _below = nil;
    _glass = nil;
    _cut = nil;
    _words = nil;
    [below orderOut:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [above orderOut:nil];
    });
    SpringlineHappened(SPRINGLINE_GONE);
}

#pragma mark The windows

- (void)raise {
    // With room for the shadow, and for an icon that swings over.
    NSRect all = NSUnionRect(NSInsetRect(_panel, -50, -60), NSInsetRect(_item, -20, -4));
    _above = [self sheet:all named:@"Springline icon"];
    _below = [self sheet:all named:@"Springline shadow"];
    _shadow = [CALayer layer];
    _shadow.frame = _below.contentView.bounds;
    _shadow.shadowColor = NSColor.blackColor.CGColor;
    _shadow.shadowRadius = 22;
    _shadow.shadowOffset = CGSizeMake(0, -10);
    _shadowCut = [CAShapeLayer layer];
    _shadowCut.frame = _shadow.bounds;
    _shadowCut.fillRule = kCAFillRuleEvenOdd;
    _shadow.mask = _shadowCut;
    [_below.contentView.layer addSublayer:_shadow];
    _icon = [CALayer layer];
    _icon.contentsGravity = kCAGravityResizeAspect;
    _icon.minificationFilter = kCAFilterTrilinear;
    // Core Animation would fade it in and out by itself, right in the middle of its flight.
    _icon.actions = @{@"hidden": NSNull.null, @"contents": NSNull.null};
    [_above.contentView.layer addSublayer:_icon];
    _width = _height = resting(0);
    _x = resting(NSMidX(_item));
    _y = resting(NSMidY(_item));
    _side = resting(NSWidth(_item));
    _isCut = _isDrawn = NO;
}

- (NSWindow *)sheet:(NSRect)frame named:(NSString *)name {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered defer:NO];
    w.releasedWhenClosed = NO;
    w.opaque = NO;
    w.backgroundColor = NSColor.clearColor;
    w.hasShadow = NO;
    w.ignoresMouseEvents = YES;
    w.level = NSPopUpMenuWindowLevel;
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                           NSWindowCollectionBehaviorFullScreenAuxiliary;
    w.title = name;
    w.contentView.wantsLayer = YES;
    return w;
}

// Blood's window, right before it comes up for the first time.
- (void)takeWords:(NSWindow *)w {
    _words = w;
    w.opaque = NO;
    w.backgroundColor = NSColor.clearColor;
    w.hasShadow = NO;
    w.ignoresMouseEvents = NO;
    w.level = NSPopUpMenuWindowLevel;
    w.contentView.wantsLayer = YES;
    _cut = [CALayer layer];
    _cut.backgroundColor = NSColor.blackColor.CGColor;
    _cut.cornerCurve = kCACornerCurveContinuous;
    w.contentView.layer.mask = _cut;
    [self addGlass:w];
    SpringlineAddPanelWheel(w);
    // It took a moment to come, and nothing was to be seen before.
    _width = _height = (Spring){0, 0, _opens ? 1 : 0};
    [self place];
    w.alphaValue = 0;
    // The window would show as a bare rectangle until the screen has its shape.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self->_words) return;
        [CATransaction flush];
        self->_isCut = YES;
        [self->_below orderWindow:NSWindowBelow relativeTo:self->_words.windowNumber];
        [self->_above orderWindow:NSWindowAbove relativeTo:self->_words.windowNumber];
    });
}

// Glass, the older menu material, or a plain colour for Reduce Transparency. Over it goes enough of the
// window's own colour to read small text on any wallpaper: the glass's own tint lets far more through.
- (void)addGlass:(NSWindow *)w {
    NSView *content = w.contentView;
    if (_sky) {
        _glass = _sky;
        [content addSubview:_sky positioned:NSWindowBelow relativeTo:nil];
        return;
    }
    double veil = 0.8;
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency) {
        _glass = nil;
        // Not quite solid. macOS remembers a solid part for a moment after the window has shrunk, and
        // shows whatever is in memory there.
        veil = 0.999;
    } else if (@available(macOS 26.0, *)) {
        _glass = [NSGlassEffectView new];
    } else {
        NSVisualEffectView *menu = [NSVisualEffectView new];
        menu.material = NSVisualEffectMaterialPopover;
        menu.state = NSVisualEffectStateActive;
        _glass = menu;
    }
    NSView *tint = [[NSView alloc] initWithFrame:content.bounds];
    tint.wantsLayer = YES;
    [w.effectiveAppearance performAsCurrentDrawingAppearance:^{
        NSColor *own = [NSColor.windowBackgroundColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        tint.layer.backgroundColor = [own colorWithAlphaComponent:veil].CGColor;
    }];
    [content addSubview:tint positioned:NSWindowBelow relativeTo:nil];
    if (_glass) [content addSubview:_glass positioned:NSWindowBelow relativeTo:tint];
}

- (void)wordsAreDrawn {
    if (_isDrawn) return;
    _isDrawn = YES;
    _drawnAt = CACurrentMediaTime();
    [self run];
}

#pragma mark Every picture

- (void)run {
    if (_link) return;
    _last = 0;
    _link = [(_above.screen ?: NSScreen.mainScreen) displayLinkWithTarget:self selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(80, 120, 120);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)tick:(CADisplayLink *)link {
    @autoreleasepool {
        // A late picture makes one longer step, but never a jump.
        double seconds = MIN(_last ? link.targetTimestamp - _last : link.duration, 0.034);
        _last = link.targetTimestamp;
        [self moveBy:seconds];
        [self place];
        CFTimeInterval now = CACurrentMediaTime();
        // It never waits for its words for long, or it would draw for as long as the panel is open.
        BOOL shows = (_isDrawn && now - _drawnAt > 0.2) || now - _openedAt > 5;
        if (![self isAtRest] || (_opens && !shows)) return;
        [link invalidate];
        _link = nil;
        if (_opens) [self land]; else [self leave];
    }
}

- (void)moveBy:(double)seconds {
    if (is_still()) {
        // It fades in 0.24 seconds and out in half of that.
        double part = _width.at + (_opens ? seconds / 0.24 : -seconds / 0.12);
        _width.at = _height.at = MAX(0, MIN(1, part));
        _width.speed = _height.speed = 0;
    } else if (_opens) {
        // The width leads and the height follows. The icon drops with a little swing.
        step(&_width, 0.30, 0.84, seconds);
        step(&_height, 0.36, 0.86, seconds);
        step(&_x, 0.27, 0.92, seconds);
        step(&_y, 0.34, 0.74, seconds);
        step(&_side, 0.40, 0.70, seconds);
    } else {
        // Leaving is quicker and doesn't swing.
        step(&_width, 0.19, 1, seconds);
        step(&_height, 0.17, 1, seconds);
        step(&_x, 0.17, 1, seconds);
        step(&_y, 0.19, 1, seconds);
        step(&_side, 0.17, 1, seconds);
    }
}

- (BOOL)isAtRest {
    if (!rests(_width, 0.0015) || !rests(_height, 0.0015)) return NO;
    return is_still() || (rests(_x, 0.15) && rests(_y, 0.15) && rests(_side, 0.1));
}

// Puts everything where the springs say.
- (void)place {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    BOOL still = is_still();
    double wide = still ? 1 : _width.at, high = still ? 1 : _height.at;
    NSSize size = NSMakeSize(mix(DROP.width, NSWidth(_panel), wide),
                             MAX(DROP.height, mix(DROP.height, NSHeight(_panel), high)));
    double left = mix(NSMidX(_item) - DROP.width / 2, NSMinX(_panel), wide);
    NSRect now = NSMakeRect(left, NSMaxY(_panel) - size.height, size.width, size.height);
    double radius = MIN(mix(DROP_RADIUS, PANEL_RADIUS, way(high, 0, 0.6)), size.height / 2);
    double seen = !_isCut ? 0 : still ? _width.at : way(high, 0, 0.14);
    [self placeShadow:now radius:radius opacity:0.28 * seen * mix(0.4, 1, MIN(1, high))];
    [self placeIcon:still ? _width.at : 1];
    [self placeWords:now radius:radius opacity:seen];
    [CATransaction commit];
}

- (void)placeShadow:(NSRect)panel radius:(double)radius opacity:(double)opacity {
    NSRect at = NSOffsetRect(panel, -NSMinX(_below.frame), -NSMinY(_below.frame));
    CGPathRef shape = CGPathCreateWithRoundedRect(at, radius, radius, NULL);
    _shadow.shadowPath = shape;
    _shadow.shadowOpacity = (float)opacity;
    // None behind the glass, which would turn dark. While the panel moves the hole is smaller than it, so
    // that no gap shows if one of the windows is a picture behind.
    CGMutablePathRef around = CGPathCreateMutable();
    CGPathAddRect(around, NULL, _shadow.bounds);
    if (is_still()) CGPathAddPath(around, NULL, shape);
    else if (NSWidth(at) > 80 && NSHeight(at) > 80) CGPathAddRect(around, NULL, NSInsetRect(at, 30, 30));
    CGPathRelease(shape);
    _shadowCut.path = around;
    CGPathRelease(around);
}

- (void)placeIcon:(double)opacity {
    double side = _side.at / ICON_FILLED;
    NSPoint origin = _above.frame.origin;
    _icon.frame = NSMakeRect(_x.at - origin.x - side / 2, _y.at - origin.y - side / 2, side, side);
    _icon.opacity = (float)opacity;
}

// The words grow with the panel as one picture, so that nothing in it is ever cut off.
- (void)placeWords:(NSRect)panel radius:(double)radius opacity:(double)seen {
    if (!_words) return;
    NSRect at = NSOffsetRect(panel, -NSMinX(_words.frame), -NSMinY(_words.frame));
    _cut.frame = at;
    _cut.cornerRadius = radius;
    _glass.frame = at;
    if (@available(macOS 26.0, *))
        if ([_glass isKindOfClass:NSGlassEffectView.class]) ((NSGlassEffectView *)_glass).cornerRadius = radius;
    NSView *drawing = SpringlineDrawing(_words);
    CALayer *layer = drawing.layer;
    double kx = NSWidth(at) / NSWidth(_panel), ky = NSHeight(at) / NSHeight(_panel);
    // A layer turns and scales around its anchor, which Blood's view may have anywhere.
    CGPoint pin = CGPointMake(layer.anchorPoint.x * NSWidth(layer.bounds),
                              layer.anchorPoint.y * NSHeight(layer.bounds));
    layer.affineTransform = CGAffineTransformMake(kx, 0, 0, ky, NSMinX(at) - pin.x * (1 - kx),
                                                  NSMinY(at) - pin.y * (1 - ky));
    double words = _isDrawn ? way(CACurrentMediaTime() - _drawnAt, 0, 0.05) : 0;
    if (!_opens && !is_still()) words = MIN(words, way(_height.at, 0.3, 0.85));
    // At nothing at all Blood would take its view for hidden and stop drawing.
    drawing.alphaValue = MAX(0.01, words);
    if (_isCut) _words.alphaValue = seen;
}
@end

void SpringlineTakePanel(NSWindow *w) { [SpringlineStage.shared takeWords:w]; }

// `parts` has a top, a horizon and a ground, each as linear red, green and blue, and then how many points
// down the horizon is.
static SpringlineSky *sky_from(const float *parts, double height) {
    CGColorSpaceRef linear = CGColorSpaceCreateWithName(kCGColorSpaceLinearSRGB);
    NSMutableArray *colours = [NSMutableArray new];
    for (int i = 0; i < 9; i += 3) {
        CGFloat rgb[] = {parts[i], parts[i + 1], parts[i + 2], 1};
        CGColorRef colour = CGColorCreate(linear, rgb);
        // Blended between in the usual way, as Blood does it.
        // Not quite opaque: macOS skips the shadow behind what is, and shows a hole in it for a moment when
        // the panel shrinks.
        NSColor *usual = [[NSColor colorWithCGColor:colour] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        [colours addObject:(id)[usual colorWithAlphaComponent:0.99].CGColor];
        CGColorRelease(colour);
    }
    CGColorSpaceRelease(linear);
    SpringlineSky *sky = [SpringlineSky new];
    sky.colours = colours;
    sky.horizon = parts[9] / height;
    return sky;
}

static NSRect hero_in(NSRect panel, float left, float top, float side) {
    return NSMakeRect(NSMinX(panel) + left, NSMaxY(panel) - top - side, side, side);
}

void springline_open_panel(const float *at, uint64_t len) {
    if (!NSThread.isMainThread || !NSApp || len < 7) return;
    @autoreleasepool {
        SpringlineStage *stage = SpringlineStage.shared;
        stage.panel = NSMakeRect(at[0], at[1], at[2], at[3]);
        stage.hero = hero_in(stage.panel, at[4], at[5], at[6]);
        stage.sky = len < 17 ? nil : sky_from(at + 7, at[3]);
        [stage open];
    }
}

void springline_panel_is_drawn(void) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        SpringlineLightItem(YES);
        [SpringlineStage.shared wordsAreDrawn];
    }
}

void springline_close_panel(float left, float top, float side) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        SpringlineStage *stage = SpringlineStage.shared;
        stage.hero = hero_in(stage.panel, left, top, side);
        SpringlineLightItem(NO);
        [stage close];
    }
}
