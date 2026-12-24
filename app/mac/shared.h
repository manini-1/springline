// What the Objective-C files share with each other. Blood sees only headroom_mac.h.
#pragma once
#import <AppKit/AppKit.h>
#import "headroom_mac.h"

NS_ASSUME_NONNULL_BEGIN

// shown.m: what the app last said that these parts show, by the names in app/chrome.blood.
// Takes in what headroom_show got. NO when it can't be read.
BOOL HeadroomTake(const uint8_t *json, uint64_t len);
BOOL HeadroomIsTold(void);
id _Nullable HeadroomValue(NSString *key);
NSString *HeadroomText(NSString *key);
BOOL HeadroomYes(NSString *key);
BOOL HeadroomIs(NSString *key, NSString *value);
// Tells the app what someone did, as a line such as `days 7`. State.read in app/chrome.blood knows them.
void HeadroomDo(NSString *line);
NSString *HeadroomString(const uint8_t *bytes, uint64_t len);
// One of the system's symbols. An empty picture, and a line in the log, when macOS has none of that name.
NSImage *HeadroomSymbol(NSString *name, NSString *_Nullable description);

// menu_bar.m: adds to what headroom_events answers next.
void HeadroomHappened(uint32_t what);

// menus.m
@interface HeadroomMenus : NSObject <NSMenuItemValidation>
+ (HeadroomMenus *)shared;
// Fills up the small menu bar that Blood makes.
- (void)fill;
// By agent, model or project.
- (NSMenu *)groups;
// The menu of the right mouse button on the page.
- (NSMenu *)context;
// An item that sends `line`, ticked while the app says that `key` is `value`.
- (NSMenuItem *)choice:(NSString *)title of:(NSString *)key value:(NSString *)value line:(NSString *)line;
@end

// toolbar.m
@interface HeadroomToolbar : NSObject <NSToolbarDelegate, NSToolbarItemValidation>
// `split` is what the toolbar's own line between the sidebar and the page follows.
- (void)addTo:(NSWindow *)window split:(NSSplitView *)split;
- (void)update;
@end

// sidebar.m: a source list of the three screens, with the server's state below it.
@interface HeadroomSidebar : NSViewController <NSTableViewDataSource, NSTableViewDelegate>
- (void)update;
@end

// window.m
BOOL HeadroomSidebarIsHidden(void);
void HeadroomToggleSidebar(void);

// settings.m
void HeadroomUpdateSettings(void);

// blood_views.m
NSView *_Nullable HeadroomDrawing(NSWindow *window);
BOOL HeadroomIsBloodPanel(NSWindow *window);
void HeadroomPassClicks(NSView *drawing, BOOL (^through)(NSView *view, NSPoint point));

NS_ASSUME_NONNULL_END
