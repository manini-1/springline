// Shared between the Objective-C files only.
#pragma once
#import <AppKit/AppKit.h>
#include "headroom_mac.h"

// What the window shows, as `headroom_show` last told it.
extern NSDictionary *HRShown;
// Queues a line for `headroom_action` and wakes the window.
void HRDo(NSString *line);
void HRSettingsUpdate(void);
