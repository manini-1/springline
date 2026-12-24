#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <unistd.h>
#include "headroom_mac.h"

static int g_pipe[2] = {-1, -1};
static _Atomic uint32_t g_events;
static NSStatusItem *g_item;
static id g_target;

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

static void happened(uint32_t what) {
    atomic_fetch_or(&g_events, what);
    headroom_wake();
}

@interface HeadroomTarget : NSObject <UNUserNotificationCenterDelegate>
@end

@implementation HeadroomTarget
- (void)clicked:(id)sender {
    if (NSApp.currentEvent.type != NSEventTypeRightMouseDown) { happened(1u); return; }
    // With the window closed there is no app menu, so quitting is here too.
    NSMenu *menu = [NSMenu new];
    [menu addItemWithTitle:@"Open Headroom" action:@selector(active:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Quit Headroom" action:@selector(quit:) keyEquivalent:@""].target = self;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, g_item.button.bounds.size.height + 5) inView:g_item.button];
}
- (void)active:(id)sender { happened(4u); }
- (void)inactive:(NSNotification *)note { happened(2u); }
- (void)quit:(id)sender { happened(8u); }
- (void)quitEvent:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply { happened(8u); }
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    headroom_wake();
}
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)note
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
    done(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList);
}
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
    didReceiveNotificationResponse:(UNNotificationResponse *)response
             withCompletionHandler:(void (^)(void))done {
    happened(4u);
    done();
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
                                           handler:^(NSEvent *event) { happened(2u); }];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                          handler:^NSEvent *(NSEvent *event) {
        if (event.window != g_item.button.window && ![event.window isKindOfClass:NSPanel.class]) happened(2u);
        return event;
    }];
}

// The gauge from the app's Limits icon: an arc, with a needle that follows the use.
static NSImage *gauge(uint32_t level, uint32_t used) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 16) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        NSPoint mid = NSMakePoint(9, 4.5);
        NSBezierPath *arc = [NSBezierPath bezierPath];
        [arc appendBezierPathWithArcWithCenter:mid radius:7 startAngle:180 endAngle:0 clockwise:YES];
        arc.lineWidth = 1.6;
        arc.lineCapStyle = NSLineCapStyleRound;
        [NSColor.blackColor setStroke];
        [arc stroke];
        if (level != 3) {
            double angle = M_PI * (1.0 - MIN(used, 1000u) / 1000.0);
            NSBezierPath *needle = [NSBezierPath bezierPath];
            [needle moveToPoint:mid];
            [needle lineToPoint:NSMakePoint(mid.x + 4.6 * cos(angle), mid.y + 4.6 * sin(angle))];
            needle.lineWidth = 1.6;
            needle.lineCapStyle = NSLineCapStyleRound;
            [needle stroke];
        }
        return YES;
    }];
    image.template = YES;
    return image;
}

static NSString *text(const uint8_t *bytes, uint64_t len) {
    return [[NSString alloc] initWithBytes:bytes length:(NSUInteger)len encoding:NSUTF8StringEncoding] ?: @"";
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
        NSString *words = text(title, len);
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
    if ((events & 1u) && g_item.button.window) {
        NSRect frame = g_item.button.window.frame;
        *x = (float)NSMidX(frame);
        *y = (float)NSMinY(frame);
    }
    return events;
}

uint32_t headroom_dark(void) {
    @autoreleasepool {
        NSAppearance *now = NSApp ? NSApp.effectiveAppearance : NSAppearance.currentDrawingAppearance;
        NSAppearanceName best = [now bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        return [best isEqualToString:NSAppearanceNameDarkAqua] ? 1u : 0u;
    }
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

int32_t headroom_notify(const uint8_t *title, uint64_t title_len, const uint8_t *body, uint64_t body_len) {
    if (!NSBundle.mainBundle.bundleIdentifier) return 0;
    @autoreleasepool {
        UNMutableNotificationContent *content = [UNMutableNotificationContent new];
        content.title = text(title, title_len);
        content.body = text(body, body_len);
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        center.delegate = g_target;
        [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert
                              completionHandler:^(BOOL granted, NSError *error) {
            if (!granted) return;
            [center addNotificationRequest:[UNNotificationRequest requestWithIdentifier:NSUUID.UUID.UUIDString content:content trigger:nil]
                     withCompletionHandler:nil];
        }];
    }
    return 1;
}

uint32_t headroom_notes(void) {
    static _Atomic uint32_t known;
    if (!NSBundle.mainBundle.bundleIdentifier) return 0;
    @autoreleasepool {
        [UNUserNotificationCenter.currentNotificationCenter getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *now) {
            uint32_t is = now.authorizationStatus == UNAuthorizationStatusDenied ? 2u : now.authorizationStatus == UNAuthorizationStatusNotDetermined ? 0u : 1u;
            if (atomic_exchange(&known, is) != is) headroom_wake();
        }];
    }
    return atomic_load(&known);
}

void headroom_open_notes(void) {
    @autoreleasepool {
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=local.headroom"]];
    }
}
