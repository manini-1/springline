// The menus in the menu bar and the one of the right mouse button. Each choice has its
// command as its tag, and a tick while the app says that it holds.
#import "shared.h"

@interface HeadroomMenus ()
@property NSMenuItem *modesEnd; // the line after the two ways to show the limits
@end

@implementation HeadroomMenus
+ (HeadroomMenus *)shared {
    static HeadroomMenus *one;
    if (!one) one = [HeadroomMenus new];
    return one;
}

- (NSMenuItem *)item:(NSString *)title action:(SEL)action key:(NSString *)key {
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    i.target = self;
    return i;
}

- (NSMenuItem *)choice:(NSString *)title does:(HeadroomCommand)command {
    NSMenuItem *i = [self item:title action:@selector(choose:) key:@""];
    i.tag = command;
    return i;
}

- (NSMenuItem *)page:(NSString *)title key:(NSString *)key does:(HeadroomCommand)command {
    NSMenuItem *i = [self choice:title does:command];
    i.keyEquivalent = key;
    return i;
}

- (NSArray<NSMenuItem *> *)modes {
    return @[[self choice:HeadroomAmountsMode() does:HeadroomModeUsed], [self choice:@"Will It Last" does:HeadroomModeLast]];
}

- (NSArray<NSMenuItem *> *)views {
    return @[[self choice:@"As Lines" does:HeadroomViewLines], [self choice:@"As Bars" does:HeadroomViewBars],
             [self choice:@"As Table" does:HeadroomViewTable], [self choice:@"Count Cache Reads" does:HeadroomCache]];
}

// On an agent's own page there is only one agent.
- (NSMenu *)groups { return [self groupsOf:HeadroomIs(@"agent", @"")]; }
- (NSMenu *)groupsOf:(BOOL)agents {
    NSMenu *m = [NSMenu new];
    if (agents) [m addItem:[self choice:@"By Agent" does:HeadroomByAgent]];
    [m addItem:[self choice:@"By Model" does:HeadroomByModel]];
    [m addItem:[self choice:@"By Project" does:HeadroomByProject]];
    // The Tokens page can tell what the tokens were too.
    if (agents) [m addItem:[self choice:@"By Kind" does:HeadroomByKind]];
    return m;
}

// What the Tokens page counts.
- (NSMenu *)units {
    NSMenu *m = [NSMenu new];
    [m addItem:[self choice:@"Tokens" does:HeadroomUnitTokens]];
    [m addItem:[self choice:@"Cost" does:HeadroomUnitCost]];
    [m addItem:[self choice:@"Sessions" does:HeadroomUnitSessions]];
    [m addItem:[self choice:@"Replies" does:HeadroomUnitReplies]];
    return m;
}

// How many days it shows.
- (NSMenu *)periods {
    NSMenu *m = [NSMenu new];
    [m addItem:[self choice:@"Day" does:HeadroomDay]];
    [m addItem:[self choice:@"7 Days" does:HeadroomWeek]];
    [m addItem:[self choice:@"30 Days" does:HeadroomMonth]];
    [m addItem:[self choice:@"Year" does:HeadroomYear]];
    return m;
}

- (NSMenuItem *)checks {
    NSMenuItem *all = [[NSMenuItem alloc] initWithTitle:@"Check Limits" action:nil keyEquivalent:@""];
    all.submenu = [NSMenu new];
    all.submenu.delegate = self;
    return all;
}

// The menus are there before the app has told what there is to choose from.
- (void)menuNeedsUpdate:(NSMenu *)menu {
    if (menu.numberOfItems) return;
    for (NSArray<NSString *> *choice in HeadroomValue(@"checks")) {
        NSMenuItem *i = [self item:choice[1] action:@selector(check:) key:@""];
        i.representedObject = choice[0];
        [menu addItem:i];
    }
}

- (void)check:(NSMenuItem *)item { HeadroomDoWith(HeadroomCheckEvery, item.representedObject ?: @""); }
- (void)choose:(NSMenuItem *)item { HeadroomDo(item.tag); }
- (void)refresh:(id)sender { HeadroomDo(HeadroomRefreshHere()); }
- (void)settings:(id)sender {
    BOOL seen = HeadroomYes(@"settings_open") && HeadroomWindow().keyWindow;
    HeadroomDo(seen ? HeadroomCloseSettings : HeadroomOpenSettings);
}

- (void)about:(id)sender {
    NSMutableParagraphStyle *middle = [NSMutableParagraphStyle new];
    middle.alignment = NSTextAlignmentCenter;
    NSString *words = @"What is left on every AI plan, and where your tokens go. "
                       "Nothing leaves this Mac but the questions to your own agents.";
    NSAttributedString *credits = [[NSAttributedString alloc] initWithString:words attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:11],
        NSForegroundColorAttributeName: NSColor.secondaryLabelColor,
        NSParagraphStyleAttributeName: middle,
    }];
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp orderFrontStandardAboutPanelWithOptions:@{NSAboutPanelOptionCredits: credits}];
}

static NSString *refresh_words(void) {
    switch (HeadroomRefreshHere()) {
        case HeadroomRefreshTokens: return @"Refresh Tokens";
        case HeadroomRefreshBoth: return @"Refresh Limits and Tokens";
        default: return @"Refresh Limits";
    }
}

- (BOOL)validateMenuItem:(NSMenuItem *)i {
    if (i.action == @selector(choose:)) {
        // A look that shows its limits in one way only has no use for these two and the line after them.
        if (i.tag == HeadroomModeUsed || i.tag == HeadroomModeLast) i.hidden = HeadroomIs(@"mode", @"");
        if (i.tag == HeadroomModeUsed) i.title = HeadroomAmountsMode();
        if (i.tag == HeadroomModeLast) self.modesEnd.hidden = i.hidden;
        // Agents is a place in the settings, not a page that shows instead of another.
        i.state = i.tag != HeadroomOpenAgents && HeadroomHolds(i.tag) ? NSControlStateValueOn : NSControlStateValueOff;
        // The Tokens page, as it is in the window.
        if (i.tag == HeadroomExport) {
            BOOL shows = HeadroomIs(@"screen", @"tokens") && HeadroomIs(@"agent", @"");
            return HeadroomWindow() && shows && !HeadroomYes(@"first");
        }
        if (i.tag == HeadroomBack) return !HeadroomIs(@"agent", @"");
        // Sessions and replies are of no kind.
        if (i.tag == HeadroomByKind && (HeadroomIs(@"unit", @"sessions") || HeadroomIs(@"unit", @"replies"))) return NO;
        if (i.tag == HeadroomByAgent || i.tag == HeadroomByKind) return HeadroomIs(@"agent", @"");
        if (i.tag == HeadroomByProject && HeadroomYes(@"only_models")) return NO;
        // What tokens cost always has the cache reads in it.
        if (i.tag == HeadroomCache && HeadroomIs(@"agent", @"") && HeadroomIs(@"screen", @"tokens") &&
            HeadroomIs(@"unit", @"cost")) return NO;
        // An agent's own page has bars and the table, and a single day has no table.
        if (i.tag == HeadroomViewLines) return HeadroomIs(@"agent", @"") && !HeadroomYes(@"first");
        if (i.tag == HeadroomViewTable && HeadroomYes(@"one_day")) return NO;
        return !HeadroomYes(@"first");
    }
    if (i.action == @selector(check:)) {
        BOOL holds = [[HeadroomValue(@"settings")[@"check_every"] stringValue] isEqual:i.representedObject];
        i.state = holds ? NSControlStateValueOn : NSControlStateValueOff;
        return HeadroomYes(@"up") && !HeadroomYes(@"first");
    }
    if (i.action == @selector(refresh:)) {
        i.title = refresh_words();
        return HeadroomCanRefresh(HeadroomRefreshHere());
    }
    return YES;
}

static void put(NSMenu *menu, NSArray<NSMenuItem *> *items) {
    for (NSUInteger i = 0; i < items.count; i++) [menu insertItem:items[i] atIndex:(NSInteger)i];
}

- (void)fill {
    static __weak NSMenu *seen;
    NSMenu *main = NSApp.mainMenu;
    if (!main || seen == main) return;
    seen = main;
    NSMenu *app = main.itemArray.firstObject.submenu, *view = nil, *window = NSApp.windowsMenu;
    for (NSMenuItem *i in main.itemArray) if ([i.submenu.title isEqual:@"View"]) view = i.submenu;

    // Blood names the app after its first window, which can be the panel.
    for (NSMenuItem *i in app.itemArray) {
        if (i.action == @selector(hide:)) i.title = @"Hide Headroom";
        if ([i.keyEquivalent isEqual:@"q"]) i.title = @"Quit Headroom";
    }
    NSMenuItem *services = [[NSMenuItem alloc] initWithTitle:@"Services" action:nil keyEquivalent:@""];
    services.submenu = [[NSMenu alloc] initWithTitle:@"Services"];
    NSApp.servicesMenu = services.submenu;
    put(app, @[
        [self item:@"About Headroom" action:@selector(about:) key:@""], NSMenuItem.separatorItem,
        [self item:@"Settings…" action:@selector(settings:) key:@","], NSMenuItem.separatorItem,
        services, NSMenuItem.separatorItem,
    ]);

    // Blood puts Close Window in the Window menu. A Mac app has it under File.
    NSMenuItem *file = [[NSMenuItem alloc] initWithTitle:@"File" action:nil keyEquivalent:@""];
    file.submenu = [[NSMenu alloc] initWithTitle:@"File"];
    for (NSMenuItem *i in window.itemArray.copy) if ([i.keyEquivalent isEqual:@"w"]) [window removeItem:i];
    [file.submenu addItemWithTitle:@"Close Window" action:@selector(performClose:) keyEquivalent:@"w"];
    [file.submenu addItem:NSMenuItem.separatorItem];
    [file.submenu addItem:[self choice:@"Export as CSV…" does:HeadroomExport]];
    [main insertItem:file atIndex:1];

    NSMutableArray<NSMenuItem *> *items = [NSMutableArray new];
    [items addObject:[self page:@"Limits" key:@"1" does:HeadroomGoLimits]];
    [items addObject:[self page:@"Tokens" key:@"2" does:HeadroomGoTokens]];
    [items addObject:[self page:@"Agents" key:@"3" does:HeadroomOpenAgents]];
    [items addObject:[self page:@"Back" key:@"[" does:HeadroomBack]];
    [items addObject:NSMenuItem.separatorItem];
    [items addObjectsFromArray:self.modes];
    self.modesEnd = NSMenuItem.separatorItem;
    [items addObject:self.modesEnd];
    [items addObjectsFromArray:self.views];
    NSMenuItem *group = [[NSMenuItem alloc] initWithTitle:@"Group Tokens" action:nil keyEquivalent:@""];
    group.submenu = [self groupsOf:YES];
    [items addObject:group];
    [items addObject:NSMenuItem.separatorItem];
    [items addObject:[self item:@"Refresh Limits" action:@selector(refresh:) key:@"r"]];
    [items addObject:self.checks];
    put(view, items);
}

- (NSMenu *)context {
    NSMenu *m = [NSMenu new];
    if (HeadroomYes(@"first")) return m;
    // An agent's own page has both.
    BOOL agent = !HeadroomIs(@"agent", @""), limits = agent || HeadroomIs(@"screen", @"limits");
    BOOL tokens = agent || HeadroomIs(@"screen", @"tokens");
    [m addItem:[self item:refresh_words() action:@selector(refresh:) key:@""]];
    [m addItem:NSMenuItem.separatorItem];
    if (limits && !HeadroomIs(@"mode", @"")) {
        for (NSMenuItem *i in self.modes) [m addItem:i];
        [m addItem:NSMenuItem.separatorItem];
    }
    if (tokens) {
        for (NSMenuItem *i in self.groups.itemArray.copy) { [i.menu removeItem:i]; [m addItem:i]; }
        [m addItem:NSMenuItem.separatorItem];
        for (NSMenuItem *i in self.views) [m addItem:i];
        [m addItem:NSMenuItem.separatorItem];
    }
    [m addItem:[self choice:agent ? @"Copy Limits and Tokens" : limits ? @"Copy Limits" : @"Copy Tokens" does:HeadroomCopy]];
    return m;
}
@end

static void open_menu(NSMenu *m, float x, float y) {
    @autoreleasepool {
        NSWindow *w = HeadroomWindow();
        NSView *drawing = w ? HeadroomDrawing(w) : nil;
        if (!drawing) return;
        // Without a place it was VoiceOver, whose cursor the pointer usually follows.
        NSPoint at = [w convertPointFromScreen:NSEvent.mouseLocation];
        if (x > 0) at = NSMakePoint(x, NSHeight(drawing.bounds) - y);
        [m popUpMenuPositioningItem:nil atLocation:[drawing convertPoint:at fromView:nil] inView:drawing];
        // The menu keeps the release of the mouse button to itself, and Blood would wait for it.
        NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:w.mouseLocationOutsideOfEventStream
                                    modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime
                                     windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:0];
        [NSApp postEvent:up atStart:NO];
    }
}

void headroom_group_menu(float x, float y) { open_menu(HeadroomMenus.shared.groups, x, y); }
void headroom_unit_menu(float x, float y) { open_menu(HeadroomMenus.shared.units, x, y); }
void headroom_period_menu(float x, float y) { open_menu(HeadroomMenus.shared.periods, x, y); }
