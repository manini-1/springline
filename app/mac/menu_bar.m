// The menu bar item, what the system tells the app (a click, a wish to quit), and the pipe that wakes
// Blood's loop for it.
#import "shared.h"
#include <fcntl.h>
#include <stdatomic.h>
#include <unistd.h>

static int g_pipe[2] = {-1, -1};
static _Atomic uint32_t g_events;
static NSStatusItem *g_item;

int32_t headroom_pipe(void) {
    if (g_pipe[0] >= 0) return g_pipe[0];
    if (pipe(g_pipe) != 0) return -1;
    for (int i = 0; i < 2; i++) {
        fcntl(g_pipe[i], F_SETFD, FD_CLOEXEC);
        fcntl(g_pipe[i], F_SETFL, O_NONBLOCK);
    }
    return g_pipe[0];
}

// A full pipe already means a wake is on its way, so a failed write needs nothing more.
void headroom_wake(void) {
    if (g_pipe[1] >= 0) (void)write(g_pipe[1], "!", 1);
}

void headroom_drain(void) {
    char buf[64];
    while (g_pipe[0] >= 0 && read(g_pipe[0], buf, sizeof buf) > 0) {}
}

void HeadroomHappened(uint32_t what) {
    atomic_fetch_or(&g_events, what);
    headroom_wake();
}

@interface HeadroomTarget : NSObject
@end

static HeadroomTarget *g_target;

@implementation HeadroomTarget
- (void)clicked:(id)sender {
    if (NSApp.currentEvent.type != NSEventTypeRightMouseDown) { HeadroomHappened(HEADROOM_CLICKED); return; }
    // With the window closed there is no app menu, so quitting is here too.
    NSMenu *menu = [NSMenu new];
    [menu addItemWithTitle:@"Open Headroom" action:@selector(active:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Refresh Limits" action:@selector(refresh:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Settings…" action:@selector(settings:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Quit Headroom" action:@selector(quit:) keyEquivalent:@""].target = self;
    NSStatusBarButton *button = g_item.button;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, button.bounds.size.height + 5) inView:button];
}
- (void)active:(id)sender { HeadroomHappened(HEADROOM_OPENED); }
- (void)inactive:(NSNotification *)note { HeadroomHappened(HEADROOM_OUTSIDE); }
- (void)quit:(id)sender { HeadroomHappened(HEADROOM_QUIT); }
- (void)refresh:(id)sender { HeadroomDo(HeadroomRefresh); }
- (void)settings:(id)sender { HeadroomDo(HeadroomSettingsWindow); }
- (void)quitEvent:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    HeadroomHappened(HEADROOM_QUIT);
}
// The system went from light to dark, or back.
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change
                       context:(void *)context {
    headroom_wake();
}
@end

// Blood reports quitting the app and closing its window as the same event, so the Quit menu item and
// macOS's request to quit come here instead.
static void take_quit(void) {
    static __weak NSMenu *seen;
    if (!g_target || seen == NSApp.mainMenu) return;
    seen = NSApp.mainMenu;
    for (NSMenuItem *item in seen.itemArray.firstObject.submenu.itemArray) {
        if (![item.keyEquivalent isEqualToString:@"q"]) continue;
        item.target = g_target;
        item.action = @selector(quit:);
    }
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:g_target andSelector:@selector(quitEvent:reply:)
                                                   forEventClass:kCoreEventClass andEventID:kAEQuitApplication];
}

static void prepare(void) {
    if (g_target) return;
    g_target = [HeadroomTarget new];
    [NSNotificationCenter.defaultCenter addObserver:g_target selector:@selector(active:)
                                               name:NSApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:g_target selector:@selector(inactive:)
                                               name:NSApplicationDidResignActiveNotification object:nil];
    [NSApp addObserver:g_target forKeyPath:@"effectiveAppearance" options:0 context:NULL];
    [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                           handler:^(NSEvent *event) { HeadroomHappened(HEADROOM_OUTSIDE); }];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                          handler:^NSEvent *(NSEvent *event) {
        BOOL item = event.window == g_item.button.window, panel = [event.window isKindOfClass:NSPanel.class];
        if (!item && !panel) HeadroomHappened(HEADROOM_OUTSIDE);
        return event;
    }];
}

// The gauge from the app's icon, with a needle that follows the use.
static NSImage *gauge(uint32_t level, uint32_t used) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 16) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        NSPoint mid = NSMakePoint(9, 7.2);
        NSBezierPath *arc = [NSBezierPath bezierPath];
        [arc appendBezierPathWithArcWithCenter:mid radius:6.6 startAngle:215 endAngle:-35 clockwise:YES];
        arc.lineWidth = 1.6;
        arc.lineCapStyle = NSLineCapStyleRound;
        [NSColor.blackColor setStroke];
        [arc stroke];
        if (level != HEADROOM_UNKNOWN) {
            double angle = (215 - 250 * MIN(used, 1000u) / 1000.0) * M_PI / 180;
            NSBezierPath *needle = [NSBezierPath bezierPath];
            [needle moveToPoint:mid];
            [needle lineToPoint:NSMakePoint(mid.x + 3.6 * cos(angle), mid.y + 3.6 * sin(angle))];
            needle.lineWidth = 1.6;
            needle.lineCapStyle = NSLineCapStyleRound;
            [needle stroke];
        }
        return YES;
    }];
    image.template = YES;
    return image;
}

int32_t headroom_tray(const uint8_t *title, uint64_t len, uint32_t level, uint32_t used) {
    if (!NSThread.isMainThread || !NSApp) return 0;
    @autoreleasepool {
        prepare();
        if (!g_item) {
            g_item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
            g_item.button.target = g_target;
            g_item.button.action = @selector(clicked:);
            [g_item.button sendActionOn:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown];
            g_item.button.imagePosition = NSImageLeading;
        }
        g_item.button.image = gauge(level, used);
        NSString *words = HeadroomString(title, len);
        g_item.button.title = words.length ? [@" " stringByAppendingString:words] : @"";
        g_item.button.accessibilityLabel = words.length ? [@"Headroom, " stringByAppendingString:words] : @"Headroom";
    }
    return 1;
}

uint32_t headroom_events(float *x, float *y) {
    take_quit();
    uint32_t events = atomic_exchange(&g_events, 0u);
    *x = 0;
    *y = 0;
    if ((events & HEADROOM_CLICKED) && g_item.button.window) {
        NSRect frame = g_item.button.window.frame;
        *x = (float)NSMidX(frame);
        *y = (float)NSMinY(frame);
    }
    return events;
}

void headroom_dock(uint32_t shown) {
    if (!NSThread.isMainThread || !NSApp) return;
    @autoreleasepool {
        if (shown) {
            [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
            [NSApp activateIgnoringOtherApps:YES];
        } else {
            [NSApp hide:nil];
            [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        }
    }
}
