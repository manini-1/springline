// The menus in the menu bar and the one of the right mouse button. Each choice has its
// command as its tag, and a tick while the app says that it holds.
#import "shared.h"

@interface SpringlineMenus ()
@property NSMenuItem *modesEnd; // the line after the two ways to show the limits
@end

@implementation SpringlineMenus
+ (SpringlineMenus *)shared {
    static SpringlineMenus *one;
    if (!one) one = [SpringlineMenus new];
    return one;
}

- (NSMenuItem *)item:(NSString *)title action:(SEL)action key:(NSString *)key {
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    i.target = self;
    return i;
}

- (NSMenuItem *)choice:(NSString *)title does:(SpringlineCommand)command {
    NSMenuItem *i = [self item:title action:@selector(choose:) key:@""];
    i.tag = command;
    return i;
}

- (NSMenuItem *)page:(NSString *)title key:(NSString *)key does:(SpringlineCommand)command {
    NSMenuItem *i = [self choice:title does:command];
    i.keyEquivalent = key;
    return i;
}

- (NSArray<NSMenuItem *> *)modes {
    return @[[self choice:SpringlineAmountsMode() does:SpringlineModeUsed], [self choice:@"Will It Last" does:SpringlineModeLast]];
}

- (NSArray<NSMenuItem *> *)views {
    return @[[self choice:@"As Lines" does:SpringlineViewLines], [self choice:@"As Bars" does:SpringlineViewBars],
             [self choice:@"As Table" does:SpringlineViewTable], [self choice:@"Count Cache Reads" does:SpringlineCache]];
}

// On an agent's own page there is only one agent.
- (NSMenu *)groups { return [self groupsOf:SpringlineIs(@"agent", @"")]; }
- (NSMenu *)groupsOf:(BOOL)agents {
    NSMenu *m = [NSMenu new];
    if (agents) [m addItem:[self choice:@"By Agent" does:SpringlineByAgent]];
    [m addItem:[self choice:@"By Model" does:SpringlineByModel]];
    [m addItem:[self choice:@"By Project" does:SpringlineByProject]];
    // The Tokens page can tell what the tokens were too.
    if (agents) [m addItem:[self choice:@"By Kind" does:SpringlineByKind]];
    return m;
}

// What the Tokens page counts.
- (NSMenu *)units {
    NSMenu *m = [NSMenu new];
    [m addItem:[self choice:@"Tokens" does:SpringlineUnitTokens]];
    [m addItem:[self choice:@"Cost" does:SpringlineUnitCost]];
    [m addItem:[self choice:@"Sessions" does:SpringlineUnitSessions]];
    [m addItem:[self choice:@"Replies" does:SpringlineUnitReplies]];
    return m;
}

// How many days it shows.
- (NSMenu *)periods {
    NSMenu *m = [NSMenu new];
    [m addItem:[self choice:@"Day" does:SpringlineDay]];
    [m addItem:[self choice:@"7 Days" does:SpringlineWeek]];
    [m addItem:[self choice:@"30 Days" does:SpringlineMonth]];
    [m addItem:[self choice:@"Year" does:SpringlineYear]];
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
    for (NSArray<NSString *> *choice in SpringlineValue(@"checks")) {
        NSMenuItem *i = [self item:choice[1] action:@selector(check:) key:@""];
        i.representedObject = choice[0];
        [menu addItem:i];
    }
}

- (void)check:(NSMenuItem *)item { SpringlineDoWith(SpringlineCheckEvery, item.representedObject ?: @""); }
- (void)choose:(NSMenuItem *)item { SpringlineDo(item.tag); }
- (void)refresh:(id)sender { SpringlineDo(SpringlineRefreshHere()); }
- (void)settings:(id)sender {
    BOOL seen = SpringlineYes(@"settings_open") && SpringlineWindow().keyWindow;
    SpringlineDo(seen ? SpringlineCloseSettings : SpringlineOpenSettings);
}

- (void)about:(id)sender {
    NSMutableParagraphStyle *middle = [NSMutableParagraphStyle new];
    middle.alignment = NSTextAlignmentCenter;
    NSString *words = @"What is left on every AI plan, and where your tokens go. "
                       "Nothing leaves this Mac but the questions to your own agents.";
    NSDictionary *look = @{
        NSFontAttributeName: [NSFont systemFontOfSize:11],
        NSForegroundColorAttributeName: NSColor.secondaryLabelColor,
        NSParagraphStyleAttributeName: middle,
    };
    NSMutableAttributedString *credits = [[NSMutableAttributedString alloc] initWithString:words attributes:look];
    // What Springline is made with, and its own license. package.sh puts the file there.
    NSURL *licences = [NSBundle.mainBundle URLForResource:@"Licenses" withExtension:@"txt"];
    if (licences) {
        NSMutableDictionary *link = [look mutableCopy];
        link[NSLinkAttributeName] = licences;
        [credits appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n\n" attributes:look]];
        [credits appendAttributedString:[[NSAttributedString alloc] initWithString:@"Licenses" attributes:link]];
    }
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp orderFrontStandardAboutPanelWithOptions:@{NSAboutPanelOptionCredits: credits}];
}

static NSString *refresh_words(void) {
    switch (SpringlineRefreshHere()) {
        case SpringlineRefreshTokens: return @"Refresh Tokens";
        case SpringlineRefreshBoth: return @"Refresh Limits and Tokens";
        default: return @"Refresh Limits";
    }
}

- (BOOL)validateMenuItem:(NSMenuItem *)i {
    if (i.action == @selector(choose:)) {
        // A look that shows its limits in one way only has no use for these two and the line after them.
        if (i.tag == SpringlineModeUsed || i.tag == SpringlineModeLast) i.hidden = SpringlineIs(@"mode", @"");
        if (i.tag == SpringlineModeUsed) i.title = SpringlineAmountsMode();
        if (i.tag == SpringlineModeLast) self.modesEnd.hidden = i.hidden;
        // Agents is a place in the settings, not a page that shows instead of another.
        i.state = i.tag != SpringlineOpenAgents && SpringlineHolds(i.tag) ? NSControlStateValueOn : NSControlStateValueOff;
        // The Tokens page, as it is in the window.
        if (i.tag == SpringlineExport) {
            BOOL shows = SpringlineIs(@"screen", @"tokens") && SpringlineIs(@"agent", @"");
            return SpringlineWindow() && shows && !SpringlineYes(@"first");
        }
        if (i.tag == SpringlineBack) return !SpringlineIs(@"agent", @"");
        if (i.tag == SpringlineSamples || i.tag == SpringlineOwn) {
            i.hidden = SpringlineYes(@"sample") == (i.tag == SpringlineSamples);
            return !i.hidden;
        }
        // Sessions and replies are of no kind.
        if (i.tag == SpringlineByKind && (SpringlineIs(@"unit", @"sessions") || SpringlineIs(@"unit", @"replies"))) return NO;
        if (i.tag == SpringlineByAgent || i.tag == SpringlineByKind) return SpringlineIs(@"agent", @"");
        if (i.tag == SpringlineByProject && SpringlineYes(@"only_models")) return NO;
        // What tokens cost always has the cache reads in it.
        if (i.tag == SpringlineCache && SpringlineIs(@"agent", @"") && SpringlineIs(@"screen", @"tokens") &&
            SpringlineIs(@"unit", @"cost")) return NO;
        // An agent's own page has bars and the table, and a single day has no table.
        if (i.tag == SpringlineViewLines) return SpringlineIs(@"agent", @"") && !SpringlineYes(@"first");
        if (i.tag == SpringlineViewTable && SpringlineYes(@"one_day")) return NO;
        return !SpringlineYes(@"first");
    }
    if (i.action == @selector(check:)) {
        BOOL holds = [[SpringlineValue(@"settings")[@"check_every"] stringValue] isEqual:i.representedObject];
        i.state = holds ? NSControlStateValueOn : NSControlStateValueOff;
        return SpringlineYes(@"up") && !SpringlineYes(@"first");
    }
    if (i.action == @selector(refresh:)) {
        i.title = refresh_words();
        return SpringlineCanRefresh(SpringlineRefreshHere());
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
        if (i.action == @selector(hide:)) i.title = @"Hide Springline";
        if ([i.keyEquivalent isEqual:@"q"]) i.title = @"Quit Springline";
    }
    NSMenuItem *services = [[NSMenuItem alloc] initWithTitle:@"Services" action:nil keyEquivalent:@""];
    services.submenu = [[NSMenu alloc] initWithTitle:@"Services"];
    NSApp.servicesMenu = services.submenu;
    put(app, @[
        [self item:@"About Springline" action:@selector(about:) key:@""], NSMenuItem.separatorItem,
        [self item:@"Settings…" action:@selector(settings:) key:@","], NSMenuItem.separatorItem,
        services, NSMenuItem.separatorItem,
    ]);

    // Blood puts Close Window in the Window menu. A Mac app has it under File.
    NSMenuItem *file = [[NSMenuItem alloc] initWithTitle:@"File" action:nil keyEquivalent:@""];
    file.submenu = [[NSMenu alloc] initWithTitle:@"File"];
    for (NSMenuItem *i in window.itemArray.copy) if ([i.keyEquivalent isEqual:@"w"]) [window removeItem:i];
    [file.submenu addItemWithTitle:@"Close Window" action:@selector(performClose:) keyEquivalent:@"w"];
    [file.submenu addItem:NSMenuItem.separatorItem];
    [file.submenu addItem:[self choice:@"Export as CSV…" does:SpringlineExport]];
    [main insertItem:file atIndex:1];

    NSMutableArray<NSMenuItem *> *items = [NSMutableArray new];
    [items addObject:[self page:@"Limits" key:@"1" does:SpringlineGoLimits]];
    [items addObject:[self page:@"Tokens" key:@"2" does:SpringlineGoTokens]];
    [items addObject:[self page:@"Agents" key:@"3" does:SpringlineOpenAgents]];
    [items addObject:[self page:@"Back" key:@"[" does:SpringlineBack]];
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

    // Blood makes no Help menu. macOS adds the search field to the one that is named here.
    NSMenuItem *help = [[NSMenuItem alloc] initWithTitle:@"Help" action:nil keyEquivalent:@""];
    help.submenu = [[NSMenu alloc] initWithTitle:@"Help"];
    [help.submenu addItem:[self choice:@"Look Around with Sample Numbers" does:SpringlineSamples]];
    [help.submenu addItem:[self choice:@"Back to My Own Numbers" does:SpringlineOwn]];
    [main addItem:help];
    NSApp.helpMenu = help.submenu;
}

- (NSMenu *)context {
    NSMenu *m = [NSMenu new];
    if (SpringlineYes(@"first")) return m;
    // An agent's own page has both.
    BOOL agent = !SpringlineIs(@"agent", @""), limits = agent || SpringlineIs(@"screen", @"limits");
    BOOL tokens = agent || SpringlineIs(@"screen", @"tokens");
    [m addItem:[self item:refresh_words() action:@selector(refresh:) key:@""]];
    [m addItem:NSMenuItem.separatorItem];
    if (limits && !SpringlineIs(@"mode", @"")) {
        for (NSMenuItem *i in self.modes) [m addItem:i];
        [m addItem:NSMenuItem.separatorItem];
    }
    if (tokens) {
        for (NSMenuItem *i in self.groups.itemArray.copy) { [i.menu removeItem:i]; [m addItem:i]; }
        [m addItem:NSMenuItem.separatorItem];
        for (NSMenuItem *i in self.views) [m addItem:i];
        [m addItem:NSMenuItem.separatorItem];
    }
    [m addItem:[self choice:agent ? @"Copy Limits and Tokens" : limits ? @"Copy Limits" : @"Copy Tokens" does:SpringlineCopy]];
    return m;
}
@end

static void open_menu(NSMenu *m, float x, float y) {
    @autoreleasepool {
        NSWindow *w = SpringlineWindow();
        NSView *drawing = w ? SpringlineDrawing(w) : nil;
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

void springline_group_menu(float x, float y) { open_menu(SpringlineMenus.shared.groups, x, y); }
void springline_unit_menu(float x, float y) { open_menu(SpringlineMenus.shared.units, x, y); }
void springline_period_menu(float x, float y) { open_menu(SpringlineMenus.shared.periods, x, y); }
