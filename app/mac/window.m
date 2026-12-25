// Dresses the windows that Blood opens. Blood draws the whole main window in one view, with a hole
// where the sidebar is. Behind that goes a real split view, which brings the system's sidebar and
// tells the toolbar where the title starts.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static const CGFloat SIDE_WIDTH = 200;

static __weak NSWindow *g_window;
static BOOL g_veiled;
static NSSplitViewController *g_split;
static HeadroomSidebar *g_sidebar;
static HeadroomToolbar *g_toolbar;

// Something the system changed that Blood should draw again for.
@interface HeadroomWatcher : NSObject
@end
@implementation HeadroomWatcher
- (void)changed:(NSNotification *)note { headroom_wake(); }
@end

static HeadroomWatcher *g_watcher;

static void watch(NSNotificationCenter *center, NSNotificationName name, id object) {
    if (!g_watcher) g_watcher = [HeadroomWatcher new];
    [center addObserver:g_watcher selector:@selector(changed:) name:name object:object];
}

BOOL HeadroomSidebarIsHidden(void) { return g_split.splitViewItems.firstObject.collapsed; }

void HeadroomToggleSidebar(void) {
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) {
        g_split.splitViewItems.firstObject.collapsed = !HeadroomSidebarIsHidden();
    } else {
        [g_split toggleSidebar:nil];
    }
}

static void add_split(NSWindow *w, NSView *drawing) {
    g_sidebar = [HeadroomSidebar new];
    NSSplitViewItem *side = [NSSplitViewItem sidebarWithViewController:g_sidebar];
    side.minimumThickness = side.maximumThickness = SIDE_WIDTH;
    side.allowsFullHeightLayout = YES;
    NSViewController *page = [NSViewController new];
    page.view = [NSView new];
    g_split = [NSSplitViewController new];
    [g_split addSplitViewItem:side];
    [g_split addSplitViewItem:[NSSplitViewItem splitViewItemWithViewController:page]];
    g_split.view.frame = w.contentView.bounds;
    g_split.view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_split.splitView.autosaveName = @"Headroom Sidebar";
    [w.contentView addSubview:g_split.view positioned:NSWindowBelow relativeTo:drawing];
    // Clicks on the sidebar belong to the list behind Blood's view.
    HeadroomPassClicks(drawing, ^BOOL(NSView *view, NSPoint point) {
        if (view.window != g_window || HeadroomSidebarIsHidden()) return NO;
        NSPoint at = [view.superview convertPoint:point toView:g_split.view];
        return at.x < NSMaxX([g_sidebar.view convertRect:g_sidebar.view.bounds toView:g_split.view]);
    });
}

static void watch_window(NSWindow *w) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    watch(center, NSSplitViewDidResizeSubviewsNotification, g_split.splitView);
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
        NSMenu *m = HeadroomMenus.shared.context;
        if (!m.numberOfItems) return e;
        NSView *drawing = HeadroomDrawing(g_window);
        if (drawing) [NSMenu popUpContextMenu:m withEvent:e forView:drawing];
        return nil;
    }];
}

// Blood makes a new panel each time it opens. Only the view it draws in is of use.
static void take_panel(NSWindow *w) {
    NSView *drawing = HeadroomDrawing(w);
    if (!drawing) return;
    for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
    HeadroomTakePanel(w);
}

static void update_window(void) {
    NSWindow *w = g_window;
    if (!w || !HeadroomIsTold()) return;
    if (!HeadroomIs(@"title", w.title)) w.title = HeadroomText(@"title");
    if (!HeadroomIs(@"subtitle", w.subtitle)) w.subtitle = HeadroomText(@"subtitle");
    [g_toolbar update];
    [g_sidebar update];
}

// What the app needs once, whichever window is open.
void HeadroomStartOnce(void) {
    static BOOL started;
    if (started) return;
    started = YES;
    watch_system();
    add_context_menu();
    watch_clicks();
    HeadroomHearNotes();
    HeadroomBeforePanel(^(NSWindow *panel) { take_panel(panel); });
}

uint32_t headroom_dress(void) {
    if (!NSThread.isMainThread || !NSApp) return 0;
    @autoreleasepool {
        HeadroomStartOnce();
        if (g_window) return 1;
        NSWindow *w = nil;
        for (NSWindow *x in NSApp.windows) if (![x isKindOfClass:NSPanel.class] && [x.title isEqual:@"Headroom"]) w = x;
        NSView *drawing = w ? HeadroomDrawing(w) : nil;
        if (!w || !drawing) return 0;
        g_window = w;
        if (g_veiled) w.alphaValue = 0;
        for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
        add_split(w, drawing);
        watch_window(w);
        g_toolbar = [HeadroomToolbar new];
        [g_toolbar addTo:w split:g_split.splitView];
        w.titleVisibility = NSWindowTitleVisible;
        w.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
        w.tabbingMode = NSWindowTabbingModeDisallowed;
        // With less, the sidebar would leave a page too narrow for its columns.
        w.contentMinSize = NSMakeSize(SIDE_WIDTH + 520, 400);
        // Its place is remembered below, and the app opens this window itself.
        w.restorable = NO;
        if (![w setFrameUsingName:@"Headroom Main"]) [w center];
        // An older Headroom let it be narrower.
        NSSize had = [w contentRectForFrameRect:w.frame].size;
        [w setContentSize:NSMakeSize(MAX(had.width, w.contentMinSize.width), MAX(had.height, w.contentMinSize.height))];
        [w setFrameAutosaveName:@"Headroom Main"];
        update_window();
        return 1;
    }
}

void headroom_undress(void) {
    @autoreleasepool {
        // The next window takes the name over, and with it the place.
        [g_window setFrameAutosaveName:@""];
        g_window.toolbar = nil;
        [g_split.view removeFromSuperview];
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        if (g_split) [center removeObserver:g_watcher name:nil object:g_split.splitView];
        if (g_window) [center removeObserver:g_watcher name:nil object:g_window];
        g_window = nil;
        g_split = nil;
        g_sidebar = nil;
        g_toolbar = nil;
    }
}

// "Appearance" is also for what Blood doesn't draw: the settings window, the menus and the small pictures in them.
static void take_appearance(void) {
    NSAppearanceName name = HeadroomIs(@"appearance", @"dark") ? NSAppearanceNameDarkAqua
        : HeadroomIs(@"appearance", @"light") ? NSAppearanceNameAqua : nil;
    if (NSApp.appearance.name == name || [NSApp.appearance.name isEqual:name]) return;
    NSApp.appearance = name ? [NSAppearance appearanceNamed:name] : nil;
}

void headroom_show(const uint8_t *json, uint64_t len) {
    @autoreleasepool {
        if (!HeadroomTake(json, len)) return;
        take_appearance();
        update_window();
        HeadroomUpdateSettings();
    }
}

// Blood's loop has no autorelease pool, so whatever its calls leave over would stay for good: a closed window
// with all its pictures, for one. This keeps one pool open from turn to turn.
void *objc_autoreleasePoolPush(void);
void objc_autoreleasePoolPop(void *pool);

void headroom_sweep(void) {
    static void *pool;
    if (!NSThread.isMainThread) return;
    if (pool) objc_autoreleasePoolPop(pool);
    pool = objc_autoreleasePoolPush();
}

void headroom_settle(void) {
    static NSTimer *still;
    if (!NSThread.isMainThread || !g_window) return;
    @autoreleasepool {
        if (!still) {
            still = [NSTimer timerWithTimeInterval:DBL_MAX repeats:YES block:^(NSTimer *t) {
                HeadroomDropSpares(g_window);
            }];
            [NSRunLoop.mainRunLoop addTimer:still forMode:NSRunLoopCommonModes];
        }
        still.fireDate = [NSDate dateWithTimeIntervalSinceNow:1];
    }
}

void headroom_veil(uint32_t on) {
    static int turn;
    int mine = ++turn;
    g_veiled = on;
    if (on) { g_window.alphaValue = 0; return; }
    // The new picture is drawn, but it takes a few refreshes of the display until it is also what shows.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (mine == turn) g_window.alphaValue = 1;
    });
}

// Mid-animation the sidebar slides out to the left, and the page follows its right edge.
static float side_width(void) {
    NSSplitView *s = g_split.splitView;
    if (s.arrangedSubviews.count < 2) return (float)SIDE_WIDTH;
    NSView *side = s.arrangedSubviews[0];
    if (HeadroomSidebarIsHidden() && side.hidden) return 0;
    return (float)MAX(0, MIN(SIDE_WIDTH, NSMaxX([side convertRect:side.bounds toView:s])));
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

uint32_t headroom_wishes(float *side, uint32_t *accent) {
    @autoreleasepool {
        NSAppearance *now = NSApp ? NSApp.effectiveAppearance : NSAppearance.currentDrawingAppearance;
        NSArray<NSAppearanceName> *both = @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua];
        NSWorkspace *ws = NSWorkspace.sharedWorkspace;
        BOOL dark = [[now bestMatchFromAppearancesWithNames:both] isEqualToString:NSAppearanceNameDarkAqua];
        uint32_t w = dark ? HEADROOM_DARK : 0;
        if (ws.accessibilityDisplayShouldIncreaseContrast) w |= HEADROOM_CONTRAST;
        if (ws.accessibilityDisplayShouldReduceTransparency) w |= HEADROOM_SOLID;
        if (ws.accessibilityDisplayShouldReduceMotion) w |= HEADROOM_STILL;
        if (g_window.isKeyWindow || g_window.isMainWindow) w |= HEADROOM_ACTIVE;
        notice_keys();
        if (g_keys) w |= HEADROOM_KEYS;
        if (g_window && !(g_window.occlusionState & NSWindowOcclusionStateVisible)) w |= HEADROOM_COVERED;
        *side = side_width();
        *accent = accent_in(now);
        return w;
    }
}
