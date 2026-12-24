// Dresses the windows that Blood opens. Blood draws the whole main window in one view, with a hole
// where the sidebar is. Behind that goes a real split view, which brings the system's sidebar and
// tells the toolbar where the title starts.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static const CGFloat SIDE_WIDTH = 200;

static __weak NSWindow *g_window;
static NSSplitViewController *g_split;
static HeadroomSidebar *g_sidebar;
static HeadroomToolbar *g_toolbar;

// Something the system changed that Blood should draw again for.
@interface HeadroomWatcher : NSObject
@end
@implementation HeadroomWatcher
- (void)changed:(NSNotification *)note { headroom_wake(); }
@end

static void watch(NSNotificationCenter *center, NSNotificationName name, id object) {
    static HeadroomWatcher *watcher;
    if (!watcher) watcher = [HeadroomWatcher new];
    [center addObserver:watcher selector:@selector(changed:) name:name object:object];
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

static void watch_all(NSWindow *w) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    watch(center, NSSplitViewDidResizeSubviewsNotification, g_split.splitView);
    watch(center, NSWindowDidBecomeKeyNotification, w);
    watch(center, NSWindowDidResignKeyNotification, w);
    watch(center, NSWindowDidEnterFullScreenNotification, w);
    watch(center, NSWindowDidExitFullScreenNotification, w);
    watch(center, NSSystemColorsDidChangeNotification, nil);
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

static void add_context_menu(NSView *drawing) {
    NSEventMask clicks = NSEventMaskRightMouseDown | NSEventMaskLeftMouseDown;
    [NSEvent addLocalMonitorForEventsMatchingMask:clicks handler:^NSEvent *(NSEvent *e) {
        BOOL second = e.type == NSEventTypeRightMouseDown || (e.modifierFlags & NSEventModifierFlagControl);
        if (!second || e.window != g_window || e.locationInWindow.y > NSMaxY(g_window.contentLayoutRect)) return e;
        NSMenu *m = HeadroomMenus.shared.context;
        if (!m.numberOfItems) return e;
        [NSMenu popUpContextMenu:m withEvent:e forView:drawing];
        return nil;
    }];
}

// What lies behind the panel: glass, the older menu material, or a plain colour for Reduce Transparency.
static NSView *panel_material(void) {
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency) {
        NSBox *plain = [NSBox new];
        plain.boxType = NSBoxCustom;
        plain.cornerRadius = 18;
        plain.fillColor = NSColor.windowBackgroundColor;
        plain.borderColor = NSColor.separatorColor;
        return plain;
    }
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *glass = [NSGlassEffectView new];
        glass.cornerRadius = 18;
        return glass;
    }
    NSVisualEffectView *menu = [NSVisualEffectView new];
    menu.material = NSVisualEffectMaterialPopover;
    menu.state = NSVisualEffectStateActive;
    menu.wantsLayer = YES;
    menu.layer.cornerRadius = 12;
    menu.layer.masksToBounds = YES;
    return menu;
}

// Enough of the window's own colour to read small text over any wallpaper. The glass's own tint lets
// far more through.
static NSView *panel_veil(NSAppearance *look) {
    NSView *veil = [NSView new];
    veil.wantsLayer = YES;
    [look performAsCurrentDrawingAppearance:^{
        NSColor *own = [NSColor.windowBackgroundColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        veil.layer.backgroundColor = [own colorWithAlphaComponent:0.8].CGColor;
    }];
    return veil;
}

static void dress_panel(NSWindow *w, NSView *drawing) {
    for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
    for (NSView *back in @[panel_material(), panel_veil(w.effectiveAppearance)]) {
        back.frame = w.contentView.bounds;
        back.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [w.contentView addSubview:back positioned:NSWindowBelow relativeTo:drawing];
    }
    w.opaque = NO;
    w.backgroundColor = NSColor.clearColor;
    w.contentView.wantsLayer = YES;
    w.contentView.layer.cornerRadius = 18;
    w.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    w.contentView.layer.masksToBounds = YES;
    // The shadow follows the round corners once Blood has drawn, which is a moment later.
    __weak NSWindow *panel = w;
    for (int i = 1; i <= 4; i++) {
        dispatch_time_t soon = dispatch_time(DISPATCH_TIME_NOW, i * 60 * (int64_t)NSEC_PER_MSEC);
        dispatch_after(soon, dispatch_get_main_queue(), ^{ [panel invalidateShadow]; });
    }
}

// Blood makes a new panel each time it opens. This one stays invisible until the app has its picture.
static __weak NSWindow *g_panel;

static void take_panel(NSWindow *w) {
    NSView *drawing = HeadroomDrawing(w);
    if (!drawing) return;
    g_panel = w;
    w.alphaValue = 0;
    dress_panel(w, drawing);
}

void headroom_panel(uint32_t open) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        HeadroomLightItem(open != 0);
        if (open) g_panel.alphaValue = 1;
    }
}

static void update_window(void) {
    NSWindow *w = g_window;
    if (!w || !HeadroomIsTold()) return;
    if (!HeadroomIs(@"title", w.title)) w.title = HeadroomText(@"title");
    if (!HeadroomIs(@"subtitle", w.subtitle)) w.subtitle = HeadroomText(@"subtitle");
    [g_toolbar update];
    [g_sidebar update];
}

void headroom_dress(void) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        [HeadroomMenus.shared fill];
        if (g_window) return;
        NSWindow *w = nil;
        for (NSWindow *x in NSApp.windows) if (![x isKindOfClass:NSPanel.class] && [x.title isEqual:@"Headroom"]) w = x;
        NSView *drawing = w ? HeadroomDrawing(w) : nil;
        if (!w || !drawing) return;
        g_window = w;
        for (NSView *v in w.contentView.subviews.copy) if (v != drawing) v.hidden = YES;
        add_split(w, drawing);
        watch_all(w);
        g_toolbar = [HeadroomToolbar new];
        [g_toolbar addTo:w split:g_split.splitView];
        w.titleVisibility = NSWindowTitleVisible;
        w.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
        w.tabbingMode = NSWindowTabbingModeDisallowed;
        // Its place is remembered below, and the app opens this window itself.
        w.restorable = NO;
        if (![w setFrameUsingName:@"Headroom Main"]) [w center];
        [w setFrameAutosaveName:@"Headroom Main"];
        update_window();
        add_context_menu(drawing);
        watch_clicks();
        HeadroomBeforePanel(^(NSWindow *panel) { take_panel(panel); });
    }
}

void headroom_show(const uint8_t *json, uint64_t len) {
    @autoreleasepool {
        if (!HeadroomTake(json, len)) return;
        update_window();
        HeadroomUpdateSettings();
    }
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
        *side = side_width();
        *accent = accent_in(now);
        return w;
    }
}
