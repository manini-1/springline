// What the Objective-C files share with each other. Blood sees only springline_mac.h.
#pragma once
#import <AppKit/AppKit.h>
#import "commands.h"
#import "springline_mac.h"

NS_ASSUME_NONNULL_BEGIN

// shown.m: what the app last said that these parts show, by the names in app/chrome.blood.
// Takes in what springline_show got. NO when it can't be read.
BOOL SpringlineTake(const uint8_t *json, uint64_t len);
BOOL SpringlineIsTold(void);
id _Nullable SpringlineValue(NSString *key);
NSString *SpringlineText(NSString *key);
BOOL SpringlineYes(NSString *key);
BOOL SpringlineIs(NSString *key, NSString *value);
// Whether the app says that what a command asks for is so already. `days 7` is, while it shows `days` as 7.
BOOL SpringlineHolds(SpringlineCommand command);
// What Refresh means on the page that shows: count new tokens, ask for the limits, or both.
// What the mode that shows amounts is called: it goes by whether they are what is used or what is left.
NSString *SpringlineAmountsMode(void);
SpringlineCommand SpringlineRefreshHere(void);
// Whether one of the two has something to do: not before the first start, without a server or while it runs.
BOOL SpringlineCanRefresh(SpringlineCommand which);
// Tells the app what someone did.
void SpringlineDo(SpringlineCommand command);
void SpringlineDoWith(SpringlineCommand command, NSString *value);
NSString *SpringlineString(const uint8_t *bytes, uint64_t len);
// One of the system's symbols. An empty picture, and a line in the log, when macOS has none of that name.
NSImage *SpringlineSymbol(NSString *name, NSString *_Nullable description);

// menu_bar.m: adds to what springline_events answers next.
void SpringlineHappened(uint32_t what);
// The picture for an agent: its app's icon, or else the letter in `agent`. Nil for neither.
NSImage *_Nullable SpringlineAgentPicture(NSDictionary<NSString *, id> *agent, CGFloat side);
// Lets the menu bar show that the item's panel is open, or that it has closed.
void SpringlineLightItem(BOOL on);
// Where the item's icon is on the screen, as large as it is to the eye, and a large picture of it.
NSRect SpringlineItemIcon(NSImage *_Nonnull *_Nonnull picture);
// Where the item's picture is on the screen. NO when nobody can see it: the menu bar is full, or hidden.
BOOL SpringlineItemPlace(NSRect *place);
// While the icon is in the panel, Springline's own gauge stands in for it.
void SpringlineItemIsAway(BOOL away);

// A colour told as linear red, green and blue parts.
NSColor *SpringlineLinearColour(NSArray<NSNumber *> *rgb);

// look_pictures.m: a look to choose in Settings, with a small picture of it. Its `state` is on for the chosen one.
@interface SpringlineLookTile : NSButton
- (instancetype)initWithName:(NSString *)name;
@property (readonly) NSString *name;
@end

// stage.m: gives the panel its glass and its way in and out.
void SpringlineTakePanel(NSWindow *panel);

// wheel.m: the arrow on a Refresh button. It turns while agents are asked, comes softly to the end of its round, and
// shows a tick or a warning before it rests again. Clicks go through it.
@interface SpringlineWheel : NSView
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
void SpringlineAddPanelWheel(NSWindow *panel);
void SpringlineUpdatePanelWheel(void);
// Has VoiceOver say what a press of Refresh came to.
void SpringlineSayCheck(void);
void SpringlineSay(NSString *words);

// menus.m
@interface SpringlineMenus : NSObject <NSMenuItemValidation, NSMenuDelegate>
+ (SpringlineMenus *)shared;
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
- (NSMenuItem *)choice:(NSString *)title does:(SpringlineCommand)command;
@end

// toolbar.m
@interface SpringlineToolbar : NSObject <NSToolbarDelegate>
- (void)addTo:(NSWindow *)window;
// Only what the window's width changes.
- (void)fit;
- (void)update;
@end

// start.m
BOOL SpringlineStartsWithIcon(void);
void SpringlineStartWithIcon(BOOL on);
void SpringlineShowInDock(BOOL shown);

// menu_bar.m
// Hears macOS's requests to quit and to open the app again before Blood does. Blood takes the first one over with its
// first turn and tells it as `on_quit`.
void SpringlineHearMac(void);

// window.m
void SpringlineStartOnce(void);
// The main window, while there is one.
NSWindow *_Nullable SpringlineWindow(void);

// settings.m: the settings, at the right side of the main window.
// Shows them, puts them away or brings them up to date, as the app says.
void SpringlineUpdateSettings(NSWindow *window);
// How much of the window's width they take from the page.
CGFloat SpringlineSettingsSide(void);
// How wide they are.
CGFloat SpringlineSettingsWide(void);
// Whether they lie over the page, or are about to, since the window is too narrow for both.
BOOL SpringlineSettingsCover(NSWindow *window);
// Moves the tabs to where the page can be seen.
void SpringlineFitToolbar(void);
// A colour for light and one for dark windows, as 0xRRGGBB.
NSColor *SpringlineEither(uint32_t light, uint32_t dark);
// The window goes, and they with it.
void SpringlineDropSettings(void);

// The parts that the settings are built from.
static const CGFloat SPRINGLINE_ROW = 292; // how wide a row's content is
NSTextField *SpringlineLabel(NSString *text);
// Text that breaks into lines `width` wide.
NSTextField *SpringlineParagraph(NSString *text, CGFloat size, CGFloat width);
NSStackView *SpringlineColumn(NSArray<NSView *> *views, CGFloat spacing);
// Puts them into `to`, for constraints to place.
void SpringlineAdd(NSView *to, NSArray<NSView *> *views);

// agents.m: a row for each agent, which unfolds.
@interface SpringlineAgents : NSStackView
- (void)update;
@end

// pay.m: what an agent's plan costs, unfolded under its row.
@interface SpringlinePay : NSStackView
- (instancetype)initWithAgent:(NSString *)agent;
- (void)show:(NSDictionary<NSString *, id> *)pay;
// Puts the keyboard into the first amount.
- (void)begin;
@end

// notifications.m: takes clicks on notifications from now on.
void SpringlineHearNotes(void);

// blood_views.m
NSView *_Nullable SpringlineDrawing(NSWindow *window);
void SpringlineDropSpares(NSWindow *window);
void SpringlineBeforePanel(void (^ready)(NSWindow *panel));

NS_ASSUME_NONNULL_END
