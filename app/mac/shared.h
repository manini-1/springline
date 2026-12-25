// What the Objective-C files share with each other. Blood sees only headroom_mac.h.
#pragma once
#import <AppKit/AppKit.h>
#import "commands.h"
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
// Whether the app says that what a command asks for is so already. `days 7` is, while it shows `days` as 7.
BOOL HeadroomHolds(HeadroomCommand command);
// What Refresh means on the page that shows: count new tokens, or ask for the limits.
// What the mode that shows amounts is called: it goes by whether they are what is used or what is left.
NSString *HeadroomAmountsMode(void);
HeadroomCommand HeadroomRefreshHere(void);
// Whether one of the two has something to do: not before the first start, without a server or while it runs.
BOOL HeadroomCanRefresh(HeadroomCommand which);
// Tells the app what someone did.
void HeadroomDo(HeadroomCommand command);
void HeadroomDoWith(HeadroomCommand command, NSString *value);
NSString *HeadroomString(const uint8_t *bytes, uint64_t len);
// One of the system's symbols. An empty picture, and a line in the log, when macOS has none of that name.
NSImage *HeadroomSymbol(NSString *name, NSString *_Nullable description);

// menu_bar.m: adds to what headroom_events answers next.
void HeadroomHappened(uint32_t what);
// Lets the menu bar show that the item's panel is open, or that it has closed.
void HeadroomLightItem(BOOL on);
// Where the item's icon is on the screen, as large as it is to the eye, and a large picture of it.
NSRect HeadroomItemIcon(NSImage *_Nonnull *_Nonnull picture);
// While the icon is in the panel, Headroom's own gauge stands in for it.
void HeadroomItemIsAway(BOOL away);

// A colour told as linear red, green and blue parts.
NSColor *HeadroomLinearColour(NSArray<NSNumber *> *rgb);

// look_pictures.m: a look to choose in Settings, with a small picture of it. Its `state` is on for the chosen one.
@interface HeadroomLookTile : NSButton
- (instancetype)initWithName:(NSString *)name;
@property (readonly) NSString *name;
@end

// stage.m: gives the panel its glass and its way in and out.
void HeadroomTakePanel(NSWindow *panel);

// menus.m
@interface HeadroomMenus : NSObject <NSMenuItemValidation>
+ (HeadroomMenus *)shared;
// Fills up the small menu bar that Blood makes.
- (void)fill;
// By agent, model or project.
- (NSMenu *)groups;
// The menu of the right mouse button on the page.
- (NSMenu *)context;
// An item that does `command`, ticked while that holds.
- (NSMenuItem *)choice:(NSString *)title does:(HeadroomCommand)command;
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

// start.m
BOOL HeadroomStartsWithIcon(void);
void HeadroomStartWithIcon(BOOL on);
void HeadroomShowInDock(BOOL shown);

// menu_bar.m
// Takes over macOS's requests to quit and to open the app again.
void HeadroomHearMac(void);

// window.m
void HeadroomStartOnce(void);
BOOL HeadroomSidebarIsHidden(void);
void HeadroomToggleSidebar(void);

// settings.m
void HeadroomUpdateSettings(void);
// Whether the settings window is open.
BOOL HeadroomSettingsShow(void);

// notifications.m: takes clicks on notifications from now on.
void HeadroomHearNotes(void);

// blood_views.m
NSView *_Nullable HeadroomDrawing(NSWindow *window);
void HeadroomDropSpares(NSWindow *window);
void HeadroomBeforePanel(void (^ready)(NSWindow *panel));
void HeadroomPassClicks(NSView *drawing, BOOL (^through)(NSView *view, NSPoint point));

NS_ASSUME_NONNULL_END
