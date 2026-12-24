// What Blood calls: the parts of macOS that its window kit doesn't cover. That is the menu bar item,
// the toolbar, the sidebar's material, the menus, the settings window, the system's colours and
// wishes, notifications, and a pipe that lets a background thread wake the window.
//
// All of it belongs to the main thread, except headroom_wake. Each function keeps its own
// @autoreleasepool, because Blood's loop has none.
#pragma once
#include <stdint.h>

#pragma clang assume_nonnull begin

// The end of the pipe to wait on, or -1.
int32_t headroom_pipe(void);
void headroom_wake(void);
void headroom_drain(void);

// The bits and values below are written again in app/native.blood. scripts/check-bridge.py compares them.
enum {
    HEADROOM_CLICKED = 1, // the menu bar item
    HEADROOM_OUTSIDE = 2, // a click beside the panel, or another app came to the front
    HEADROOM_OPENED = 4,  // the app was opened again
    HEADROOM_QUIT = 8,
};
// What happened since the last call. With HEADROOM_CLICKED, x and y are the middle of the item's
// lower edge in macOS's own screen coordinates, where y grows upwards.
uint32_t headroom_events(float *x, float *y);

enum {
    HEADROOM_DARK = 1,
    HEADROOM_CONTRAST = 2, // these three are set in Accessibility
    HEADROOM_SOLID = 4,
    HEADROOM_STILL = 8,
    HEADROOM_ACTIVE = 16, // the main window is in front
};
// What the system wants. `side` is how much of the sidebar shows, `accent` the accent colour as 0xRRGGBB.
uint32_t headroom_wishes(float *side, uint32_t *accent);

enum { HEADROOM_FINE = 0, HEADROOM_LOW = 1, HEADROOM_OUT = 2, HEADROOM_UNKNOWN = 3 };
// The menu bar item. `used` goes from 0 to 1000. Returns 0 when it is too early for one.
int32_t headroom_tray(const uint8_t *title, uint64_t len, uint32_t level, uint32_t used);

// Dresses the main window: toolbar, sidebar material, menus, remembered place. Cheap to call again.
void headroom_dress(void);
// Dresses the menu bar item's panel.
void headroom_dress_panel(void);
// Everything the toolbar, the menus and the settings window show, as JSON.
void headroom_show(const uint8_t *json, uint64_t len);
// The next thing someone did in them, such as `days 7`. Returns its length, or 0 when there is none.
uint64_t headroom_action(uint8_t *out, uint64_t cap);
void headroom_open_settings(void);
void headroom_dock(uint32_t shown);

// Returns 0 when the app isn't packaged, which macOS requires for notifications.
int32_t headroom_notify(const uint8_t *title, uint64_t title_len, const uint8_t *body, uint64_t body_len);
// Returns 1 while macOS holds this app's notifications back. Nobody having been asked yet is not that.
uint32_t headroom_muted(void);
void headroom_open_notes(void);

// Where the app with this bundle id is, such as /Applications/Claude.app. Returns the length of the
// path, or 0 when this Mac has no such app.
uint64_t headroom_app(const uint8_t *id, uint64_t len, uint8_t *out, uint64_t cap);

#pragma clang assume_nonnull end
