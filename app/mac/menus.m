// The menus in the menu bar and the one of the right mouse button. Each choice sends the line that
// it stands for, and shows a tick when the app says that it holds.
#import "shared.h"

// A menu item's line, and the value of the app's that makes it ticked.
@interface HeadroomChoice : NSObject
@property NSString *key, *value, *line;
@end
@implementation HeadroomChoice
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

- (NSMenuItem *)choice:(NSString *)title of:(NSString *)key value:(NSString *)value line:(NSString *)line {
    NSMenuItem *i = [self item:title action:@selector(choose:) key:@""];
    HeadroomChoice *c = [HeadroomChoice new];
    c.key = key;
    c.value = value;
    c.line = line;
    i.representedObject = c;
    return i;
}

- (NSMenuItem *)page:(NSString *)title key:(NSString *)key {
    NSString *name = title.lowercaseString;
    NSMenuItem *i = [self choice:title of:@"screen" value:name line:[@"go " stringByAppendingString:name]];
    i.keyEquivalent = key;
    return i;
}

- (NSArray<NSMenuItem *> *)modes {
    return @[[self choice:@"Used So Far" of:@"mode" value:@"used" line:@"mode used"],
             [self choice:@"Will It Last" of:@"mode" value:@"last" line:@"mode last"]];
}

- (NSArray<NSMenuItem *> *)views {
    return @[[self choice:@"As Chart" of:@"view" value:@"chart" line:@"view chart"],
             [self choice:@"As Table" of:@"view" value:@"table" line:@"view table"],
             [self choice:@"Count Cache Reads" of:@"cache" value:@"1" line:@"cache"]];
}

- (NSMenu *)groups {
    NSMenu *m = [NSMenu new];
    for (NSString *by in @[@"agent", @"model", @"project"]) {
        NSString *title = [@"By " stringByAppendingString:by.capitalizedString];
        [m addItem:[self choice:title of:@"by" value:by line:[@"by " stringByAppendingString:by]]];
    }
    return m;
}

- (void)choose:(NSMenuItem *)item { HeadroomDo(((HeadroomChoice *)item.representedObject).line); }
- (void)refresh:(id)sender { HeadroomDo(@"refresh"); }
- (void)settings:(id)sender { HeadroomDo(@"settings"); }
- (void)side:(id)sender { HeadroomToggleSidebar(); }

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

- (BOOL)validateMenuItem:(NSMenuItem *)i {
    HeadroomChoice *c = i.representedObject;
    if ([c isKindOfClass:HeadroomChoice.class]) {
        i.state = HeadroomIs(c.key, c.value) ? NSControlStateValueOn : NSControlStateValueOff;
    }
    if (i.action == @selector(side:)) i.title = HeadroomSidebarIsHidden() ? @"Show Sidebar" : @"Hide Sidebar";
    if (i.action == @selector(refresh:)) return HeadroomYes(@"up") && !HeadroomYes(@"asking") && !HeadroomYes(@"first");
    if (i.action == @selector(choose:)) return !HeadroomYes(@"first");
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
    [main insertItem:file atIndex:1];

    NSMutableArray<NSMenuItem *> *items = [NSMutableArray new];
    [items addObject:[self page:@"Limits" key:@"1"]];
    [items addObject:[self page:@"Tokens" key:@"2"]];
    [items addObject:[self page:@"Sources" key:@"3"]];
    [items addObject:NSMenuItem.separatorItem];
    [items addObjectsFromArray:self.modes];
    [items addObject:NSMenuItem.separatorItem];
    [items addObjectsFromArray:self.views];
    NSMenuItem *group = [[NSMenuItem alloc] initWithTitle:@"Group Tokens" action:nil keyEquivalent:@""];
    group.submenu = self.groups;
    [items addObject:group];
    [items addObject:NSMenuItem.separatorItem];
    [items addObject:[self item:@"Refresh Limits" action:@selector(refresh:) key:@"r"]];
    [items addObject:NSMenuItem.separatorItem];
    NSMenuItem *side = [self item:@"Hide Sidebar" action:@selector(side:) key:@"s"];
    side.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    [items addObject:side];
    put(view, items);
}

- (NSMenu *)context {
    NSMenu *m = [NSMenu new];
    if (HeadroomYes(@"first")) return m;
    if (HeadroomIs(@"screen", @"limits")) {
        [m addItem:[self item:@"Refresh Limits" action:@selector(refresh:) key:@""]];
        [m addItem:NSMenuItem.separatorItem];
        for (NSMenuItem *i in self.modes) [m addItem:i];
        [m addItem:NSMenuItem.separatorItem];
        [m addItem:[self choice:@"Copy Limits" of:@"" value:@"-" line:@"copy"]];
    } else if (HeadroomIs(@"screen", @"tokens")) {
        for (NSMenuItem *i in self.groups.itemArray.copy) { [i.menu removeItem:i]; [m addItem:i]; }
        [m addItem:NSMenuItem.separatorItem];
        for (NSMenuItem *i in self.views) [m addItem:i];
        [m addItem:NSMenuItem.separatorItem];
        [m addItem:[self choice:@"Copy Tokens" of:@"" value:@"-" line:@"copy"]];
    }
    return m;
}
@end
