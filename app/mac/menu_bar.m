// The menu bar item, what the system tells the app (a click, a wish to quit), and what wakes Blood's loop
// for it.
#import "newer.h"
#import "shared.h"
#include <stdatomic.h>

static _Atomic bool g_wakes;
static _Atomic uint32_t g_events;
static NSStatusItem *g_item;
static NSDictionary<NSString *, id> *g_shown; // what the item was last told to show
static BOOL g_away;                           // its icon is in the panel
static BOOL g_open;                           // the panel was last wanted open
static BOOL g_by_itself;                      // and no click opened it, so the menu bar doesn't know

// Many wakes at once need only one event. It has to be made on the main thread.
void springline_wake(void) {
    if (atomic_exchange(&g_wakes, true)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        atomic_store(&g_wakes, false);
        NSEvent *nothing = [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
                                         modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0
                                                 data1:0 data2:0];
        if (nothing) [NSApp postEvent:nothing atStart:NO];
    });
}

void springline_rest(uint32_t ms) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:ms / 1000.0]
                              inMode:NSDefaultRunLoopMode dequeue:NO];
    }
}

void SpringlineHappened(uint32_t what) {
    atomic_fetch_or(&g_events, what);
    springline_wake();
}

static BOOL in_session(void) {
    if (@available(macOS 27.0, *)) return g_item.expandedInterfaceSession != nil;
    return NO;
}

static void end_session(void) {
    if (@available(macOS 27.0, *)) [g_item.expandedInterfaceSession cancel];
}

static void pressed(NSEvent *event, BOOL item);
static BOOL on_item(NSPoint at);

// Clicks in other apps are only of interest while the panel is open. Each one wakes the app, so it doesn't listen
// for them the rest of the time.
static id g_watch;

static void watch_clicks(void) {
    if (g_watch) return;
    // From macOS 27 on, the item lies in a window of the menu bar's, which is another app's.
    g_watch = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp |
                                                             NSEventMaskRightMouseDown
                                                     handler:^(NSEvent *event) {
        pressed(event, on_item(NSEvent.mouseLocation));
    }];
}

// A little later, so that the next click on the item still tells itself apart from the one that closed the panel.
static void stop_watching(void) {
    static int turn;
    int mine = ++turn;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (mine != turn || g_open || !g_watch) return;
        [NSEvent removeMonitor:g_watch];
        g_watch = nil;
    });
}

// The panel opens or closes. The app hears of the last of them only, however late it asks.
static void panel_wanted(BOOL open) {
    g_by_itself = NO;
    g_open = open;
    if (open) watch_clicks(); else stop_watching();
    atomic_fetch_and(&g_events, ~(uint32_t)(SPRINGLINE_BEGAN | SPRINGLINE_OUTSIDE));
    SpringlineHappened(open ? SPRINGLINE_BEGAN : SPRINGLINE_OUTSIDE);
}

static void close_panel(void) {
    if (!g_open) return;
    panel_wanted(NO);
    end_session();
}

// On macOS 27 the menu bar itself says when the panel opens and closes. It keeps the item lit meanwhile,
// which an app can't do for itself there. Before that, a click is all there is.
//
// A click on the item while the panel is open is the one thing it keeps to itself: it says nothing at all.
// So the app watches for that click. It closes the panel when the button comes up, because the menu bar
// would take a button that is still down for a wish to open it again.
static NSTimeInterval g_began;    // when the menu bar last opened the panel
static NSTimeInterval g_pressed;  // when the button last went down on the item
static NSTimeInterval g_released; // when a click on the item last closed the panel
static BOOL g_closing;            // the button is down for a click that closes the panel

static BOOL for_menu(NSEvent *press) {
    return press.type == NSEventTypeRightMouseDown || (press.modifierFlags & NSEventModifierFlagControl);
}

static void pressed(NSEvent *event, BOOL item) {
    if (event.type == NSEventTypeLeftMouseUp) {
        if (g_closing && item) {
            g_released = event.timestamp;
            close_panel();
        }
        g_closing = NO;
        return;
    }
    g_closing = NO;
    if (!item) {
        close_panel();
        return;
    }
    g_pressed = event.timestamp;
    // The press that opened the panel can arrive after the news that it is open.
    if (!in_session() || event.timestamp <= g_began) return;
    if (for_menu(event)) close_panel();
    else g_closing = YES;
}

// The menu bar keeps several windows for the one item, for more than one screen for example.
static BOOL is_item(NSWindow *w) { return g_item.button.window && [w isKindOfClass:g_item.button.window.class]; }
static BOOL on_item(NSPoint at) {
    for (NSWindow *w in NSApp.windows) if (is_item(w) && NSPointInRect(at, w.frame)) return YES;
    return NO;
}

// Whether the menu bar took the click that has just closed the panel for one that opens it.
static BOOL same_click(void) {
    return g_released > g_pressed && NSProcessInfo.processInfo.systemUptime - g_released < 0.3;
}

API_AVAILABLE(macos(27.0))
@interface SpringlineSession : NSObject <NSStatusItemExpandedInterfaceDelegate>
@end

@implementation SpringlineSession
- (void)statusItem:(NSStatusItem *)item didBeginExpandedInterfaceSession:(NSStatusItemExpandedInterfaceSession *)s {
    if (same_click()) {
        [s cancel];
        return;
    }
    // A click on the item closes the panel that is open, whoever opened it.
    if (g_open && g_by_itself) {
        panel_wanted(NO);
        [s cancel];
        return;
    }
    g_began = NSProcessInfo.processInfo.systemUptime;
    panel_wanted(YES);
}
- (void)statusItemDidEndExpandedInterfaceSession:(NSStatusItem *)item animated:(BOOL)animated {
    panel_wanted(NO);
}
@end

static id g_session;

@interface SpringlineTarget : NSObject <NSMenuItemValidation>
@end

static SpringlineTarget *g_target;

@implementation SpringlineTarget
- (void)clicked:(id)sender {
    // The menu bar has already told of a click that began a session, and tells of its end.
    if (in_session()) return;
    SpringlineHappened(SPRINGLINE_CLICKED);
    // Or closes, which the app then says with SpringlineLightItem.
    g_open = YES;
    watch_clicks();
}
// With the window closed there is no app menu, so quitting is here too.
- (void)openMenu {
    NSMenu *menu = [NSMenu new];
    [menu addItemWithTitle:@"Open Springline" action:@selector(open:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Refresh Limits" action:@selector(refresh:) keyEquivalent:@""].target = self;
    if (!SpringlineYes(@"first")) [menu addItem:SpringlineMenus.shared.checks];
    [menu addItemWithTitle:@"Settings…" action:@selector(settings:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Quit Springline" action:@selector(quit:) keyEquivalent:@""].target = self;
    NSStatusBarButton *button = g_item.button;
    // On the screen, not in the button: a menu that would begin inside the menu bar loses its first item.
    NSRect bar = button.window.frame;
    [button highlight:YES];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(bar), NSMinY(bar) - 6) inView:nil];
    [button highlight:NO];
}
- (void)open:(id)sender { SpringlineHappened(SPRINGLINE_OPENED); }
- (void)outside:(NSNotification *)note { close_panel(); }
// The panel can be open while another app is active, which then gives way to a third one.
- (void)switched:(NSNotification *)note {
    NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
    if (![app isEqual:NSRunningApplication.currentApplication]) close_panel();
}
- (void)quit:(id)sender { SpringlineHappened(SPRINGLINE_QUIT); }
- (void)refresh:(id)sender { SpringlineDo(SpringlineRefresh); }
- (void)settings:(id)sender { SpringlineDo(SpringlineOpenSettings); }
- (BOOL)validateMenuItem:(NSMenuItem *)item { return item.action != @selector(refresh:) || SpringlineCanRefresh(SpringlineRefresh); }
// Someone opened the app again, in Finder, Spotlight or the Dock. That it became active says less: its start, the
// panel make it active too.
- (void)openEvent:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    SpringlineHappened(SPRINGLINE_OPENED);
    for (NSWindow *w in NSApp.windows) if (w.miniaturized) [w deminiaturize:nil];
}
- (void)quitEvent:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    SpringlineHappened(SPRINGLINE_QUIT);
}
// The system went from light to dark, or back.
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change
                       context:(void *)context {
    springline_wake();
}
@end

static void prepare(void) {
    if (g_target) return;
    g_target = [SpringlineTarget new];
    [NSNotificationCenter.defaultCenter addObserver:g_target selector:@selector(outside:)
                                               name:NSApplicationDidResignActiveNotification object:nil];
    NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
    [workspace addObserver:g_target selector:@selector(outside:)
                      name:NSWorkspaceActiveSpaceDidChangeNotification object:nil];
    [workspace addObserver:g_target selector:@selector(switched:)
                      name:NSWorkspaceDidActivateApplicationNotification object:nil];
    [NSApp addObserver:g_target forKeyPath:@"effectiveAppearance" options:0 context:NULL];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                          handler:^NSEvent *(NSEvent *event) {
        BOOL item = is_item(event.window), panel = [event.window isKindOfClass:NSPanel.class];
        if (!item && !panel) close_panel();
        if (!item || !for_menu(event)) return event;
        // The button never hears of this press. It would wait for the release, which the menu keeps to itself, and
        // the whole app would hang there.
        [g_target openMenu];
        return nil;
    }];
}

// With each new main menu, because whoever makes one takes the request to open the app again for itself. Blood's own Quit
// item needs a window, and Cmd-Q has to work without one too.
static void take_over(void) {
    static __weak NSMenu *seen;
    static BOOL heard;
    if (!NSApp || (heard && seen == NSApp.mainMenu)) return;
    prepare();
    heard = YES;
    seen = NSApp.mainMenu;
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:g_target andSelector:@selector(openEvent:reply:)
                                                   forEventClass:kCoreEventClass andEventID:kAEReopenApplication];
    for (NSMenuItem *item in seen.itemArray.firstObject.submenu.itemArray) {
        if (![item.keyEquivalent isEqualToString:@"q"]) continue;
        item.target = g_target;
        item.action = @selector(quit:);
    }
}

void SpringlineHearMac(void) {
    prepare();
    NSAppleEventManager *events = NSAppleEventManager.sharedAppleEventManager;
    [events setEventHandler:g_target andSelector:@selector(quitEvent:reply:)
              forEventClass:kCoreEventClass andEventID:kAEQuitApplication];
    take_over();
}

// Springline's own gauge, for when there is no agent to show.
static NSImage *gauge(void) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 16) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        NSBezierPath *arc = [NSBezierPath bezierPath];
        [arc appendBezierPathWithArcWithCenter:NSMakePoint(9, 7.2) radius:6.6 startAngle:215 endAngle:-35
                                     clockwise:YES];
        arc.lineWidth = 1.6;
        arc.lineCapStyle = NSLineCapStyleRound;
        [NSColor.blackColor setStroke];
        [arc stroke];
        return YES;
    }];
    image.template = YES;
    return image;
}

// The arch of the app's icon with someone under it, for the first minute.
static NSImage *small_arch(void) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(20, 20) flipped:YES drawingHandler:^BOOL(NSRect rect) {
        NSAffineTransform *place = [NSAffineTransform transform];
        [place scaleBy:NSWidth(rect) / 724];
        [place translateXBy:-150 yBy:-150];
        [place concat];
        NSBezierPath *path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(280, 770)];
        [path lineToPoint:NSMakePoint(280, 480)];
        [path appendBezierPathWithArcWithCenter:NSMakePoint(512, 480) radius:232 startAngle:180 endAngle:360 clockwise:NO];
        [path lineToPoint:NSMakePoint(744, 770)];
        path.lineWidth = 108;
        path.lineCapStyle = NSLineCapStyleRound;
        [NSColor.blackColor set];
        [path stroke];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(422, 652, 180, 180)] fill];
        return YES;
    }];
    image.template = YES;
    return image;
}

// What stands for no agent.
static NSImage *own_picture(void) { return [g_shown[@"arch"] boolValue] ? small_arch() : gauge(); }

// An app's icon has air around it, a tenth of its size on each side. So its picture is larger than
// what the eye sees, which is 16 points for the item's own agent and 12 for another one's warning.
static const CGFloat ICON = 20, SMALL_ICON = 15;

// The icon that macOS gives for an app, unchanged and never a template, which would lose its colours.
static NSImage *app_icon(NSString *path, CGFloat side) {
    NSImage *image = [[NSWorkspace.sharedWorkspace iconForFile:path] copy];
    image.size = NSMakeSize(side, side);
    image.template = NO;
    return image;
}

NSColor *SpringlineLinearColour(NSArray<NSNumber *> *rgb) {
    CGColorSpaceRef linear = CGColorSpaceCreateWithName(kCGColorSpaceLinearSRGB);
    CGFloat parts[] = {rgb[0].doubleValue, rgb[1].doubleValue, rgb[2].doubleValue, 1};
    CGColorRef fill = CGColorCreate(linear, parts);
    NSColor *colour = [NSColor colorWithCGColor:fill];
    CGColorRelease(fill);
    CGColorSpaceRelease(linear);
    return colour;
}

// The same stand-in as in the window: a letter on the agent's colour, which is told in linear light.
static NSImage *letter_tile(NSString *letter, NSArray<NSNumber *> *rgb, CGFloat side) {
    if (rgb.count < 3) return nil;
    NSColor *colour = SpringlineLinearColour(rgb);
    double light = 0.2126 * rgb[0].doubleValue + 0.7152 * rgb[1].doubleValue + 0.0722 * rgb[2].doubleValue;
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        CGFloat seen = side * 0.8;
        NSRect tile = NSInsetRect(rect, side / 10, side / 10);
        [colour setFill];
        [[NSBezierPath bezierPathWithRoundedRect:tile xRadius:seen / 4 yRadius:seen / 4] fill];
        NSDictionary *look = @{
            NSFontAttributeName: [NSFont systemFontOfSize:seen * 0.62 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: light > 0.3 ? NSColor.blackColor : NSColor.whiteColor
        };
        NSSize size = [letter sizeWithAttributes:look];
        [letter drawAtPoint:NSMakePoint(NSMidX(rect) - size.width / 2, NSMidY(rect) - size.height / 2)
             withAttributes:look];
        return YES;
    }];
}

// The picture for an agent, or nil for none: its app's icon, or else the letter.
NSImage *SpringlineAgentPicture(NSDictionary<NSString *, id> *agent, CGFloat side) {
    NSString *app = agent[@"app"], *letter = agent[@"letter"];
    if (app.length) return app_icon(app, side);
    return letter.length ? letter_tile(letter, agent[@"colour"], side) : nil;
}

static void append_picture(NSMutableAttributedString *text, NSImage *picture, CGFloat below) {
    NSTextAttachment *mark = [NSTextAttachment new];
    mark.image = picture;
    if (below) mark.bounds = NSMakeRect(0, -below, picture.size.width, picture.size.height);
    [text appendAttributedString:[NSAttributedString attributedStringWithAttachment:mark]];
}

// A limit that runs low has an outlined warning sign after its figure, one that is used up a filled
// one. The shape says it, since the menu bar has no colours of its own.
static void append_sign(NSMutableAttributedString *text, NSString *sign) {
    BOOL out = [sign isEqualToString:@"out"];
    NSString *name = out ? @"exclamationmark.triangle.fill" : @"exclamationmark.triangle";
    NSImage *mark = [SpringlineSymbol(name, nil) imageWithSymbolConfiguration:
        [NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightMedium]];
    mark.template = YES;
    append_picture(text, mark, 0);
}

// The figure with the shown agent's own sign, or with another agent's small icon and its sign.
static NSAttributedString *item_title(NSDictionary<NSString *, id> *item) {
    // Digits of one width, so that the item keeps its size while the figure changes.
    NSFont *font = [NSFont monospacedDigitSystemFontOfSize:NSFont.systemFontSize weight:NSFontWeightRegular];
    NSString *title = item[@"title"] ?: @"", *sign = item[@"sign"];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:title];
    NSDictionary<NSString *, id> *other = item[@"other"];
    NSAttributedString *thin = [[NSAttributedString alloc] initWithString:@"\u2009"];
    if (sign.length) {
        [text appendAttributedString:thin];
        append_sign(text, sign);
    } else if ([other isKindOfClass:NSDictionary.class]) {
        [text appendAttributedString:thin];
        append_picture(text, SpringlineAgentPicture(other, SMALL_ICON), 3);
        append_sign(text, other[@"sign"]);
    }
    [text addAttribute:NSFontAttributeName value:font range:NSMakeRange(0, text.length)];
    return text;
}

// The gauge, as wide as an icon, so that the figure beside it stays where it is.
static NSImage *wide_gauge(void) {
    NSImage *own = gauge();
    NSImage *image = [NSImage imageWithSize:NSMakeSize(ICON, ICON) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [own drawInRect:NSMakeRect(1, 1.5, 18, 16)];
        return YES;
    }];
    image.template = YES;
    return image;
}

static void show_icon(void) {
    NSImage *icon = SpringlineAgentPicture(g_shown, ICON);
    if (icon && g_away) icon = wide_gauge();
    g_item.button.image = icon ?: own_picture();
}

void SpringlineItemIsAway(BOOL away) {
    if (g_away == away) return;
    g_away = away;
    show_icon();
}

NSRect SpringlineItemIcon(NSImage **picture) {
    *picture = SpringlineAgentPicture(g_shown, 128) ?: own_picture();
    NSStatusBarButton *button = g_item.button;
    NSRect at = [button.cell imageRectForBounds:button.bounds];
    at = [button.window convertRectToScreen:[button convertRect:at toView:nil]];
    return NSInsetRect(at, NSWidth(at) / 10, NSHeight(at) / 10);
}

// The screen that something in the menu bar is on, if it is on one at all.
static NSScreen *screen_of(NSRect frame) {
    double middle = NSMidX(frame);
    for (NSScreen *screen in NSScreen.screens) {
        if (middle < NSMinX(screen.frame) || middle > NSMaxX(screen.frame)) continue;
        if (NSMinY(frame) >= NSMinY(screen.frame) && NSMinY(frame) <= NSMaxY(screen.frame)) return screen;
    }
    return nil;
}

// A full menu bar has no room for the item, and macOS puts it behind the camera or off the screen.
BOOL SpringlineItemPlace(NSRect *place) {
    NSWindow *bar = g_item.button.window;
    NSScreen *screen = bar ? screen_of(bar.frame) : nil;
    if (!screen || !g_item.visible || NSWidth(bar.frame) < 4 || !(bar.occlusionState & NSWindowOcclusionStateVisible)) return NO;
    double from = NSMaxX(screen.auxiliaryTopLeftArea), to = NSMinX(screen.auxiliaryTopRightArea);
    if (to > from && NSMaxX(bar.frame) > from && NSMinX(bar.frame) < to) return NO;
    NSImage *picture;
    *place = NSInsetRect(SpringlineItemIcon(&picture), -1, -1);
    return NSWidth(*place) > 4;
}

void springline_show_panel(void) {
    if (!g_item) return;
    g_open = g_by_itself = YES;
    watch_clicks();
    SpringlineHappened(SPRINGLINE_CLICKED);
}

int32_t springline_item(const uint8_t *json, uint64_t len) {
    if (!NSThread.isMainThread || !NSApp) return 0;
    @autoreleasepool {
        prepare();
        NSData *data = [NSData dataWithBytes:json length:(NSUInteger)len];
        NSDictionary<NSString *, id> *item = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (!g_item) {
            g_item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
            g_item.button.target = g_target;
            g_item.button.action = @selector(clicked:);
            [g_item.button sendActionOn:NSEventMaskLeftMouseDown];
            g_item.button.imagePosition = NSImageLeading;
            g_item.button.imageHugsTitle = YES;
            if (@available(macOS 27.0, *)) {
                g_session = [SpringlineSession new];
                g_item.expandedInterfaceDelegate = g_session;
            }
        }
        NSString *said = item[@"said"];
        g_shown = item;
        show_icon();
        g_item.button.attributedTitle = item_title(item);
        g_item.button.toolTip = said.length ? said : @"Springline";
        NSString *label = said.length ? [@"Springline, " stringByAppendingString:said] : @"Springline";
        g_item.button.accessibilityLabel = label;
    }
    return 1;
}

void SpringlineLightItem(BOOL on) {
    if (!on) {
        g_open = g_by_itself = NO;
        stop_watching();
    }
    if (@available(macOS 27.0, *)) {
        if (!on) end_session();
        return;
    }
    // After the click that opened the panel, which switches the light off when it ends.
    dispatch_async(dispatch_get_main_queue(), ^{ [g_item.button highlight:on]; });
}

uint32_t springline_events(float *x, float *y, float *left, float *right) {
    *x = *y = *left = *right = 0;
    @autoreleasepool {
        take_over();
        if (NSApp) [SpringlineMenus.shared fill];
        uint32_t events = atomic_exchange(&g_events, 0u);
        NSWindow *bar = g_item.button.window;
        if (!(events & (SPRINGLINE_CLICKED | SPRINGLINE_BEGAN)) || !bar) return events;
        NSRect frame = bar.frame;
        double middle = NSMidX(frame);
        NSScreen *screen = screen_of(frame);
        if (screen) {
            *left = (float)NSMinX(screen.frame);
            *right = (float)NSMaxX(screen.frame);
        } else if ((screen = NSScreen.mainScreen)) {
            // There is no item to open it under, so it opens where the menu bar's items end.
            *left = (float)NSMinX(screen.frame);
            *right = (float)NSMaxX(screen.frame);
            middle = NSMaxX(screen.frame);
            frame.origin.y = NSMaxY(screen.visibleFrame);
        }
        *x = (float)middle;
        *y = (float)NSMinY(frame);
        return events;
    }
}

void springline_dock(uint32_t shown) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        if (shown) {
            SpringlineShowInDock(YES);
            [NSApp activateIgnoringOtherApps:YES];
        } else {
            // This hands the keyboard back.
            [NSApp hide:nil];
            SpringlineShowInDock(NO);
        }
    }
}
