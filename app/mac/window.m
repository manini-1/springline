// Dresses the windows that Blood opens. Blood draws the whole main window in one view. The toolbar over it and the
// settings at its right side are the system's own.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static __weak NSWindow *g_window;
static BOOL g_veiled;
static SpringlineToolbar *g_toolbar;

NSWindow *SpringlineWindow(void) { return g_window; }

// Something the system changed that Blood should draw again for.
@interface SpringlineWatcher : NSObject
@end
@implementation SpringlineWatcher
- (void)changed:(NSNotification *)note { springline_wake(); }
@end

static SpringlineWatcher *g_watcher;

static void watch(NSNotificationCenter *center, NSNotificationName name, id object) {
    if (!g_watcher) g_watcher = [SpringlineWatcher new];
    [center addObserver:g_watcher selector:@selector(changed:) name:name object:object];
}

static void watch_window(NSWindow *w) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    watch(center, NSWindowDidBecomeKeyNotification, w);
    watch(center, NSWindowDidResignKeyNotification, w);
    watch(center, NSWindowDidChangeOcclusionStateNotification, w);
    watch(center, NSWindowDidEnterFullScreenNotification, w);
    watch(center, NSWindowDidExitFullScreenNotification, w);
}

static void watch_system(void) {
    watch(NSNotificationCenter.defaultCenter, NSSystemColorsDidChangeNotification, nil);
    NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
    watch(workspace, NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification, nil);
}

// Whether the last press was on the keyboard.
static BOOL g_keys;

// Blood keeps the keys to itself, so no monitor hears of them. They are still the app's current event.
static void notice_keys(void) {
    NSEventType last = NSApp.currentEvent.type;
    if (last == NSEventTypeKeyDown || last == NSEventTypeKeyUp) g_keys = YES;
}

// This hears of a click before Blood does, so a pressed row never shows the ring.
static void watch_clicks(void) {
    NSEventMask clicks = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown;
    [NSEvent addLocalMonitorForEventsMatchingMask:clicks handler:^NSEvent *(NSEvent *e) {
        g_keys = NO;
        return e;
    }];
}

static void add_context_menu(void) {
    NSEventMask clicks = NSEventMaskRightMouseDown | NSEventMaskLeftMouseDown;
    [NSEvent addLocalMonitorForEventsMatchingMask:clicks handler:^NSEvent *(NSEvent *e) {
        BOOL second = e.type == NSEventTypeRightMouseDown || (e.modifierFlags & NSEventModifierFlagControl);
        if (!second || e.window != g_window || e.locationInWindow.y > NSMaxY(g_window.contentLayoutRect)) return e;
        NSMenu *m = SpringlineMenus.shared.context;
        if (!m.numberOfItems) return e;
        NSView *drawing = SpringlineDrawing(g_window);
        // The settings have no such menu.
        if ([g_window.contentView hitTest:e.locationInWindow] != drawing) return e;
        if (drawing) [NSMenu popUpContextMenu:m withEvent:e forView:drawing];
        return nil;
    }];
}

static __weak NSWindow *g_panel;

// Blood makes a new panel each time it opens. Only the view it draws in is of use.
static void take_panel(NSWindow *w) {
    g_panel = w;
    NSView *drawing = SpringlineDrawing(w);
    if (!drawing) return;
    for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
    SpringlineTakePanel(w);
}

static void update_window(void) {
    NSWindow *w = g_window;
    if (!w || !SpringlineIsTold()) return;
    if (!SpringlineIs(@"title", w.title)) w.title = SpringlineText(@"title");
    [g_toolbar update];
    SpringlineUpdateSettings(w);
}

void SpringlineFitToolbar(void) { [g_toolbar fit]; }

// What the app needs once, whichever window is open.
void SpringlineStartOnce(void) {
    static BOOL started;
    if (started) return;
    started = YES;
    watch_system();
    add_context_menu();
    watch_clicks();
    SpringlineHearNotes();
    SpringlineBeforePanel(^(NSWindow *panel) { take_panel(panel); });
}

uint32_t springline_dress(void) {
    if (!NSThread.isMainThread || !NSApp) return 0;
    @autoreleasepool {
        SpringlineStartOnce();
        if (g_window) return 1;
        NSWindow *w = nil;
        for (NSWindow *x in NSApp.windows) if (![x isKindOfClass:NSPanel.class] && [x.title isEqual:@"Springline"]) w = x;
        NSView *drawing = w ? SpringlineDrawing(w) : nil;
        if (!w || !drawing) return 0;
        g_window = w;
        if (g_veiled) w.alphaValue = 0;
        for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
        watch_window(w);
        g_toolbar = [SpringlineToolbar new];
        [g_toolbar addTo:w];
        // Its name is for the Window menu, Mission Control and VoiceOver. On it, the tabs say the same.
        w.titleVisibility = NSWindowTitleHidden;
        w.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
        w.tabbingMode = NSWindowTabbingModeDisallowed;
        // With less, the toolbar and the columns of a page would be too narrow.
        w.contentMinSize = NSMakeSize(720, 400);
        // Its place is remembered below, and the app opens this window itself.
        w.restorable = NO;
        if (![w setFrameUsingName:@"Springline Main"]) [w center];
        // An older Springline let it be narrower.
        NSSize had = [w contentRectForFrameRect:w.frame].size;
        [w setContentSize:NSMakeSize(MAX(had.width, w.contentMinSize.width), MAX(had.height, w.contentMinSize.height))];
        [w setFrameAutosaveName:@"Springline Main"];
        update_window();
        return 1;
    }
}

void springline_undress(void) {
    @autoreleasepool {
        // The next window takes the name over, and with it the place.
        [g_window setFrameAutosaveName:@""];
        g_window.toolbar = nil;
        SpringlineDropSettings();
        if (g_window) [NSNotificationCenter.defaultCenter removeObserver:g_watcher name:nil object:g_window];
        g_window = nil;
        g_toolbar = nil;
    }
}

// "Appearance" is also for what Blood doesn't draw: the settings, the menus and the small pictures in them.
static void take_appearance(void) {
    NSAppearanceName name = SpringlineIs(@"appearance", @"dark") ? NSAppearanceNameDarkAqua
        : SpringlineIs(@"appearance", @"light") ? NSAppearanceNameAqua : nil;
    if (NSApp.appearance.name == name || [NSApp.appearance.name isEqual:name]) return;
    NSApp.appearance = name ? [NSAppearance appearanceNamed:name] : nil;
}

void springline_show(const uint8_t *json, uint64_t len) {
    @autoreleasepool {
        if (!SpringlineTake(json, len)) return;
        take_appearance();
        update_window();
        SpringlineUpdatePanelWheel();
        SpringlineSayCheck();
    }
}

// Blood's loop has no autorelease pool, so whatever its calls leave over would stay for good: a closed window
// with all its pictures, for one. This keeps one pool open from turn to turn.
void *objc_autoreleasePoolPush(void);
void objc_autoreleasePoolPop(void *pool);

void springline_sweep(void) {
    static void *pool;
    if (!NSThread.isMainThread) return;
    if (pool) objc_autoreleasePoolPop(pool);
    pool = objc_autoreleasePoolPush();
}

// Called with each picture that is drawn.
void springline_settle(void) {
    static NSTimer *still;
    static int left;
    if (!NSThread.isMainThread || !(g_window || g_panel)) return;
    @autoreleasepool {
        if (!still) {
            still = [NSTimer timerWithTimeInterval:DBL_MAX repeats:YES block:^(NSTimer *t) {
                SpringlineDropSpares(g_window);
                SpringlineDropSpares(g_panel);
                // The system hears the first call only in part: of four pictures three or all are still there.
                // The second leaves one or two, and the fourth has never left more than the one on screen.
                t.fireDate = --left > 0 ? [NSDate dateWithTimeIntervalSinceNow:0.4] : NSDate.distantFuture;
            }];
            [NSRunLoop.mainRunLoop addTimer:still forMode:NSRunLoopCommonModes];
        }
        // Where nobody can see the window nothing is drawn, so one call is enough.
        left = (g_window.occlusionState | g_panel.occlusionState) & NSWindowOcclusionStateVisible ? 4 : 1;
        // Soon, but not between two pictures of one motion.
        still.fireDate = [NSDate dateWithTimeIntervalSinceNow:0.25];
    }
}

void springline_veil(uint32_t on) {
    static int turn;
    int mine = ++turn;
    g_veiled = on;
    if (on) { g_window.alphaValue = 0; return; }
    // The new picture is drawn, but it takes a few refreshes of the display until it is also what shows.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (mine == turn) g_window.alphaValue = 1;
    });
}

void springline_to_front(void) {
    @autoreleasepool {
        if (!g_window) return;
        [NSApp activateIgnoringOtherApps:YES];
        if (g_window.miniaturized) [g_window deminiaturize:nil];
        [g_window makeKeyAndOrderFront:nil];
    }
}

static uint32_t accent_in(NSAppearance *appearance) {
    __block uint32_t rgb = 0x0088ff;
    [appearance performAsCurrentDrawingAppearance:^{
        NSColor *c = [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        if (!c) return;
        rgb = (uint32_t)lround(c.redComponent * 255) << 16 | (uint32_t)lround(c.greenComponent * 255) << 8
            | (uint32_t)lround(c.blueComponent * 255);
    }];
    return rgb;
}

uint32_t springline_habits(void) {
    @autoreleasepool {
        NSLocale *here = NSLocale.currentLocale;
        // `j` stands for the hour as this Mac writes it, which has an `a` for AM and PM.
        NSString *hour = [NSDateFormatter dateFormatFromTemplate:@"j" options:0 locale:here];
        // macOS counts from Sunday, which is 1.
        uint32_t first = (uint32_t)(NSCalendar.currentCalendar.firstWeekday + 5) % 7;
        // What stands between the thousands. Some places leave it out in a number with four digits.
        NSNumberFormatter *number = [NSNumberFormatter new];
        number.locale = here;
        number.numberStyle = NSNumberFormatterDecimalStyle;
        NSString *mark = number.usesGroupingSeparator ? number.groupingSeparator : @"";
        uint32_t sign = mark.length ? (uint32_t)[mark characterAtIndex:0] << 8 : 0;
        uint32_t late = sign && ![[number stringFromNumber:@1234] containsString:mark] ? 16 : 0;
        return first | ([hour containsString:@"a"] ? 0 : 8) | late | sign;
    }
}

uint32_t springline_wishes(float *side, uint32_t *accent) {
    @autoreleasepool {
        NSAppearance *now = NSApp ? NSApp.effectiveAppearance : NSAppearance.currentDrawingAppearance;
        NSArray<NSAppearanceName> *both = @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua];
        NSWorkspace *ws = NSWorkspace.sharedWorkspace;
        BOOL dark = [[now bestMatchFromAppearancesWithNames:both] isEqualToString:NSAppearanceNameDarkAqua];
        uint32_t w = dark ? SPRINGLINE_DARK : 0;
        if (ws.accessibilityDisplayShouldIncreaseContrast) w |= SPRINGLINE_CONTRAST;
        if (ws.accessibilityDisplayShouldReduceMotion) w |= SPRINGLINE_STILL;
        if (g_window.isKeyWindow || g_window.isMainWindow) w |= SPRINGLINE_ACTIVE;
        notice_keys();
        if (g_keys) w |= SPRINGLINE_KEYS;
        if (g_window && !(g_window.occlusionState & NSWindowOcclusionStateVisible)) w |= SPRINGLINE_COVERED;
        *side = (float)SpringlineSettingsSide();
        *accent = accent_in(now);
        return w;
    }
}
