// The parts of macOS that Blood's window kit doesn't cover: a menu bar item, the system's light or
// dark setting, notifications, and a pipe that lets a background thread wake the window.
#pragma once
#include <stdint.h>

int32_t headroom_pipe(void);
void headroom_wake(void);
void headroom_drain(void);

// level: 0 fine, 1 running out, 2 used up, 3 nothing known. used: 0 to 1000.
int32_t headroom_tray(const uint8_t *title, uint64_t len, uint32_t level, uint32_t used);
// What happened since the last call: 1 the item was clicked, 2 a click landed outside the popover
// or another app came to the front,
// 4 the app was opened again, 8 it was asked to quit. With 1, x and y are the middle of the item's lower edge, in
// macOS's own screen coordinates, where y grows upwards.
uint32_t headroom_events(float *x, float *y);

uint32_t headroom_dark(void);
void headroom_dock(uint32_t shown);
// 0 when the app isn't packaged, which macOS requires for notifications.
int32_t headroom_notify(const uint8_t *title, uint64_t title_len, const uint8_t *body, uint64_t body_len);

// Whether macOS shows this app's notifications: 0 not known, not asked yet or not packaged, 1 yes, 2 no.
uint32_t headroom_notes(void);
void headroom_open_notes(void);
