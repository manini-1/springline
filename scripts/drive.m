// Drives the real app from inside its own process, for checking it: clicks, keys and pictures of its
// own windows. Loaded only by scripts/drive.sh. The app never loads it by itself.
//
// Reads one command a line from the file HEADROOM_DRIVE (a FIFO) and answers in HEADROOM_DRIVE.out:
//   windows | click X Y | move X Y | scroll X Y DY | key CHARS CODE [cmd] | tray | shot FILE [pop]
//   size W H | tree | press LABEL | close | front | quit | dark | light | auto | title | notes
//   keep-clip | set-clip TEXT | clip | put-clip
#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <unistd.h>

typedef CGImageRef (*Shot)(CGRect, uint32_t, uint32_t, uint32_t);
static FILE *g_out;

static NSWindow *window(BOOL pop) {
    for (NSWindow *w in NSApp.windows) {
        if ([NSStringFromClass(w.class) hasPrefix:@"NSStatusBar"]) continue;
        BOOL panel = [w isKindOfClass:NSPanel.class];
        if (panel == pop && [w.title hasPrefix:@"Headroom"]) return w;
    }
    return nil;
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

static void act(NSArray<NSString *> *a) {
    NSString *c = a[0];
    NSWindow *w = window(NO), *pop = window(YES);
    double x = a.count > 1 ? a[1].doubleValue : 0, y = a.count > 2 ? a[2].doubleValue : 0;
    if ([c isEqual:@"windows"]) {
        for (NSWindow *v in NSApp.windows) fprintf(g_out, "%ld %s \"%s\" visible %d %.0fx%.0f at %.0f,%.0f scale %.0f\n", v.windowNumber, NSStringFromClass(v.class).UTF8String, v.title.UTF8String, v.visible, v.frame.size.width, v.frame.size.height, v.frame.origin.x, v.frame.origin.y, v.backingScaleFactor);
        fprintf(g_out, "policy %ld active %d\n", NSApp.activationPolicy, NSApp.active);
    }
    NSWindow *to = [a.lastObject isEqual:@"pop"] ? pop : w;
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
        Shot shot = (Shot)dlsym(RTLD_DEFAULT, "CGWindowListCreateImage");
        CGImageRef image = shot ? shot(CGRectNull, 8, (uint32_t)to.windowNumber, 1 | 8) : NULL;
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
    if ([c isEqual:@"tree"]) walk(to.contentView, 0, nil);
    if ([c isEqual:@"press"]) walk(to.contentView, 0, [[a subarrayWithRange:NSMakeRange(1, a.count - 1)] componentsJoinedByString:@" "]);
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
