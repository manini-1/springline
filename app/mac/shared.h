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
// What Refresh means on the page that shows: count new tokens, ask for the limits, or both.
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
// The picture for an agent: its app's icon, or else the letter in `agent`. Nil for neither.
NSImage *_Nullable HeadroomAgentPicture(NSDictionary<NSString *, id> *agent, CGFloat side);
// Lets the menu bar show that the item's panel is open, or that it has closed.
void HeadroomLightItem(BOOL on);
// Where the item's icon is on the screen, as large as it is to the eye, and a large picture of it.
NSRect HeadroomItemIcon(NSImage *_Nonnull *_Nonnull picture);
// Where the item's picture is on the screen. NO when nobody can see it: the menu bar is full, or hidden.
BOOL HeadroomItemPlace(NSRect *place);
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

// wheel.m: the arrow on a Refresh button. It turns while agents are asked, comes softly to the end of its round, and
// shows a tick or a warning before it rests again. Clicks go through it.
@interface HeadroomWheel : NSView
// How large its symbols are, and how heavy. As the ones that Blood draws, unless someone says otherwise.
@property (nonatomic) CGFloat points;
@property (nonatomic) NSFontWeight weight;
@property (nonatomic) NSColor *ink;
// It pales while its window isn't the one in use, as the system's own symbols do.
@property (nonatomic) BOOL pales;
// `turns`, `done`, `failed` or `rests`, as the app says it.
@property (nonatomic, copy) NSString *state;
@end
// Puts one over the button that Blood draws in the panel, and tells it what the app said last.
void HeadroomAddPanelWheel(NSWindow *panel);
void HeadroomUpdatePanelWheel(void);
// Has VoiceOver say what a press of Refresh came to.
void HeadroomSayCheck(void);
void HeadroomSay(NSString *words);

// menus.m
@interface HeadroomMenus : NSObject <NSMenuItemValidation, NSMenuDelegate>
+ (HeadroomMenus *)shared;
// Fills up the small menu bar that Blood makes.
- (void)fill;
// By agent, model or project.
- (NSMenu *)groups;
// The menu of the right mouse button on the page.
- (NSMenu *)context;
// The settings, or away with them when they are what someone is looking at.
- (void)settings:(nullable id)sender;
// How often the agents are asked.
- (NSMenuItem *)checks;
// An item that does `command`, ticked while that holds.
- (NSMenuItem *)choice:(NSString *)title does:(HeadroomCommand)command;
@end

// toolbar.m
@interface HeadroomToolbar : NSObject <NSToolbarDelegate>
- (void)addTo:(NSWindow *)window;
// Only what the window's width changes.
- (void)fit;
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
// The main window, while there is one.
NSWindow *_Nullable HeadroomWindow(void);

// settings.m: the settings, at the right side of the main window.
// Shows them, puts them away or brings them up to date, as the app says.
void HeadroomUpdateSettings(NSWindow *window);
// How much of the window's width they take from the page.
CGFloat HeadroomSettingsSide(void);
// How wide they are.
CGFloat HeadroomSettingsWide(void);
// Whether they lie over the page, or are about to, since the window is too narrow for both.
BOOL HeadroomSettingsCover(NSWindow *window);
// Moves the tabs to where the page can be seen.
void HeadroomFitToolbar(void);
// A colour for light and one for dark windows, as 0xRRGGBB.
NSColor *HeadroomEither(uint32_t light, uint32_t dark);
// The window goes, and they with it.
void HeadroomDropSettings(void);

// The parts that the settings are built from.
static const CGFloat HEADROOM_ROW = 292; // how wide a row's content is
NSTextField *HeadroomLabel(NSString *text);
// Text that breaks into lines `width` wide.
NSTextField *HeadroomParagraph(NSString *text, CGFloat size, CGFloat width);
NSStackView *HeadroomColumn(NSArray<NSView *> *views, CGFloat spacing);
// Puts them into `to`, for constraints to place.
void HeadroomAdd(NSView *to, NSArray<NSView *> *views);

// agents.m: a row for each agent, which unfolds.
@interface HeadroomAgents : NSStackView
- (void)update;
@end

// pay.m: what an agent's plan costs, unfolded under its row.
@interface HeadroomPay : NSStackView
- (instancetype)initWithAgent:(NSString *)agent;
- (void)show:(NSDictionary<NSString *, id> *)pay;
// Puts the keyboard into the first amount.
- (void)begin;
@end

// notifications.m: takes clicks on notifications from now on.
void HeadroomHearNotes(void);

// blood_views.m
NSView *_Nullable HeadroomDrawing(NSWindow *window);
void HeadroomDropSpares(NSWindow *window);
void HeadroomBeforePanel(void (^ready)(NSWindow *panel));

NS_ASSUME_NONNULL_END
