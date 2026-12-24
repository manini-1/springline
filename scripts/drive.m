// Drives the real app from inside its own process, for checking it: clicks, keys and pictures of its
// own windows. Loaded only by scripts/drive.sh. The app never loads it by itself.
//
// Reads one command a line from the file HEADROOM_DRIVE (a FIFO) and answers in HEADROOM_DRIVE.out:
//   windows | click X Y | move X Y | scroll X Y DY | key CHARS CODE [cmd] | tray | shot FILE [pop]
//   size W H | tree | press LABEL | close | front | quit | dark | light | auto | title | notes
//   back [pop|settings] | behind | key-window | menu TITLE | menus | right X Y | full | keep-clip | set-clip TEXT | clip | put-clip
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <UserNotifications/UserNotifications.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <unistd.h>

typedef CGImageRef (*FromArray)(CGRect, CFArrayRef, uint32_t);
static FILE *g_out;

static NSWindow *g_back;

// Blood's windows hold its drawing view. The main one is no panel.
static NSWindow *window(BOOL pop) {
    // A closed panel can linger in the list, so one that shows goes first.
    NSWindow *found = nil;
    for (NSWindow *w in NSApp.windows) for (NSView *v in w.contentView.subviews)
        if ([NSStringFromClass(v.class) hasPrefix:@"UiMetal"] && [w isKindOfClass:NSPanel.class] == pop && (!found || (w.visible && !found.visible))) found = w;
    return found;
}

static NSWindow *settings(void) {
    for (NSWindow *w in NSApp.windows) if ([w.title isEqual:@"Headroom Settings"]) return w;
    return nil;
}

@interface Backdrop : NSWindow
@end
@implementation Backdrop
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
@end

// A plain window of our own right behind another one, so that see-through materials show it and
// never what else is on the screen.
static void backdrop(NSWindow *w) {
    NSRect f = NSInsetRect(w.frame, -40, -40);
    if (!g_back) {
        g_back = [[Backdrop alloc] initWithContentRect:f styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        g_back.releasedWhenClosed = NO;
        g_back.title = @"Backdrop";
        CAGradientLayer *g = [CAGradientLayer layer];
        g.colors = @[(id)[NSColor colorWithSRGBRed:0.36 green:0.47 blue:0.62 alpha:1].CGColor, (id)[NSColor colorWithSRGBRed:0.62 green:0.55 blue:0.62 alpha:1].CGColor];
        g_back.contentView.layer = g;
        g_back.contentView.wantsLayer = YES;
    }
    [g_back setFrame:f display:YES];
    g_back.level = w.level;
    [g_back orderWindow:NSWindowBelow relativeTo:w.windowNumber];
}

static void mouse(NSWindow *w, NSEventType type, double x, double y) {
    NSPoint p = NSMakePoint(x, w.contentView.frame.size.height - y);
    NSEvent *e = [NSEvent mouseEventWithType:type location:p modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    [NSApp postEvent:e atStart:NO];
}

static void walk(id e, int depth, NSString *press) {
    if (depth > 24) return;
    NSString *label = [e respondsToSelector:@selector(accessibilityLabel)] ? [e accessibilityLabel] : nil;
    if (!label.length && [e respondsToSelector:@selector(accessibilityTitle)]) label = [e accessibilityTitle];
    id value = [e respondsToSelector:@selector(accessibilityValue)] ? [e accessibilityValue] : nil;
    NSString *role = [e respondsToSelector:@selector(accessibilityRole)] ? [e accessibilityRole] : nil;
    if (press) {
        if ([label isEqualToString:press] && [e respondsToSelector:@selector(accessibilityPerformPress)]) { fprintf(g_out, "pressed %d\n", [e accessibilityPerformPress]); return; }
    } else if (label.length || value) {
        NSRect f = [e respondsToSelector:@selector(accessibilityFrame)] ? [e accessibilityFrame] : NSZeroRect;
        fprintf(g_out, "%*s%s \"%s\" =%s (%.0f,%.0f %.0fx%.0f)\n", depth * 2, "", role.UTF8String ?: "-", label.UTF8String ?: "", value ? [value description].UTF8String : "", f.origin.x, f.origin.y, f.size.width, f.size.height);
    }
    if ([e respondsToSelector:@selector(accessibilityChildren)]) for (id c in [e accessibilityChildren]) walk(c, depth + 1, press);
}

static void list(NSView *v, int depth) {
    fprintf(g_out, "%*s%s %.0f,%.0f %.0fx%.0f hidden %d%s\n", depth * 2, "", NSStringFromClass(v.class).UTF8String, v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height, v.hidden, v.layer.opaque ? " opaque" : "");
    if (depth < 9) for (NSView *c in v.subviews) list(c, depth + 1);
}

static void act(NSArray<NSString *> *a) {
    NSString *c = a[0];
    NSWindow *w = window(NO), *pop = window(YES);
    double x = a.count > 1 ? a[1].doubleValue : 0, y = a.count > 2 ? a[2].doubleValue : 0;
    if ([c isEqual:@"windows"]) {
        for (NSWindow *v in NSApp.windows) fprintf(g_out, "%ld %s \"%s\" visible %d %.0fx%.0f at %.0f,%.0f scale %.0f\n", v.windowNumber, NSStringFromClass(v.class).UTF8String, v.title.UTF8String, v.visible, v.frame.size.width, v.frame.size.height, v.frame.origin.x, v.frame.origin.y, v.backingScaleFactor);
        fprintf(g_out, "policy %ld active %d\n", NSApp.activationPolicy, NSApp.active);
    }
    NSWindow *to = [a.lastObject isEqual:@"pop"] ? pop : [a.lastObject isEqual:@"settings"] ? settings() : w;
    if ([c isEqual:@"back"]) backdrop(to);
    if ([c isEqual:@"behind"]) { backdrop(w); [g_back makeKeyWindow]; [g_back makeMainWindow]; }
    if ([c isEqual:@"key-window"]) { [NSApp activateIgnoringOtherApps:YES]; [w makeKeyAndOrderFront:nil]; }
    if ([c isEqual:@"menu"]) for (NSMenuItem *i in NSApp.mainMenu.itemArray) if ([i.submenu update], 1) for (NSMenuItem *j in i.submenu.itemArray) if ([j.title isEqual:[[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]]) [NSApp sendAction:j.action to:j.target from:j];
    if ([c isEqual:@"click"]) { mouse(to, NSEventTypeMouseMoved, x, y); mouse(to, NSEventTypeLeftMouseDown, x, y); mouse(to, NSEventTypeLeftMouseUp, x, y); }
    if ([c isEqual:@"move"]) mouse(to, NSEventTypeMouseMoved, x, y);
    if ([c isEqual:@"scroll"]) {
        CGEventRef e = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 1, a[3].intValue);
        // Fields 51, 91 and 92 hold the window's number, which ties the event to it. Its place inside
        // the window is set apart from its place on the screen.
        for (int f = 0; f < 3; f++) CGEventSetIntegerValueField(e, (CGEventField[]){51, 91, 92}[f], w.windowNumber);
        void (*place)(CGEventRef, CGPoint) = dlsym(RTLD_DEFAULT, "CGEventSetWindowLocation");
        if (place) place(e, CGPointMake(x, y));
        NSEvent *wheel = [NSEvent eventWithCGEvent:e];
        fprintf(g_out, "wheel at %.0f,%.0f by %.0f\n", wheel.locationInWindow.x, wheel.locationInWindow.y, wheel.scrollingDeltaY);
        [NSApp postEvent:wheel atStart:NO];
        CFRelease(e);
    }
    if ([c isEqual:@"key"]) for (int up = 0; up < 2; up++) {
        NSString *chars = [a[1] isEqual:@"tab"] ? @"\t" : [a[1] isEqual:@"space"] ? @" " : [a[1] isEqual:@"esc"] ? @"\e" : [a[1] isEqual:@"return"] ? @"\r" : a[1];
        NSEvent *e = [NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint modifierFlags:[a containsObject:@"cmd"] ? NSEventModifierFlagCommand : 0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:to.windowNumber context:nil characters:chars charactersIgnoringModifiers:chars isARepeat:NO keyCode:(unsigned short)a[2].intValue];
        [NSApp postEvent:e atStart:NO];
    }
    if ([c isEqual:@"tray"] || [c isEqual:@"title"]) for (NSWindow *v in NSApp.windows) if ([NSStringFromClass(v.class) hasPrefix:@"NSStatusBar"]) {
        NSView *b = v.contentView;
        while (b && ![b isKindOfClass:NSStatusBarButton.class]) b = b.subviews.firstObject;
        if ([c isEqual:@"title"]) fprintf(g_out, "%s\n", ((NSStatusBarButton *)b).title.UTF8String); else [(NSStatusBarButton *)b performClick:nil];
    }
    if ([c isEqual:@"shot"]) {
        // Only our own two windows go into the picture.
        FromArray shot = (FromArray)dlsym(RTLD_DEFAULT, "CGWindowListCreateImageFromArray");
        const void *ids[2] = {(void *)(uintptr_t)to.windowNumber, (void *)(uintptr_t)g_back.windowNumber};
        CFArrayRef list = CFArrayCreate(NULL, ids, g_back.visible ? 2 : 1, NULL);
        NSRect f = NSInsetRect(to.frame, g_back.visible ? -24 : 0, g_back.visible ? -24 : 0);
        CGRect at = CGRectMake(f.origin.x, NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(f), f.size.width, f.size.height);
        CGImageRef image = shot && to ? shot(at, list, 8) : NULL;
        CFRelease(list);
        if (!image) { fprintf(g_out, "no picture\n"); return; }
        NSData *png = [[[NSBitmapImageRep alloc] initWithCGImage:image] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        fprintf(g_out, "%zux%zu %d\n", CGImageGetWidth(image), CGImageGetHeight(image), [png writeToFile:a[1] atomically:YES]);
        CGImageRelease(image);
    }
    static NSMutableArray<NSPasteboardItem *> *kept;
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    if ([c isEqual:@"keep-clip"]) {
        kept = [NSMutableArray new];
        for (NSPasteboardItem *i in board.pasteboardItems) {
            NSPasteboardItem *copy = [NSPasteboardItem new];
            for (NSPasteboardType t in i.types) { NSData *d = [i dataForType:t]; if (d) [copy setData:d forType:t]; }
            [kept addObject:copy];
        }
    }
    if ([c isEqual:@"put-clip"] && kept) { [board clearContents]; if (kept.count) [board writeObjects:kept]; kept = nil; }
    if ([c isEqual:@"set-clip"]) { [board clearContents]; [board setString:[[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "] forType:NSPasteboardTypeString]; }
    if ([c isEqual:@"clip"]) { NSString *t = [board stringForType:NSPasteboardTypeString]; fprintf(g_out, "%lu characters, first line \"%s\"\n", t.length, [t componentsSeparatedByString:@"\n"].firstObject.UTF8String); }
    if ([c isEqual:@"notes"]) {
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        [UNUserNotificationCenter.currentNotificationCenter getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *n) {
            fprintf(g_out, "notifications: %s\n", n.authorizationStatus == UNAuthorizationStatusNotDetermined ? "not asked yet" : n.authorizationStatus == UNAuthorizationStatusDenied ? "refused" : "allowed");
            dispatch_semaphore_signal(done);
        }];
        dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
    }
    if ([c isEqual:@"size"]) { NSRect f = w.frame; f.origin.y += f.size.height - y; f.size = NSMakeSize(x, y); [w setFrame:f display:YES]; }
    if ([c isEqual:@"views"]) {
        fprintf(g_out, "style %lx opaque %d toolbar %s titlebar %d bg %s\n", (unsigned long)w.styleMask, w.opaque, w.toolbar.description.UTF8String ?: "-", w.titlebarAppearsTransparent, w.backgroundColor.description.UTF8String);
        list(w.contentView.superview, 0);
        for (NSMenuItem *i in NSApp.mainMenu.itemArray) { fprintf(g_out, "menu %s:", i.submenu.title.UTF8String); for (NSMenuItem *j in i.submenu.itemArray) fprintf(g_out, " %s[%s]", j.title.UTF8String, j.keyEquivalent.UTF8String); fprintf(g_out, "\n"); }
    }
    if ([c isEqual:@"menus"]) for (NSMenuItem *i in NSApp.mainMenu.itemArray) { [i.submenu update]; fprintf(g_out, "%s:", i.submenu.title.UTF8String); for (NSMenuItem *j in i.submenu.itemArray) fprintf(g_out, " %s%s[%lx %s]%s", j.state ? "*" : "", j.separatorItem ? "|" : j.title.UTF8String, (unsigned long)j.keyEquivalentModifierMask >> 16, j.keyEquivalent.UTF8String, j.enabled ? "" : "-"); fprintf(g_out, "\n"); }
    if ([c isEqual:@"tree"]) walk(to.contentView, 0, nil);
    if ([c isEqual:@"press"]) walk(to.contentView, 0, [[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]);
    // Opens the menu of the right button, lists it and closes it.
    if ([c isEqual:@"right"]) {
        __block id seen = [NSNotificationCenter.defaultCenter addObserverForName:NSMenuDidBeginTrackingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            NSMenu *m = n.object;
            for (NSMenuItem *i in m.itemArray) fprintf(g_out, "%s%s\n", i.state ? "* " : "  ", i.separatorItem ? "-" : i.title.UTF8String);
            [NSNotificationCenter.defaultCenter removeObserver:seen];
            [m performSelector:@selector(cancelTrackingWithoutAnimation) withObject:nil afterDelay:0 inModes:@[NSEventTrackingRunLoopMode]];
        }];
        mouse(to, NSEventTypeRightMouseDown, x, y);
    }
    if ([c isEqual:@"full"]) [w toggleFullScreen:nil];
    if ([c isEqual:@"close"]) [w performClose:nil];
    if ([c isEqual:@"front"]) [NSNotificationCenter.defaultCenter postNotificationName:NSApplicationDidBecomeActiveNotification object:NSApp];
    if ([c isEqual:@"quit"]) for (NSMenuItem *i in NSApp.mainMenu.itemArray.firstObject.submenu.itemArray) if ([i.keyEquivalent isEqual:@"q"]) [NSApp sendAction:i.action to:i.target from:i];
    if ([c isEqual:@"dark"]) NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    if ([c isEqual:@"light"]) NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    if ([c isEqual:@"auto"]) NSApp.appearance = nil;
}

__attribute__((constructor)) static void start(void) {
    const char *path = getenv("HEADROOM_DRIVE");
    unsetenv("DYLD_INSERT_LIBRARIES");
    if (!path) return;
    NSString *fifo = @(path);
    g_out = fopen([fifo stringByAppendingString:@".out"].fileSystemRepresentation, "w");
    [NSThread detachNewThreadWithBlock:^{
        // Plain reads: a waiting FILE holds a lock that the app's exit needs.
        int in = open(fifo.fileSystemRepresentation, O_RDWR);
        char line[1024];
        for (size_t n = 0; read(in, line + n, 1) == 1;) {
            if (line[n] != '\n' && n < sizeof line - 2) { n++; continue; }
            line[n] = 0;
            n = 0;
            NSString *s = @(line);
            if (!s.length) continue;
            dispatch_sync(dispatch_get_main_queue(), ^{ act([s componentsSeparatedByString:@" "]); fprintf(g_out, ".\n"); fflush(g_out); });
        }
    }];
}
