// Drives the real app from inside its own process, for checking it: clicks, keys and pictures of its
// own windows. Loaded only by scripts/drive.sh. The app never loads it by itself.
//
// Reads one command a line from the file SPRINGLINE_DRIVE (a FIFO) and answers in SPRINGLINE_DRIVE.out:
//   windows | app-menu | low HEIGHT | item-menu [CHOICE] (its right button's) | click X Y | down X Y | drag X Y | up X Y | move X Y | scroll X Y DY | sweep X Y X2 Y2 MS (a drag as even as a hand's) | key CHARS CODE [cmd] | tray | shot FILE [pop|about]
//   real-click [MS [eager]] (on the item, as macOS 27 tells of it) | control-press (on it)
//   no-item (as if nobody could see it) | item [FILE light|dark] (the menu bar's) | lit [FILE] | film FOLDER MS (the panel) | film-all FOLDER MS | watch FOLDER MS (the window) | icon (where the item's is) | frames | alerts | states | size W H | tree | press LABEL | close | front (opened again) | active | quit [MS] | quit-event |
//   ghost (over all other windows, but nobody sees it and clicks go through) | pictures (that Blood's layers hold) |
//   trace (a line in the app's log for each picture drawn, shown or let go; with SPRINGLINE_TRACE from the start, and then
//   also when the first figure is there) |
//   type TEXT (into the field that has the keyboard, all of it anew, then Return) |
//   use LABEL (a control of the toolbar or Settings) | dark | light | auto | title | status | beside | notes |
//   other-space | other-app | back [[white|black] pop|settings|off] | cover [off] | minimise | behind | key-window | menu TITLE | menus | right X Y | pull X Y [CHOICE] | wish contrast|solid|still|
//   save FOLDER (in the panel that asks where a file goes) | no-apps [off] | front-app | full | keep-clip | set-clip TEXT | clip | put-clip
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <UserNotifications/UserNotifications.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <sys/sysctl.h>
#import <unistd.h>

// Unless SPRINGLINE_FRONT is set, the app stays behind whatever someone is working in: its windows open
// at the back and never take the keyboard. `key-window` then only makes them look as if they had it.
static BOOL g_quiet, g_active;
static double g_low;
static NSMutableDictionary<NSString *, NSNumber *> *g_wish;
// How many pictures Blood has drawn so far, of either window.
static _Atomic int g_frames;
// `cover` or `minimise` was asked for. Otherwise the test's window counts as seen: it is behind others, and the
// app draws nothing that nobody can see.
static BOOL g_covered;
// As if the menu bar had no room for the item.
static BOOL g_no_item;

static void swap(Class c, NSString *name, id block) {
    Method m = class_getInstanceMethod(c, NSSelectorFromString(name));
    if (!m) {
        fprintf(stderr, "no %s\n", name.UTF8String);
        return;
    }
    class_replaceMethod(c, NSSelectorFromString(name), imp_implementationWithBlock(block),
                        method_getTypeEncoding(m));
}
// The pictures that Blood's layers have in memory, without keeping them there. And a line for each new one, and for
// each time that the app asks the system to let go of some, while `trace` is on.
static NSHashTable *g_pictures;
static BOOL g_trace;
static void traced(NSString *what) {
    if (!g_trace) return;
    NSUInteger held;
    @synchronized(g_pictures) { held = g_pictures.allObjects.count; }
    fprintf(stderr, "trace %.3f %s, %lu held\n", CACurrentMediaTime(), what.UTF8String, (unsigned long)held);
}
static void count_frames(void) {
    g_pictures = [NSHashTable weakObjectsHashTable];
    SEL next = @selector(nextDrawable), resize = @selector(setDrawableSize:);
    id (*draw)(id, SEL) = (void *)class_getMethodImplementation(CAMetalLayer.class, next);
    swap(CAMetalLayer.class, @"nextDrawable", ^id(CAMetalLayer *layer) {
        atomic_fetch_add(&g_frames, 1);
        double from = CACurrentMediaTime();
        id<CAMetalDrawable> got = draw(layer, next);
        id surface = (__bridge id)got.texture.iosurface;
        @synchronized(g_pictures) { if (surface) [g_pictures addObject:surface]; }
        traced([NSString stringWithFormat:@"picture %.0fx%.0f in %.1f ms", layer.drawableSize.width, layer.drawableSize.height,
                                          (CACurrentMediaTime() - from) * 1000]);
        if (g_trace) [got addPresentedHandler:^(id<MTLDrawable> d) { fprintf(stderr, "shown %.4f\n", d.presentedTime); }];
        return got;
    });
    void (*set)(id, SEL, CGSize) = (void *)class_getMethodImplementation(CAMetalLayer.class, resize);
    swap(CAMetalLayer.class, @"setDrawableSize:", ^(CAMetalLayer *layer, CGSize size) {
        set(layer, resize, size);
        if (size.width == 1) traced(@"drop");
    });
}

// Nobody should take a test's item in the menu bar for that of the real Springline.
static void mark_item(void) {
    SEL set = @selector(setAttributedTitle:);
    void (*title)(id, SEL, NSAttributedString *) =
        (void *)class_getMethodImplementation(NSStatusBarButton.class, set);
    swap(NSStatusBarButton.class, @"setAttributedTitle:", ^(NSStatusBarButton *b, NSAttributedString *text) {
        NSMutableAttributedString *marked = [text mutableCopy];
        NSDictionary *look = @{ NSFontAttributeName: [NSFont systemFontOfSize:9 weight:NSFontWeightHeavy],
                                NSForegroundColorAttributeName: NSColor.systemPurpleColor };
        [marked appendAttributedString:[[NSAttributedString alloc] initWithString:@" TEST" attributes:look]];
        title(b, set, marked);
    });
}

// macOS keeps the pictures of a window that is wholly covered for longer, so memory is only true for one that it
// really shows. `ghost` puts the window over all others, but nobody sees it, and clicks go through it.
static BOOL g_ghost;
static const double GHOST = 0.004;
static void ghost(NSWindow *w) {
    void (*order)(id, SEL, NSWindowOrderingMode, NSInteger) =
        (void *)class_getMethodImplementation(NSWindow.class, @selector(orderWindow:relativeTo:));
    if (!g_ghost) {
        g_ghost = YES;
        SEL fade = @selector(setAlphaValue:);
        void (*set)(id, SEL, CGFloat) = (void *)class_getMethodImplementation(NSWindow.class, fade);
        swap(NSWindow.class, @"setAlphaValue:", ^(NSWindow *w, CGFloat to) { set(w, fade, MIN(to, GHOST)); });
    }
    // Only an app without an icon in the Dock may show a window beside another app's full screen.
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    w.alphaValue = GHOST;
    w.ignoresMouseEvents = YES;
    w.hasShadow = NO;
    // Also where someone works in full screen.
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                           NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    order(w, @selector(orderWindow:relativeTo:), NSWindowAbove, 0);
}

static void quiet(void) {
    void (*order)(id, SEL, NSWindowOrderingMode, NSInteger) =
        (void *)class_getMethodImplementation(NSWindow.class, @selector(orderWindow:relativeTo:));
    for (NSString *n in @[@"makeKeyAndOrderFront:", @"orderFront:"])
        swap(NSWindow.class, n,
             ^(NSWindow *w, id sender) { order(w, @selector(orderWindow:relativeTo:), NSWindowBelow, 0); });
    swap(NSWindow.class, @"orderFrontRegardless", ^(NSWindow *w) {
        // The panel too, as long as nobody is to see anything of a test.
        if (g_ghost) ghost(w); else order(w, @selector(orderWindow:relativeTo:), NSWindowBelow, 0);
    });
    swap(NSWindow.class, @"makeKeyWindow", ^(NSWindow *w){});
    swap(NSApplication.class, @"activateIgnoringOtherApps:", ^(NSApplication *a, BOOL yes){});
    swap(NSApplication.class, @"activate", ^(NSApplication *a){});
    swap(NSApplication.class, @"isActive", ^BOOL(NSApplication *a) { return g_active; });
    SEL seen = @selector(occlusionState);
    NSWindowOcclusionState (*state)(id, SEL) = (void *)class_getMethodImplementation(NSWindow.class, seen);
    swap(NSWindow.class, @"occlusionState", ^NSWindowOcclusionState(NSWindow *w) {
        BOOL is_item = [NSStringFromClass(w.class) hasPrefix:@"NSStatusBar"];
        if (g_no_item && is_item) return (NSWindowOcclusionState)0;
        // Also where the windows of whoever uses this Mac leave a part of it free.
        if (g_covered && !is_item) return state(w, seen) & ~NSWindowOcclusionStateVisible;
        return state(w, seen) | (g_covered || !w.visible ? 0 : NSWindowOcclusionStateVisible);
    });
    BOOL (^looks)(NSWindow *) = ^BOOL(NSWindow *w) { return g_active && ![w.title isEqual:@"Backdrop"]; };
    for (NSString *n in @[
             @"isKeyWindow", @"isMainWindow", @"hasKeyAppearance", @"hasMainAppearance",
             @"_hasActiveAppearance", @"_hasActiveControls", @"_hasKeyAppearance", @"_hasMainAppearance"
         ])
        swap(NSWindow.class, n, looks);
}
// What someone may have set in Accessibility, pretended inside this process only. And whether the Mac is light or
// dark, which the app follows for as long as it has no appearance of its own.
static NSAppearance *g_system;
static void wishes(void) {
    g_wish = [NSMutableDictionary new];
    SEL wear = @selector(setAppearance:);
    void (*put_on)(id, SEL, NSAppearance *) = (void *)class_getMethodImplementation(NSApplication.class, wear);
    swap(NSApplication.class, NSStringFromSelector(wear), ^(NSApplication *a, NSAppearance *own) {
        put_on(a, wear, own ?: g_system);
    });
    for (NSArray *p in @[
             @[@"contrast", @"accessibilityDisplayShouldIncreaseContrast"],
             @[@"solid", @"accessibilityDisplayShouldReduceTransparency"],
             @[@"still", @"accessibilityDisplayShouldReduceMotion"]
         ])
        swap(NSWorkspace.class, p[1], ^BOOL(NSWorkspace *w) { return g_wish[p[0]].boolValue; });
    // With `no-apps`, none of the agents has its app here. Springline looks again when it comes to the front.
    SEL find = @selector(URLForApplicationWithBundleIdentifier:);
    NSURL *(*real)(id, SEL, NSString *) = (void *)class_getMethodImplementation(NSWorkspace.class, find);
    swap(NSWorkspace.class, NSStringFromSelector(find), ^NSURL *(NSWorkspace *w, NSString *bundle) {
        return g_wish[@"no-apps"].boolValue ? nil : real(w, find, bundle);
    });
}

// A test asks nobody whether it may show alerts, and shows none.
static _Atomic int g_alerts; // how many the app wanted to show
static void no_alerts(void) {
    swap(UNUserNotificationCenter.class, @"requestAuthorizationWithOptions:completionHandler:",
         ^(UNUserNotificationCenter *center, UNAuthorizationOptions options, void (^done)(BOOL, NSError *)) {
             atomic_fetch_add(&g_alerts, 1);
             done(NO, nil);
         });
}

typedef CGImageRef (*FromArray)(CGRect, CFArrayRef, uint32_t);
static FILE *g_out;

static NSWindow *g_back;

// Blood's windows hold its drawing view. The main one is no panel.
static NSWindow *window(BOOL pop) {
    // A closed panel can linger in the list, so one that shows goes first.
    NSWindow *found = nil;
    for (NSWindow *w in NSApp.windows)
        for (NSView *v in w.contentView.subviews)
            if ([NSStringFromClass(v.class) hasPrefix:@"UiMetal"] && [w isKindOfClass:NSPanel.class] == pop &&
                (!found || (w.visible && !found.visible)))
                found = w;
    return found;
}

// The settings in the main window, while they are there.
static NSView *settings(void) {
    for (NSView *v in window(NO).contentView.subviews)
        if ([v isKindOfClass:NSClassFromString(@"SpringlineSettings")]) return v;
    return nil;
}

@interface Backdrop : NSWindow
@end
@implementation Backdrop
- (BOOL)canBecomeKeyWindow {
    return YES;
}
- (BOOL)canBecomeMainWindow {
    return YES;
}
@end

// A plain window of our own right behind another one, so that see-through materials show it and
// never what else is on the screen.
static void backdrop(NSWindow *w, NSString *colour) {
    NSRect f = NSInsetRect(w.frame, -40, -40);
    if (!g_back) {
        g_back = [[Backdrop alloc] initWithContentRect:f
                                             styleMask:NSWindowStyleMaskBorderless
                                               backing:NSBackingStoreBuffered
                                                 defer:NO];
        g_back.releasedWhenClosed = NO;
        g_back.title = @"Backdrop";
        CAGradientLayer *g = [CAGradientLayer layer];
        g.colors = @[
            (id)[NSColor colorWithSRGBRed:0.36 green:0.47 blue:0.62 alpha:1].CGColor,
            (id)[NSColor colorWithSRGBRed:0.62 green:0.55 blue:0.62 alpha:1].CGColor
        ];
        g_back.contentView.layer = g;
        g_back.contentView.wantsLayer = YES;
    }
    if (colour) {
        CGFloat grey = [colour isEqual:@"white"] ? 1 : 0;
        id one = (id)[NSColor colorWithSRGBRed:grey green:grey blue:grey alpha:1].CGColor;
        ((CAGradientLayer *)g_back.contentView.layer).colors = @[one, one];
    }
    [g_back setFrame:f display:YES];
    g_back.level = w.level;
    [g_back orderWindow:NSWindowBelow relativeTo:w.windowNumber];
}

static void mouse(NSWindow *w, NSEventType type, double x, double y) {
    NSPoint p = NSMakePoint(x, w.contentView.frame.size.height - y);
    NSEvent *e = [NSEvent mouseEventWithType:type
                                    location:p
                               modifierFlags:0
                                   timestamp:NSProcessInfo.processInfo.systemUptime
                                windowNumber:w.windowNumber
                                     context:nil
                                 eventNumber:0
                                  clickCount:1
                                    pressure:1];
    [NSApp postEvent:e atStart:NO];
}

// Moves the pressed pointer 120 times a second, slower at both ends.
static void sweep(NSWindow *w, double x, double y, double x2, double y2, double took) {
    mouse(w, NSEventTypeLeftMouseDown, x, y);
    traced(@"sweep");
    double from = CACurrentMediaTime();
    [NSTimer scheduledTimerWithTimeInterval:1.0 / 120 repeats:YES block:^(NSTimer *t) {
        double done = MIN(1, (CACurrentMediaTime() - from) / took), at = done * done * (3 - 2 * done);
        mouse(w, done < 1 ? NSEventTypeLeftMouseDragged : NSEventTypeLeftMouseUp, x + (x2 - x) * at, y + (y2 - y) * at);
        if (done < 1) return;
        traced(@"swept");
        [t invalidate];
    }];
}

// Whether `press` has found its control. Several can have one name, and only the first is pressed.
static BOOL g_pressed;

static void walk(id e, int depth, NSString *press) {
    if (depth > 24 || (press && g_pressed)) return;
    NSString *label = [e respondsToSelector:@selector(accessibilityLabel)] ? [e accessibilityLabel] : nil;
    if (!label.length && [e respondsToSelector:@selector(accessibilityTitle)]) label = [e accessibilityTitle];
    id value = [e respondsToSelector:@selector(accessibilityValue)] ? [e accessibilityValue] : nil;
    NSString *role = [e respondsToSelector:@selector(accessibilityRole)] ? [e accessibilityRole] : nil;
    if (press) {
        if ([label isEqualToString:press] && [e respondsToSelector:@selector(accessibilityPerformPress)]) {
            g_pressed = YES;
            fprintf(g_out, "pressed %d\n", [e accessibilityPerformPress]);
            return;
        }
    } else if (label.length || value) {
        NSRect f = [e respondsToSelector:@selector(accessibilityFrame)] ? [e accessibilityFrame] : NSZeroRect;
        NSMutableString *more = [NSMutableString new];
        if ([e respondsToSelector:@selector(isAccessibilityExpanded)] && [e isAccessibilityExpanded])
            [more appendString:@" expanded"];
        if ([e respondsToSelector:@selector(isAccessibilitySelected)] && [e isAccessibilitySelected])
            [more appendString:@" selected"];
        if ([e respondsToSelector:@selector(accessibilityHelp)] && [[e accessibilityHelp] length])
            [more appendFormat:@" help \"%@\"", [e accessibilityHelp]];
        fprintf(g_out, "%*s%s \"%s\" =%s%s (%.0f,%.0f %.0fx%.0f)\n", depth * 2, "", role.UTF8String ?: "-",
                label.UTF8String ?: "", value ? [value description].UTF8String : "", more.UTF8String,
                f.origin.x, f.origin.y, f.size.width, f.size.height);
    }
    if ([e isKindOfClass:NSTableView.class])
        for (id r in [e accessibilityRows]) {
            fprintf(g_out, "%*srow%s\n", depth * 2 + 2, "",
                    [r respondsToSelector:@selector(isAccessibilitySelected)] && [r isAccessibilitySelected]
                        ? " selected"
                        : "");
            if ([r respondsToSelector:@selector(accessibilityLabel)])
                fprintf(g_out, "  label %s\n", [r accessibilityLabel].UTF8String ?: "-");
            if ([r respondsToSelector:@selector(accessibilityChildren)]) walk(r, depth + 2, press);
        }
    else if ([e respondsToSelector:@selector(accessibilityChildren)])
        for (id c in [e accessibilityChildren]) walk(c, depth + 1, press);
}

static void list(NSView *v, int depth) {
    fprintf(g_out, "%*s%s %.0f,%.0f %.0fx%.0f hidden %d%s\n", depth * 2, "",
            NSStringFromClass(v.class).UTF8String, v.frame.origin.x, v.frame.origin.y, v.frame.size.width,
            v.frame.size.height, v.hidden, v.layer.opaque ? " opaque" : "");
    if (depth < 9)
        for (NSView *c in v.subviews) list(c, depth + 1);
}

static void choose(NSMenu *m, NSString *title) {
    // As macOS does before it opens one.
    if ([m.delegate respondsToSelector:@selector(menuNeedsUpdate:)]) [m.delegate menuNeedsUpdate:m];
    [m update];
    for (NSMenuItem *i in m.itemArray) {
        if (i.submenu)
            choose(i.submenu, title);
        else if ([i.title isEqual:title])
            [NSApp sendAction:i.action to:i.target from:i];
    }
}

// Uses one of the system's own controls by its label, the way a click would. Where two have the same segments,
// `Appearance: Auto` says which.
static BOOL use(NSView *v, NSString *label) {
    if ([v isKindOfClass:NSSegmentedControl.class]) {
        NSSegmentedControl *s = (id)v;
        for (NSInteger i = 0; i < s.segmentCount; i++) {
            NSString *full = [NSString stringWithFormat:@"%@: %@", s.accessibilityLabel, [s labelForSegment:i]];
            if (![label isEqual:[s labelForSegment:i]] && ![label isEqual:[s toolTipForSegment:i]] &&
                ![label isEqual:full]) continue;
            s.selectedSegment = i;
            return [s sendAction:s.action to:s.target];
        }
    } else if ([v isKindOfClass:NSControl.class] && ([v.accessibilityLabel isEqual:label] ||
               ([v isKindOfClass:NSButton.class] && [((NSButton *)v).title isEqual:label]))) {
        [(NSControl *)v performClick:nil];
        return YES;
    }
    for (NSView *x in v.subviews) if (use(x, label)) return YES;
    return NO;
}

// The menu bar item. It has a copy for each screen and Space, so this is one that shows, if any does.
static NSStatusBarButton *item(void) {
    NSStatusBarButton *found = nil;
    for (NSWindow *v in NSApp.windows) {
        if (![NSStringFromClass(v.class) hasPrefix:@"NSStatusBar"]) continue;
        NSView *b = v.contentView;
        while (b && ![b isKindOfClass:NSStatusBarButton.class]) b = b.subviews.firstObject;
        BOOL shows = NO;
        for (NSScreen *s in NSScreen.screens) if (NSContainsRect(s.frame, v.frame)) shows = YES;
        if (b && (!found || shows)) found = (NSStatusBarButton *)b;
        if (b && shows) break;
    }
    return found;
}

// The item that the menu bar has a session for. Its copies are items of their own, and when someone who works on this
// Mac goes to another screen, a different copy shows.
static NSStatusItem *in_session(void) API_AVAILABLE(macos(27.0)) {
    for (NSWindow *v in NSApp.windows) {
        if (![NSStringFromClass(v.class) hasPrefix:@"NSStatusBar"]) continue;
        NSStatusItem *item = [v valueForKey:@"statusItem"];
        if (item.expandedInterfaceSession) return item;
    }
    return nil;
}

// A click on the menu bar item. From macOS 27 on, the menu bar itself takes a real one and then begins
// or ends a session, so this asks it for the same.
static BOOL click_item(NSStatusBarButton *button) {
    if (@available(macOS 27.0, *)) {
        NSStatusItem *item = [button.window valueForKey:@"statusItem"];
        SEL ask = NSSelectorFromString(@"_requestExpandedInterfaceSession");
        if (item.expandedInterfaceDelegate && [item respondsToSelector:ask]) {
            NSStatusItem *open = in_session();
            if (open) [open.expandedInterfaceSession cancel];
            else ((void (*)(id, SEL))objc_msgSend)(item, ask);
            return YES;
        }
    }
    [button performClick:nil];
    return NO;
}

// What the app does with every press of the mouse in other apps, the menu bar among them. It only hears of the
// presses that a check makes: someone who works on this Mac meanwhile would close the panel with each click.
static NSMapTable<id, void (^)(NSEvent *)> *g_watching;
static BOOL g_on_item;
// The same goes for another app or Space that comes to the front.
static BOOL g_by_check;

static void only_by_check(NSString *name) {
    Class c = NSClassFromString(@"SpringlineTarget");
    SEL sel = NSSelectorFromString(name);
    void (*real)(id, SEL, NSNotification *) = (void *)class_getMethodImplementation(c, sel);
    swap(c, name, ^(id me, NSNotification *note) { if (g_by_check) real(me, sel, note); });
}

static void watched(void) {
    only_by_check(@"outside:");
    only_by_check(@"switched:");
    g_watching = [NSMapTable strongToStrongObjectsMapTable];
    Class c = object_getClass(NSEvent.class);
    SEL add = @selector(addGlobalMonitorForEventsMatchingMask:handler:), place = @selector(mouseLocation);
    id (*real)(id, SEL, NSEventMask, id) = (void *)class_getMethodImplementation(c, add);
    swap(c, NSStringFromSelector(add), ^id(id me, NSEventMask mask, void (^heard)(NSEvent *)) {
        id watch = real(me, add, mask, ^(NSEvent *event) {});
        [g_watching setObject:^(NSEvent *event) { if (mask & NSEventMaskFromType(event.type)) heard(event); }
                       forKey:watch];
        return watch;
    });
    SEL stop = @selector(removeMonitor:);
    void (*end)(id, SEL, id) = (void *)class_getMethodImplementation(c, stop);
    swap(c, NSStringFromSelector(stop), ^(id me, id watch) {
        [g_watching removeObjectForKey:watch];
        end(me, stop, watch);
    });
    NSPoint (*where)(id, SEL) = (void *)class_getMethodImplementation(c, place);
    swap(c, NSStringFromSelector(place), ^NSPoint(id me) {
        NSRect bar = item().window.frame;
        return g_on_item ? NSMakePoint(NSMidX(bar), NSMidY(bar)) : where(me, place);
    });
}

static void press_item(NSEventType type, NSEventModifierFlags flags) {
    NSEvent *event = [NSEvent mouseEventWithType:type location:NSZeroPoint modifierFlags:flags
                                       timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:0 context:nil
                                     eventNumber:0 clickCount:1 pressure:1];
    g_on_item = YES;
    for (void (^heard)(NSEvent *) in g_watching.objectEnumerator.allObjects) heard(event);
    g_on_item = NO;
}

static void ask_for_session(void) API_AVAILABLE(macos(27.0)) {
    NSStatusItem *bar = [item().window valueForKey:@"statusItem"];
    SEL ask = NSSelectorFromString(@"_requestExpandedInterfaceSession");
    if (!in_session()) ((void (*)(id, SEL))objc_msgSend)(bar, ask);
}

// A real click on the item, in the order that macOS 27 was seen to have: the app hears the press like any
// other in another app, and the menu bar then opens a closed panel. On an open one it says nothing. `ms` is
// how long the button stays down, and `eager` a menu bar that asks for a panel again after such a click.
static void real_click(int ms, BOOL eager) API_AVAILABLE(macos(27.0)) {
    BOOL open = in_session() != nil;
    press_item(NSEventTypeLeftMouseDown, 0);
    if (!open) ask_for_session();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, ms * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        press_item(NSEventTypeLeftMouseUp, 0);
        if (open && eager) ask_for_session();
    });
}

// Whether the menu bar shows the item as open. With a file, also a picture of the item's own spot in it.
static void lit(NSWindow *bar, NSString *_Nullable file) {
    BOOL on = NO;
    if (@available(macOS 27.0, *)) on = in_session() != nil;
    fprintf(g_out, "%s\n", on ? "lit" : "dark");
    if (!file) return;
    NSRect f = bar.frame;
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(f);
    NSString *at = [NSString stringWithFormat:@"-R%.0f,%.0f,%.0f,%.0f", NSMinX(f), top, NSWidth(f), NSHeight(f)];
    [NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/sbin/screencapture"]
                                arguments:@[@"-x", at, file] error:nil terminationHandler:nil];
}

// Films the way of the panel for this many milliseconds: everything of this app's from the menu bar down to
// under the panel. Each picture is named by its time, and says whether the item's icon is in the menu bar.
static void film(NSString *folder, int ms) {
    static dispatch_queue_t camera;
    if (!camera) camera = dispatch_queue_create("camera", DISPATCH_QUEUE_SERIAL);
    FromArray shot = (FromArray)dlsym(RTLD_DEFAULT, "CGWindowListCreateImageFromArray");
    NSStatusBarButton *button = item();
    CGRect place = CGRectMake(round(NSMidX(button.window.frame)) - 220, 0, 440, 700);
    NSArray<NSString *> *titles = @[@"Springline icon", @"Springline limits", @"Springline shadow"];
    CFTimeInterval start = CACurrentMediaTime();
    dispatch_async(camera, ^{
        while ((CACurrentMediaTime() - start) * 1000 < ms) {
            __block CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, NULL);
            __block BOOL away = NO;
            dispatch_sync(dispatch_get_main_queue(), ^{
                for (NSString *title in titles) for (NSWindow *w in NSApp.windows)
                    if ([w.title isEqual:title] && w.visible && w.alphaValue > 0)
                        CFArrayAppendValue(list, (void *)(uintptr_t)w.windowNumber);
                away = button.image.template;
            });
            int now = (int)((CACurrentMediaTime() - start) * 1000);
            CGImageRef image = CFArrayGetCount(list) ? shot(place, list, 8) : NULL;
            CFRelease(list);
            if (!image) { usleep(2000); continue; }
            NSString *name = [folder stringByAppendingFormat:@"/%04d%@.png", now, away ? @"-away" : @""];
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
            CGImageRelease(image);
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
                [png writeToFile:name atomically:YES];
            });
        }
    });
}

// Films every window of this app for this many milliseconds, on the whole of the main screen and without anything else.
static void film_all(NSString *folder, int ms) {
    FromArray shot = (FromArray)dlsym(RTLD_DEFAULT, "CGWindowListCreateImageFromArray");
    CGRect place = NSScreen.screens.firstObject.frame;
    CFTimeInterval start = CACurrentMediaTime();
    dispatch_async(dispatch_queue_create("film all", DISPATCH_QUEUE_SERIAL), ^{
        for (int now = 0; now < ms; now = (int)((CACurrentMediaTime() - start) * 1000)) @autoreleasepool {
            __block CFMutableArrayRef list = CFArrayCreateMutable(NULL, 0, NULL);
            dispatch_sync(dispatch_get_main_queue(), ^{
                NSArray<NSWindow *> *all = [NSApp.windows sortedArrayUsingComparator:^NSComparisonResult(NSWindow *a, NSWindow *b) {
                    return a.level > b.level ? NSOrderedAscending : a.level < b.level ? NSOrderedDescending : NSOrderedSame;
                }];
                for (NSWindow *w in all) if (w.visible && w.alphaValue > 0 && w.windowNumber > 0 && NSMaxY(w.frame) > 0 && NSMinX(w.frame) >= 0)
                    CFArrayAppendValue(list, (void *)(uintptr_t)w.windowNumber);
            });
            CGImageRef image = CFArrayGetCount(list) ? shot(place, list, 1 | 16) : NULL;
            CFRelease(list);
            if (!image) { usleep(2000); continue; }
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
            CGImageRelease(image);
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
                [png writeToFile:[folder stringByAppendingFormat:@"/%05d.png", now] atomically:YES];
            });
            usleep(12000);
        }
    });
}

// How much is drawn on a part of the page: the points that aren't like the ground at the left of their row.
static int ink(const uint8_t *points, size_t row, NSRect part) {
    int drawn = 0;
    for (int y = (int)NSMinY(part); y < NSMaxY(part); y++) {
        const uint8_t *ground = points + y * row + (int)NSMinX(part) * 4;
        for (int x = 0; x < NSWidth(part); x++) {
            const uint8_t *p = ground + x * 4;
            drawn += abs(p[0] - ground[0]) + abs(p[1] - ground[1]) + abs(p[2] - ground[2]) > 90;
        }
    }
    return drawn;
}

// Films the main window for this many milliseconds, with the parts that Blood doesn't draw. While the window is
// closed there is none, so this waits for it. Only a picture that
// differs from the one before is kept, named by its time. FOLDER/ink.txt has a line for every one that could be
// seen: the time, how much is drawn where the headline is, and how much on the page below it.
static void watch(NSString *folder, int ms) {
    FromArray shot = (FromArray)dlsym(RTLD_DEFAULT, "CGWindowListCreateImageFromArray");
    __block NSWindow *w = window(NO);
    CFTimeInterval start = CACurrentMediaTime();
    dispatch_async(dispatch_queue_create("watch", DISPATCH_QUEUE_SERIAL), ^{
        NSData *before = nil;
        for (int now = 0; now < ms; now = (int)((CACurrentMediaTime() - start) * 1000)) @autoreleasepool {
            if (!w) dispatch_sync(dispatch_get_main_queue(), ^{ w = window(NO); });
            CGWindowID main = (CGWindowID)w.windowNumber;
            if (!w || !main) { usleep(2000); continue; }
            const void *one[] = {(void *)(uintptr_t)main};
            CFArrayRef list = CFArrayCreate(NULL, one, 1, NULL);
            BOOL shows = w.visible && w.alphaValue == 1;
            CGImageRef image = shot(CGRectNull, list, 1 | 16);
            CFRelease(list);
            if (!image) { usleep(2000); continue; }
            NSData *seen = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
            size_t wide = CGImageGetWidth(image), high = CGImageGetHeight(image), row = CGImageGetBytesPerRow(image);
            if (shows && wide > 700 && high > 500) {
                FILE *f = fopen([folder stringByAppendingString:@"/ink.txt"].UTF8String, "a");
                if (f) fprintf(f, "%d %d %d\n", now, ink(seen.bytes, row, NSMakeRect(20, 70, wide - 40, 62)),
                        ink(seen.bytes, row, NSMakeRect(20, 140, wide - 40, high - 160)));
                if (f) fclose(f);
            }
            NSBitmapImageRep *rep = [seen isEqual:before] ? nil : [[NSBitmapImageRep alloc] initWithCGImage:image];
            CGImageRelease(image);
            before = seen;
            if (rep) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
                [png writeToFile:[folder stringByAppendingFormat:@"/%05d.png", now] atomically:YES];
            });
        }
    });
}

// What macOS tells the app when someone wants it to do this.
static void tell(AEEventID what) {
    [[NSAppleEventDescriptor appleEventWithEventClass:kCoreEventClass eventID:what
                                     targetDescriptor:NSAppleEventDescriptor.currentProcessDescriptor
                                             returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID]
        sendEventWithOptions:NSAppleEventSendNoReply timeout:1 error:nil];
}

// Chooses Quit `ms` after the app has it in its menu, which can be before it has started its server. An app that
// started with only the menu bar icon has no menu yet, and is asked by macOS.
static void quit(int ms) {
    if (!NSApp.mainMenu && [NSUserDefaults.standardUserDefaults boolForKey:@"StartsWithIconOnly"]) {
        dispatch_after(dispatch_time(0, ms * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ tell(kAEQuitApplication); });
        return;
    }
    for (NSMenuItem *i in NSApp.mainMenu.itemArray.firstObject.submenu.itemArray) {
        if (![i.keyEquivalent isEqual:@"q"] || !i.target) continue;
        dispatch_after(dispatch_time(0, ms * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            [NSApp sendAction:i.action to:i.target from:i];
        });
        return;
    }
    dispatch_after(dispatch_time(0, 5 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ quit(ms); });
}

// Lists the menu that opens next, with what can't be chosen in brackets, and closes it. Then does what the item named
// `choice` does, if there is one.
static NSString *rest(NSArray<NSString *> *a) {
    return [[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "];
}
static void list_next_menu(NSString *choice) {
    __block id seen = [NSNotificationCenter.defaultCenter
        addObserverForName:NSMenuDidBeginTrackingNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *n) {
                    NSMenu *m = n.object;
                    [m update];
                    for (NSMenuItem *i in m.itemArray)
                        fprintf(g_out, i.enabled ? "%s%s\n" : "%s(%s)\n", i.state ? "* " : "  ",
                                i.separatorItem ? "-" : i.title.UTF8String);
                    fflush(g_out);
                    for (NSMenuItem *i in m.itemArray)
                        if ([i.title isEqual:choice])
                            dispatch_async(dispatch_get_main_queue(), ^{
                                [NSApp sendAction:i.action to:i.target from:i];
                            });
                    [NSNotificationCenter.defaultCenter removeObserver:seen];
                    // Whether all of it can be seen. What doesn't fit where it opens is cut off behind an arrow.
                    NSTimer *look = [NSTimer timerWithTimeInterval:0.15 repeats:NO block:^(NSTimer *t) {
                        for (NSWindow *v in NSApp.windows)
                            if (v.visible && [v isKindOfClass:NSClassFromString(@"NSPopupMenuWindow")])
                                // Its size is a point more than its window ever is.
                                fprintf(g_out, "%s\n", NSHeight(v.frame) < m.size.height - 1 ? "cut off" : "all shown");
                        fflush(g_out);
                    }];
                    [NSRunLoop.currentRunLoop addTimer:look forMode:NSEventTrackingRunLoopMode];
                    // Open for a moment, as when someone reads it, so that it takes the release of the button.
                    mouse(item().window, NSEventTypeRightMouseUp, 20, 10);
                    [m performSelector:@selector(cancelTrackingWithoutAnimation)
                            withObject:nil
                            afterDelay:0.3
                               inModes:@[NSEventTrackingRunLoopMode]];
                }];
}

static void act(NSArray<NSString *> *a) {
    NSString *c = a[0];
    NSWindow *w = window(NO), *pop = window(YES);
    double x = a.count > 1 ? a[1].doubleValue : 0, y = a.count > 2 ? a[2].doubleValue : 0;
    if ([c isEqual:@"windows"]) {
        for (NSWindow *v in NSApp.windows)
            fprintf(g_out, "%ld %s \"%s\" visible %d %.0fx%.0f at %.0f,%.0f scale %.0f%s\n", v.windowNumber,
                    NSStringFromClass(v.class).UTF8String, v.title.UTF8String, v.visible, v.frame.size.width,
                    v.frame.size.height, v.frame.origin.x, v.frame.origin.y, v.backingScaleFactor,
                    v.occlusionState & NSWindowOcclusionStateVisible ? "" : " covered");
        fprintf(g_out, "policy %ld active %d\n", NSApp.activationPolicy, NSApp.active);
    }
    if ([c isEqual:@"no-item"]) g_no_item = YES;
    if ([c isEqual:@"states"]) {
        NSArray *both = @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua];
        NSAppearanceName look = [settings().effectiveAppearance bestMatchFromAppearancesWithNames:both];
        fprintf(g_out, "hidden %d settings %s least %.0fx%.0f watches %lu\n", NSApp.hidden, look.UTF8String,
                w.contentMinSize.width, w.contentMinSize.height, (unsigned long)g_watching.count);
    }
    NSWindow *to = [a.lastObject isEqual:@"pop"] ? pop : w;
    // About has no title and no class of its own.
    if ([a.lastObject isEqual:@"about"])
        for (NSWindow *x in NSApp.windows) if (x.visible && !x.title.length && [x isKindOfClass:NSPanel.class]) to = x;
    // Before another panel opens it has to go: a panel that comes up covered doesn't draw.
    if ([c isEqual:@"back"] && [a.lastObject isEqual:@"off"]) [g_back orderOut:nil];
    else if ([c isEqual:@"back"]) backdrop(to, a.count > 2 ? a[1] : nil);
    if ([c isEqual:@"behind"] && g_quiet) {
        g_active = NO;
        backdrop(w, nil);
        [w resignKeyWindow];
        [w resignMainWindow];
    } else if ([c isEqual:@"behind"]) {
        backdrop(w, nil);
        [g_back makeKeyWindow];
        [g_back makeMainWindow];
    }
    if ([c isEqual:@"cover"]) {
        g_covered = a.count == 1;
        [g_back orderWindow:g_covered ? NSWindowAbove : NSWindowBelow relativeTo:w.windowNumber];
    }
    if ([c isEqual:@"minimise"]) {
        g_covered = YES;
        [w miniaturize:nil];
    }
    if ([c isEqual:@"cover"] || [c isEqual:@"minimise"])
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidChangeOcclusionStateNotification
                                                              object:w];
        });
    if ([c isEqual:@"key-window"] && g_quiet) {
        g_active = YES;
        [w becomeKeyWindow];
        [w becomeMainWindow];
    } else if ([c isEqual:@"key-window"]) {
        [NSApp activateIgnoringOtherApps:YES];
        [w makeKeyAndOrderFront:nil];
    }
    if ([c isEqual:@"menu"])
        choose(NSApp.mainMenu,
               [[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]);
    if ([c isEqual:@"click"]) {
        mouse(to, NSEventTypeMouseMoved, x, y);
        mouse(to, NSEventTypeLeftMouseDown, x, y);
        mouse(to, NSEventTypeLeftMouseUp, x, y);
    }
    if ([c isEqual:@"down"]) mouse(to, NSEventTypeLeftMouseDown, x, y);
    if ([c isEqual:@"up"]) mouse(to, NSEventTypeLeftMouseUp, x, y);
    if ([c isEqual:@"drag"]) mouse(to, NSEventTypeLeftMouseDragged, x, y);
    if ([c isEqual:@"move"]) mouse(to, NSEventTypeMouseMoved, x, y);
    if ([c isEqual:@"sweep"]) sweep(to, x, y, a[3].doubleValue, a[4].doubleValue, a[5].doubleValue / 1000);
    if ([c isEqual:@"scroll"]) {
        CGEventRef e = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 1, a[3].intValue);
        // Fields 51, 91 and 92 hold the window's number, which ties the event to it. Its place inside
        // the window is set apart from its place on the screen.
        for (int f = 0; f < 3; f++)
            CGEventSetIntegerValueField(e, (CGEventField[]){51, 91, 92}[f], to.windowNumber);
        void (*place)(CGEventRef, CGPoint) = dlsym(RTLD_DEFAULT, "CGEventSetWindowLocation");
        if (place) place(e, CGPointMake(x, y));
        NSEvent *wheel = [NSEvent eventWithCGEvent:e];
        fprintf(g_out, "wheel at %.0f,%.0f by %.0f\n", wheel.locationInWindow.x, wheel.locationInWindow.y,
                wheel.scrollingDeltaY);
        [NSApp postEvent:wheel atStart:NO];
        CFRelease(e);
    }
    if ([c isEqual:@"key"])
        for (int up = 0; up < 2; up++) {
            NSString *chars = [a[1] isEqual:@"tab"]      ? @"\t"
                              : [a[1] isEqual:@"space"]  ? @" "
                              : [a[1] isEqual:@"esc"]    ? @"\e"
                              : [a[1] isEqual:@"return"] ? @"\r"
                              : [a[1] isEqual:@"down"]   ? @"\uF701"
                              : [a[1] isEqual:@"up"]     ? @"\uF700"
                              : [a[1] isEqual:@"left"]   ? @"\uF702"
                              : [a[1] isEqual:@"right"]  ? @"\uF703"
                                                         : a[1];
            NSEvent *e = [NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown
                                          location:NSZeroPoint
                                     modifierFlags:([a containsObject:@"cmd"] ? NSEventModifierFlagCommand : 0) |
                                                   ([a containsObject:@"shift"] ? NSEventModifierFlagShift : 0)
                                         timestamp:NSProcessInfo.processInfo.systemUptime
                                      windowNumber:to.windowNumber
                                           context:nil
                                        characters:chars
                       charactersIgnoringModifiers:chars
                                         isARepeat:NO
                                           keyCode:(unsigned short)a[2].intValue];
            // macOS hands keys only to the window in front, which a quiet test never has.
            NSResponder *has = to.firstResponder;
            BOOL inside = settings() && [has isKindOfClass:NSView.class] && [(NSView *)has isDescendantOf:settings()];
            if (g_quiet && inside && !(e.modifierFlags & NSEventModifierFlagCommand)) [to sendEvent:e];
            else [NSApp postEvent:e atStart:NO];
        }
    if ([c isEqual:@"tray"]) {
        traced(@"tray");
        click_item(item());
    }
    if (@available(macOS 27.0, *))
        if ([c isEqual:@"real-click"]) real_click(a.count > 1 ? a[1].intValue : 60, [a.lastObject isEqual:@"eager"]);
    if ([c isEqual:@"control-press"]) press_item(NSEventTypeLeftMouseDown, NSEventModifierFlagControl);
    if ([c isEqual:@"item-menu"]) {
        list_next_menu(a.count > 1 ? rest(a) : nil);
        // The whole way that a real one takes. The button comes up over the open menu, which keeps that to itself.
        mouse(item().window, NSEventTypeRightMouseDown, 20, 10);
    }
    // What macOS tells every app when someone goes to another app or Space, told to this one only.
    NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
    g_by_check = YES;
    if ([c isEqual:@"other-space"])
        [workspace postNotificationName:NSWorkspaceActiveSpaceDidChangeNotification object:nil];
    if ([c isEqual:@"other-app"]) {
        NSRunningApplication *finder =
            [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject;
        [workspace postNotificationName:NSWorkspaceDidActivateApplicationNotification object:nil
                               userInfo:finder ? @{NSWorkspaceApplicationKey: finder} : @{}];
    }
    g_by_check = NO;
    if ([c isEqual:@"status"])
        for (NSToolbarItem *i in w.toolbar.items)
            if ([i.label isEqual:@"Status"]) fprintf(g_out, "%s\n", i.view.subviews[0].accessibilityLabel.UTF8String);
    // What the arrows on the Refresh buttons do, the window's and the panel's.
    if ([c isEqual:@"wheels"]) for (NSWindow *v in NSApp.windows) {
        NSMutableArray<NSView *> *all = [NSMutableArray arrayWithObject:v.contentView.superview ?: v.contentView ?: [NSView new]];
        for (NSUInteger n = 0; n < all.count; n++) {
            if ([all[n] isKindOfClass:NSClassFromString(@"SpringlineWheel")])
                fprintf(g_out, "%s %s\n", v == pop ? "panel" : "window", [[all[n] valueForKey:@"state"] UTF8String]);
            [all addObjectsFromArray:all[n].subviews];
        }
    }
    // Where the settings are in the window, from its left, and what has the keyboard.
    if ([c isEqual:@"beside"]) {
        NSRect f = settings() ? settings().frame : NSZeroRect;
        fprintf(g_out, "settings %.0f at %.0f of %.0f keys %s\n", f.size.width, f.origin.x, w.contentView.frame.size.width,
                NSStringFromClass(w.firstResponder.class).UTF8String);
    }
    if ([c isEqual:@"title"]) fprintf(g_out, "%s\n", item().title.UTF8String);
    if ([c isEqual:@"lit"]) lit(item().window, a.count > 1 ? a[1] : nil);
    if ([c isEqual:@"film"]) film(a[1], a[2].intValue);
    if ([c isEqual:@"film-all"]) film_all(a[1], a[2].intValue);
    if ([c isEqual:@"watch"]) watch(a[1], a[2].intValue);
    if ([c isEqual:@"icon"]) fprintf(g_out, "%s\n", item().image.template ? "panel" : "menu bar");
    if ([c isEqual:@"frames"]) fprintf(g_out, "%d\n", atomic_load(&g_frames));
    if ([c isEqual:@"alerts"]) fprintf(g_out, "%d\n", atomic_load(&g_alerts));
    if ([c isEqual:@"item"]) {
            NSStatusBarButton *button = item();
            fprintf(g_out, "%.1f wide, tooltip \"%s\", read out as \"%s\"\n", NSWidth(button.bounds),
                    button.toolTip.UTF8String, button.accessibilityLabel.UTF8String);
            if (a.count < 3) return;
            // On nothing, as it would lie on a menu bar of that look.
            NSAppearance *kept = button.appearance;
            BOOL dark = [a[2] isEqual:@"dark"];
            button.appearance = [NSAppearance
                appearanceNamed:dark ? NSAppearanceNameVibrantDark : NSAppearanceNameVibrantLight];
            NSInteger wide = (NSInteger)ceil(NSWidth(button.bounds) * 2);
            NSInteger high = (NSInteger)ceil(NSHeight(button.bounds) * 2);
            NSBitmapImageRep *into = [[NSBitmapImageRep alloc]
                initWithBitmapDataPlanes:NULL pixelsWide:wide pixelsHigh:high bitsPerSample:8 samplesPerPixel:4
                                hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0
                            bitsPerPixel:0];
            into.size = button.bounds.size;
            [button cacheDisplayInRect:button.bounds toBitmapImageRep:into];
            button.appearance = kept;
            NSData *png = [into representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            [png writeToFile:a[1] atomically:YES];
    }
    if ([c isEqual:@"shot"]) {
        // Only our own two windows go into the picture.
        FromArray shot = (FromArray)dlsym(RTLD_DEFAULT, "CGWindowListCreateImageFromArray");
        const void *ids[2] = {(void *)(uintptr_t)to.windowNumber, (void *)(uintptr_t)g_back.windowNumber};
        CFArrayRef list = CFArrayCreate(NULL, ids, g_back.visible ? 2 : 1, NULL);
        NSRect f = NSInsetRect(to.frame, g_back.visible ? -24 : 0, g_back.visible ? -24 : 0);
        CGRect at = CGRectMake(f.origin.x, NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(f),
                               f.size.width, f.size.height);
        CGImageRef image = shot && to ? shot(at, list, 8) : NULL;
        CFRelease(list);
        if (!image) {
            fprintf(g_out, "no picture\n");
            return;
        }
        NSData *png =
            [[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG
                                                                           properties:@{}];
        fprintf(g_out, "%zux%zu %d\n", CGImageGetWidth(image), CGImageGetHeight(image),
                [png writeToFile:a[1] atomically:YES]);
        CGImageRelease(image);
    }
    static NSMutableArray<NSPasteboardItem *> *kept;
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    if ([c isEqual:@"keep-clip"]) {
        kept = [NSMutableArray new];
        for (NSPasteboardItem *i in board.pasteboardItems) {
            NSPasteboardItem *copy = [NSPasteboardItem new];
            for (NSPasteboardType t in i.types) {
                NSData *d = [i dataForType:t];
                if (d) [copy setData:d forType:t];
            }
            [kept addObject:copy];
        }
    }
    if ([c isEqual:@"put-clip"] && kept) {
        [board clearContents];
        if (kept.count) [board writeObjects:kept];
        kept = nil;
    }
    if ([c isEqual:@"set-clip"]) {
        [board clearContents];
        [board setString:[[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]
                 forType:NSPasteboardTypeString];
    }
    if ([c isEqual:@"clip"]) {
        NSString *t = [board stringForType:NSPasteboardTypeString];
        fprintf(g_out, "%lu characters, first line \"%s\"\n", t.length,
                [t componentsSeparatedByString:@"\n"].firstObject.UTF8String);
    }
    if ([c isEqual:@"notes"]) {
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        [UNUserNotificationCenter.currentNotificationCenter
            getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *n) {
                fprintf(g_out, "notifications: %s\n",
                        n.authorizationStatus == UNAuthorizationStatusNotDetermined ? "not asked yet"
                        : n.authorizationStatus == UNAuthorizationStatusDenied      ? "refused"
                                                                                    : "allowed");
                dispatch_semaphore_signal(done);
            }];
        dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
    }
    if ([c isEqual:@"size"]) {
        NSRect f = w.frame;
        f.origin.y += f.size.height - y;
        f.size = NSMakeSize(x, y);
        f.origin.x = MAX(0, MIN(f.origin.x, NSWidth(NSScreen.screens.firstObject.frame) - x - 30));
        [w setFrame:f display:YES];
    }
    if ([c isEqual:@"views"]) {
        fprintf(g_out, "style %lx opaque %d toolbar %s titlebar %d bg %s\n", (unsigned long)w.styleMask,
                w.opaque, w.toolbar.description.UTF8String ?: "-", w.titlebarAppearsTransparent,
                w.backgroundColor.description.UTF8String);
        list(w.contentView.superview, 0);
        for (NSMenuItem *i in NSApp.mainMenu.itemArray) {
            fprintf(g_out, "menu %s:", i.submenu.title.UTF8String);
            for (NSMenuItem *j in i.submenu.itemArray)
                fprintf(g_out, " %s[%s]", j.title.UTF8String, j.keyEquivalent.UTF8String);
            fprintf(g_out, "\n");
        }
    }
    if ([c isEqual:@"menus"])
        for (NSMenuItem *i in NSApp.mainMenu.itemArray) {
            [i.submenu update];
            fprintf(g_out, "%s:", i.submenu.title.UTF8String);
            for (NSMenuItem *j in i.submenu.itemArray)
                fprintf(g_out, " %s%s[%lx %s]%s", j.state ? "*" : "",
                        j.separatorItem ? "|" : j.title.UTF8String,
                        (unsigned long)j.keyEquivalentModifierMask >> 16, j.keyEquivalent.UTF8String,
                        j.enabled ? "" : "-");
            fprintf(g_out, "\n");
        }
    if ([c isEqual:@"tree"]) walk([a.lastObject isEqual:@"settings"] ? settings() :
                                        a.count > 1 && [a[1] isEqual:@"all"] ? to : to.contentView, 0, nil);
    if ([c isEqual:@"use"]) {
        NSString *label = [[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "];
        BOOL used = settings() && use(settings(), label);
        for (NSToolbarItem *i in window(NO).toolbar.items) {
            if (used) break;
            used = i.view ? use(i.view, label) : i.enabled && [i.label isEqual:label] && [NSApp sendAction:i.action to:i.target from:i];
        }
        if (!used) fprintf(g_out, "no control named %s\n", label.UTF8String);
    }
    if ([c isEqual:@"ghost"]) ghost(to);
    if ([c isEqual:@"trace"]) { g_trace = YES; traced(@"on"); }
    if ([c isEqual:@"pictures"]) @autoreleasepool {
        @synchronized(g_pictures) { fprintf(g_out, "%lu\n", (unsigned long)g_pictures.allObjects.count); }
    }
    if ([c isEqual:@"type"]) {
        NSTextView *field = (NSTextView *)to.firstResponder;
        if ([field isKindOfClass:NSTextView.class]) {
            [field selectAll:nil];
            [field insertText:[[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]
                replacementRange:field.selectedRange];
            [field doCommandBySelector:@selector(insertNewline:)];
        } else fprintf(g_out, "no field has the keyboard, but %s\n", field.className.UTF8String);
    }
    if ([c isEqual:@"press"]) g_pressed = NO;
    if ([c isEqual:@"press"])
        walk(to.contentView, 0,
             [[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]);
    // Opens a pull-down menu in the page by a click there, lists it and makes the choice, or closes it.
    if ([c isEqual:@"pull"]) {
        list_next_menu(a.count > 3 ? [[a subarrayWithRange:NSMakeRange(3, a.count - 3)] componentsJoinedByString:@" "] : nil);
        mouse(to, NSEventTypeLeftMouseDown, x, y);
        mouse(to, NSEventTypeLeftMouseUp, x, y);
    }
    // Opens the menu of the right button, lists it and closes it.
    if ([c isEqual:@"right"]) {
        list_next_menu(nil);
        mouse(to, NSEventTypeRightMouseDown, x, y);
    }
    if ([c isEqual:@"wish"]) {
        g_wish[a[1]] = @(a.count < 3 || ![a[2] isEqual:@"off"]);
        [NSWorkspace.sharedWorkspace.notificationCenter
            postNotificationName:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification
                          object:NSWorkspace.sharedWorkspace];
    }
    if ([c isEqual:@"front-app"])
        fprintf(g_out, "%s\n", NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.UTF8String);
    if ([c isEqual:@"full"]) [w toggleFullScreen:nil];
    if ([c isEqual:@"close"]) [to performClose:nil];
    // Ends the panel that asks where a file goes as Save does. macOS lets no program press its buttons.
    if ([c isEqual:@"save"] && a.count == 2 && [w.attachedSheet isKindOfClass:NSSavePanel.class]) {
        NSSavePanel *panel = (NSSavePanel *)w.attachedSheet;
        // The panel's own answer would be the folder that this person saved to last.
        NSURL *file = [[NSURL fileURLWithPath:a[1] isDirectory:YES] URLByAppendingPathComponent:panel.nameFieldStringValue];
        Method m = class_getInstanceMethod(panel.class, @selector(URL));
        method_setImplementation(m, imp_implementationWithBlock(^NSURL *(NSSavePanel *p) { return file; }));
        [w endSheet:panel returnCode:NSModalResponseOK];
    }
    // As on a screen with room for a window of this height only.
    if ([c isEqual:@"low"]) {
        if (!g_low) {
            Method m = class_getInstanceMethod(NSScreen.class, @selector(visibleFrame));
            NSRect (*real)(id, SEL) = (NSRect (*)(id, SEL))method_getImplementation(m);
            method_setImplementation(m, imp_implementationWithBlock(^NSRect(NSScreen *s) {
                NSRect r = real(s, @selector(visibleFrame));
                r.origin.y = NSMaxY(r) - MIN(g_low, NSHeight(r));
                r.size.height = MIN(g_low, NSHeight(r));
                return r;
            }));
        }
        g_low = x;
    }
    if ([c isEqual:@"app-menu"])
        for (NSMenuItem *i in NSApp.mainMenu.itemArray.firstObject.submenu.itemArray)
            fprintf(g_out, "%s\n", i.title.UTF8String);
    // The Dock's Quit, and logging out.
    if ([c isEqual:@"quit-event"]) tell(kAEQuitApplication);
    // Someone opens the app although it runs.
    if ([c isEqual:@"front"]) tell(kAEReopenApplication);
    // It came to the front in any other way.
    if ([c isEqual:@"active"])
        [NSNotificationCenter.defaultCenter postNotificationName:NSApplicationDidBecomeActiveNotification
                                                          object:NSApp];
    if ([c isEqual:@"quit"]) quit(a.count > 1 ? a[1].intValue : 0);
    if ([c isEqual:@"dark"] || [c isEqual:@"light"] || [c isEqual:@"auto"]) {
        g_system = [c isEqual:@"dark"]    ? [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]
                   : [c isEqual:@"light"] ? [NSAppearance appearanceNamed:NSAppearanceNameAqua]
                                          : nil;
        NSApp.appearance = nil;
    }
}

// Whether any window has a figure in it yet.
static BOOL has_figure(id e, int depth) {
    if (depth > 24) return NO;
    NSString *label = [e respondsToSelector:@selector(accessibilityLabel)] ? [e accessibilityLabel] : nil;
    id value = [e respondsToSelector:@selector(accessibilityValue)] ? [e accessibilityValue] : nil;
    if ([label containsString:@"%"] || [[value description] containsString:@"%"]) return YES;
    if ([e respondsToSelector:@selector(accessibilityChildren)])
        for (id c in [e accessibilityChildren])
            if (has_figure(c, depth + 1)) return YES;
    return NO;
}

// Tells when macOS made this program, and when the main window has its first figure.
static void trace_start(void) {
    struct kinfo_proc me;
    size_t size = sizeof me;
    int name[] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    if (sysctl(name, 4, &me, &size, NULL, 0)) return;
    struct timeval made = me.kp_proc.p_starttime;
    g_trace = YES;
    fprintf(stderr, "trace %.3f made\n",
            CACurrentMediaTime() - (NSDate.date.timeIntervalSince1970 - made.tv_sec - made.tv_usec / 1e6));
    [NSTimer scheduledTimerWithTimeInterval:0.01 repeats:YES block:^(NSTimer *t) {
        for (NSWindow *w in NSApp.windows)
            if (w.visible && w.styleMask & NSWindowStyleMaskTitled && has_figure(w.contentView, 0)) {
                traced(@"figures");
                [t invalidate];
                return;
            }
    }];
}

__attribute__((constructor)) static void start(void) {
    const char *path = getenv("SPRINGLINE_DRIVE");
    unsetenv("DYLD_INSERT_LIBRARIES");
    if (!path) return;
    NSString *fifo = @(path);
    g_quiet = !getenv("SPRINGLINE_FRONT");
    if (g_quiet) quiet();
    count_frames();
    if (getenv("SPRINGLINE_TRACE")) trace_start();
    mark_item();
    wishes();
    no_alerts();
    watched();
    g_out = fopen([fifo stringByAppendingString:@".out"].fileSystemRepresentation, "w");
    [NSThread detachNewThreadWithBlock:^{
        // Plain reads: a waiting FILE holds a lock that the app's exit needs.
        int in = open(fifo.fileSystemRepresentation, O_RDWR);
        char line[1024];
        for (size_t n = 0; read(in, line + n, 1) == 1;) {
            if (line[n] != '\n' && n < sizeof line - 2) {
                n++;
                continue;
            }
            line[n] = 0;
            n = 0;
            NSString *s = @(line);
            if (!s.length) continue;
            dispatch_sync(dispatch_get_main_queue(), ^{
                act([s componentsSeparatedByString:@" "]);
                fprintf(g_out, ".\n");
                fflush(g_out);
            });
        }
    }];
}
