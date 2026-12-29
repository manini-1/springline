// The arrow on the Refresh buttons. Core Animation turns it, so nothing of Blood's is drawn again meanwhile.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>

// Where the middle of its circle is in the symbol's picture, from the left and from below, as parts of the whole.
static const CGPoint MIDDLE = {0.497, 0.444};
static const double ROUND = 0.9; // seconds for one time round
// For the last part of a round, at least this much of it. It begins as fast as the arrow turned: the curve rises
// half as steeply again as a straight line, so it takes that much longer.
static const double LEAST = 0.3, SLOPE = 1.5;
static const double SIGN = 1.4; // seconds that a tick or a warning shows at least

static BOOL is_still(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

@implementation SpringlineWheel {
    CALayer *_arrow, *_sign;
    // Where the arrow was when it began to turn, in rounds, and when that was. 0 while it doesn't.
    double _from;
    CFTimeInterval _since;
    BOOL _ends;       // on its last round
    BOOL _signs;      // a tick or a warning shows
    CFTimeInterval _signedAt;
    int _turn;        // names the last thing that was begun, for what comes back late
}

- (NSImage *)picture:(NSString *)name colour:(NSColor *)colour {
    // The layer draws the picture later, when the appearance may be the Mac's and not this view's: so not a colour
    // that goes by it.
    colour = [NSColor colorWithCGColor:colour.CGColor];
    NSImageSymbolConfiguration *how = [NSImageSymbolConfiguration configurationWithPointSize:_points weight:_weight];
    how = [how configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[colour]]];
    return [SpringlineSymbol(name, nil) imageWithSymbolConfiguration:how];
}

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.wantsLayer = YES;
        _state = @"rests";
        _points = 14;
        _weight = NSFontWeightRegular;
        _ink = NSColor.labelColor;
        _arrow = [CALayer layer];
        _sign = [CALayer layer];
        _arrow.anchorPoint = MIDDLE;
        _sign.opacity = 0;
        for (CALayer *l in @[_arrow, _sign]) {
            l.actions = @{@"contents": NSNull.null, @"bounds": NSNull.null, @"position": NSNull.null};
            [self.layer addSublayer:l];
        }
    }
    return self;
}

- (NSView *)hitTest:(NSPoint)point { return nil; }
- (BOOL)isAccessibilityElement { return NO; }

- (void)setInk:(NSColor *)ink {
    if ([ink isEqual:_ink]) return;
    _ink = ink;
    [self paint];
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; [self paint]; }
- (void)viewDidChangeBackingProperties { [super viewDidChangeBackingProperties]; [self paint]; }
- (void)layout { [super layout]; [self paint]; }

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center removeObserver:self];
    if (!_pales || !self.window) return;
    for (NSNotificationName name in @[NSWindowDidBecomeMainNotification, NSWindowDidResignMainNotification,
                                      NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification])
        [center addObserver:self selector:@selector(pale) name:name object:self.window];
    [self pale];
}
- (void)pale { self.alphaValue = self.window.isKeyWindow || self.window.isMainWindow ? 1 : 0.29; }

- (void)paint {
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        [self put:[self picture:@"arrow.clockwise" colour:self.ink] on:self->_arrow];
        BOOL failed = [self->_sign.name isEqual:@"failed"];
        [self put:[self picture:failed ? @"exclamationmark.triangle" : @"checkmark"
                                  colour:failed ? NSColor.systemOrangeColor : self.ink] on:self->_sign];
    }];
}

- (void)put:(NSImage *)picture on:(CALayer *)layer {
    CGFloat scale = self.window.backingScaleFactor ?: 2;
    NSSize size = picture.size, room = self.bounds.size;
    layer.contentsScale = scale;
    layer.contents = [picture layerContentsForContentsScale:scale];
    layer.bounds = CGRectMake(0, 0, size.width, size.height);
    // On whole points, as the system and Blood put it.
    CGFloat x = floor((room.width - size.width) / 2), y = floor((room.height - size.height) / 2);
    layer.position = CGPointMake(x + layer.anchorPoint.x * size.width, y + layer.anchorPoint.y * size.height);
}

- (void)setState:(NSString *)state {
    if ([state isEqual:_state]) return;
    _state = [state copy];
    if ([state isEqual:@"turns"]) [self begin]; else if (_since) [self end]; else if (!_ends) [self show];
}

#pragma mark Turning

- (void)begin {
    _turn++;
    if (_signs) [self unsign];
    // Once more on its last round, it goes on from where it is.
    double at = _ends ? self.angle : 0;
    _ends = NO;
    _from = at;
    _since = CACurrentMediaTime();
    if (is_still()) { _arrow.opacity = 0.35f; return; }
    CABasicAnimation *round = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    round.fromValue = @(-2 * M_PI * at);
    round.toValue = @(-2 * M_PI * (at + 1));
    round.duration = ROUND;
    round.repeatCount = HUGE_VALF;
    [_arrow addAnimation:round forKey:@"round"];
}

// How far round the arrow is right now, from 0 to 1.
- (double)angle {
    double turned = -[[(_arrow.presentationLayer ?: _arrow) valueForKeyPath:@"transform.rotation.z"] doubleValue] / (2 * M_PI);
    return turned - floor(turned);
}

- (void)end {
    double at = _from + (CACurrentMediaTime() - _since) / ROUND;
    at -= floor(at);
    _since = 0;
    if (is_still()) { _arrow.opacity = 1; [self show]; return; }
    _ends = YES;
    double left = 1 - at < LEAST ? 2 - at : 1 - at;
    CABasicAnimation *last = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    last.fromValue = @(-2 * M_PI * at);
    last.toValue = @(-2 * M_PI * (at + left));
    last.duration = left * ROUND * SLOPE;
    last.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.4f :0.4f * (float)SLOPE :0.7f :1];
    [_arrow addAnimation:last forKey:@"round"];
    [self after:last.duration do:^{ self->_ends = NO; [self show]; }];
}

- (void)after:(double)seconds do:(void (^)(void))what {
    int mine = ++_turn;
    __weak SpringlineWheel *me = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SpringlineWheel *there = me;
        if (there && mine == there->_turn) what();
    });
}

#pragma mark Its outcome

// The tick or the warning that the app asks for, or the arrow again.
- (void)show {
    BOOL failed = [_state isEqual:@"failed"];
    if (failed || [_state isEqual:@"done"]) {
        _signs = YES;
        _signedAt = CACurrentMediaTime();
        _sign.name = _state;
        [self paint];
        [self swap:_arrow for:_sign];
    } else if (_signs) {
        double left = SIGN - (CACurrentMediaTime() - _signedAt);
        if (left > 0) [self after:left do:^{ [self unsign]; }]; else [self unsign];
    }
}

- (void)unsign {
    _signs = NO;
    [self swap:_sign for:_arrow];
}

- (void)swap:(CALayer *)old for:(CALayer *)new {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    old.opacity = 0;
    new.opacity = 1;
    [CATransaction commit];
    if (is_still()) return;
    [self fade:old from:1 to:0 size:0.6];
    [self fade:new from:0 to:1 size:0.5];
}

- (void)fade:(CALayer *)layer from:(double)from to:(double)to size:(double)small {
    CABasicAnimation *seen = [CABasicAnimation animationWithKeyPath:@"opacity"];
    seen.fromValue = @(from);
    seen.toValue = @(to);
    seen.duration = 0.16;
    [layer addAnimation:seen forKey:@"seen"];
    CASpringAnimation *size = [CASpringAnimation animationWithKeyPath:@"transform.scale"];
    size.fromValue = @(to ? small : 1);
    size.toValue = @(to ? 1 : small);
    size.damping = 18;
    size.stiffness = 320;
    size.duration = to ? size.settlingDuration : 0.16;
    [layer addAnimation:size forKey:@"size"];
}
@end

static __weak SpringlineWheel *g_panel;

// Blood's button stands at a fixed place from the lower right corner in every look, see `app/screens/panel.blood`.
void SpringlineAddPanelWheel(NSWindow *panel) {
    NSView *drawing = SpringlineDrawing(panel);
    if (!drawing) return;
    NSSize button = {28, 28}, room = drawing.bounds.size;
    double low = drawing.isFlipped ? room.height - 12 - button.height : 12;
    SpringlineWheel *wheel = [[SpringlineWheel alloc] initWithFrame:NSMakeRect(room.width - 14 - 28 - 4 - 28, low, 28, 28)];
    wheel.autoresizingMask = NSViewMinXMargin | (drawing.isFlipped ? NSViewMinYMargin : NSViewMaxYMargin);
    [drawing addSubview:wheel];
    g_panel = wheel;
    SpringlineUpdatePanelWheel();
}

void SpringlineUpdatePanelWheel(void) {
    SpringlineWheel *wheel = g_panel;
    if (!wheel) return;
    NSArray *ink = SpringlineValue(@"panel_ink");
    if (ink.count == 3) wheel.ink = SpringlineLinearColour(ink);
    NSString *state = SpringlineText(@"panel_wheel");
    wheel.hidden = !state.length;
    wheel.state = state.length ? state : @"rests";
}

void SpringlineSayCheck(void) {
    static NSString *said = @"";
    NSString *words = SpringlineText(@"check");
    if ([words isEqual:said]) return;
    said = words;
    if (words.length) SpringlineSay(words);
}

void SpringlineSay(NSString *words) {
    if (!NSWorkspace.sharedWorkspace.voiceOverEnabled) return;
    NSAccessibilityPostNotificationWithUserInfo(NSApp, NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey: words, NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
}
