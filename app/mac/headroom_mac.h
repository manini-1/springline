// What Blood calls: the parts of macOS that its window kit doesn't cover. That is the menu bar item,
// the toolbar, the menus, the settings, the system's colours and
// wishes, notifications, and a way for a background thread to wake the app.
//
// All of it belongs to the main thread, except headroom_wake. Each function keeps its own
// @autoreleasepool, because Blood's loop has none.
#pragma once
#include <stdint.h>

#pragma clang assume_nonnull begin

// Ends the app's wait for something to do, from any thread. It puts an event of no meaning into the queue.
void headroom_wake(void);
// Waits for the next event, for `ms` at most, and leaves it in the queue.
void headroom_rest(uint32_t ms);

// The bits and values below are written again in app/native.blood. scripts/check-bridge.py compares them.
enum {
    HEADROOM_CLICKED = 1, // the menu bar item
    HEADROOM_OUTSIDE = 2, // a click beside the panel, or another app came to the front
    HEADROOM_OPENED = 4,  // the app was opened again
    HEADROOM_QUIT = 8,
    HEADROOM_BEGAN = 16, // the menu bar wants the panel, from macOS 27 on
    HEADROOM_LANDED = 32, // the menu bar's icon has come to rest in the panel, which draws it from now on
    HEADROOM_GONE = 64,   // the panel has gone back into the menu bar
};
// What happened since the last call. With HEADROOM_CLICKED or HEADROOM_BEGAN, x and y are the middle of the item's
// lower edge in macOS's own screen coordinates, where y grows upwards.
uint32_t headroom_events(float *x, float *y, float *left, float *right);

enum {
    HEADROOM_DARK = 1,
    HEADROOM_CONTRAST = 2, // this one and STILL are set in Accessibility
    HEADROOM_STILL = 8,
    HEADROOM_ACTIVE = 16, // the main window is in front
    HEADROOM_KEYS = 32,   // the last press was on the keyboard, not with the pointer
    HEADROOM_COVERED = 64, // no part of the main window can be seen: covered, in the Dock, on another Space
};
// What the system wants. `side` is how much of the window's right side the settings take from the page, `accent`
// the accent colour as 0xRRGGBB.
uint32_t headroom_wishes(float *side, uint32_t *accent);

// The menu bar item, as the JSON of app/menu_bar_item.blood. Returns 0 when it is too early for one.
int32_t headroom_item(const uint8_t *json, uint64_t len);

// Called once, before there is any window. Returns 1 when the app is to start with only the menu bar icon.
uint32_t headroom_start(void);

// Called on every turn. Frees what Blood and macOS have left over since the last call.
void headroom_sweep(void);

// Dresses the main window: toolbar, menus, settings, remembered place. Cheap to call again. Returns 1
// once there is a window and it is dressed.
uint32_t headroom_dress(void);
// The window is about to go. Lets go of all that belongs to it.
void headroom_undress(void);
// Called on every turn. Once they stop for a second, nothing moves, and the window gives memory back.
void headroom_settle(void);

// The menu bar item's panel, see stage.m. It grows out of the item: `at` has its left, bottom, width and
// height on the screen, then the left, top and side of where the item's icon comes to rest in it, from the
// panel's own top left corner. Without an icon that side is 0. A panel with a picture of its own instead of
// glass adds the picture's top, horizon and ground, each as linear red, green and blue, and how far down the
// horizon is.
void headroom_open_panel(const float *at, uint64_t len);
// Its first picture is whole. Until then it has no words.
void headroom_panel_is_drawn(void);
// Sends it back into the menu bar. The icon leaves from this left, top and side.
void headroom_close_panel(float left, float top, float side);

// Everything the toolbar, the menus and the settings show, as JSON.
void headroom_show(const uint8_t *json, uint64_t len);
// The next thing someone did in them, such as `by model`. Returns its length, or 0 when there is none.
uint64_t headroom_action(uint8_t *out, uint64_t cap);
// Brings the main window in front of other apps, if there is one yet.
void headroom_to_front(void);
// Scrolls the open settings to the agents.
void headroom_show_agents(void);
// Opens the menu that groups the tokens, with its upper left corner there in the window, from its upper left.
void headroom_group_menu(float x, float y);
// The same for what the Tokens page counts.
void headroom_unit_menu(float x, float y);
// And for its periods, where there is no room for them beside each other.
void headroom_period_menu(float x, float y);
// How someone set macOS to write dates: the day that a week begins with, where 0 is Monday, and 8 more when times
// are written as 17:00.
uint32_t headroom_habits(void);
void headroom_dock(uint32_t shown);
// 1 before the window comes up: it stays unseen, because it has no picture yet. 0 once it has one.
void headroom_veil(uint32_t on);

// Sends the arch from there in the window, with that side, up to the menu bar item. Then come the commands `landed`
// and `unfold`. Returns 0 when it can't fly: the item can't be seen, or there is no window.
uint32_t headroom_fly(float x, float y, float side);
// Opens the panel as a click on the item does.
void headroom_show_panel(void);

enum { HEADROOM_LOGIN_OFF = 0, HEADROOM_LOGIN_ON = 1, HEADROOM_LOGIN_WAITS = 2, HEADROOM_LOGIN_FAILED = 3 };
// Whether macOS opens the app when someone logs in. It waits when someone has to allow it in System Settings first.
uint32_t headroom_at_login(void);
// Changes that, and says how it is now. Such a start shows only the menu bar icon.
uint32_t headroom_open_at_login(uint32_t on);
void headroom_login_settings(void);

// Has macOS ask whether this app may show notifications. It asks only once. `headroom_muted` has the answer.
void headroom_ask_for_notes(void);
// Returns 0 when the app isn't packaged, which macOS requires for notifications.
int32_t headroom_notify(const uint8_t *title, uint64_t title_len, const uint8_t *body, uint64_t body_len);
// Returns 1 while macOS holds this app's notifications back. Nobody having been asked yet is not that.
uint32_t headroom_muted(void);
void headroom_open_notes(void);
// Opens a page on the web in the browser. Anything but an https address is left alone.
void headroom_open_page(const uint8_t *page, uint64_t len);

// Asks where to save this text under the main window's title bar, and writes it there.
void headroom_export(const uint8_t *name, uint64_t name_len, const uint8_t *text, uint64_t text_len);

// Where the app with this bundle id is, such as /Applications/Claude.app. Returns the length of the
// path, or 0 when this Mac has no such app.
uint64_t headroom_app(const uint8_t *id, uint64_t len, uint8_t *out, uint64_t cap);
// The icon of the app at `path`, `side` pixels each way: rows of red, green, blue and alpha.
int32_t headroom_icon(const uint8_t *path, uint64_t len, uint32_t side, uint8_t *out, uint64_t cap);

#pragma clang assume_nonnull end
