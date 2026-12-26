// Opening Headroom when someone logs in, by macOS's own way. It shows in System Settings > General > Login Items,
// where it can be taken away again too.
#import "shared.h"
#import <ServiceManagement/ServiceManagement.h>

// That this switch has also turned on "Start with only the menu bar icon".
static NSString *const BY_LOGIN = @"StartsWithIconByLogin";

uint32_t headroom_at_login(void) {
    if (!NSBundle.mainBundle.bundleIdentifier) return HEADROOM_LOGIN_OFF;
    @autoreleasepool {
        switch (SMAppService.mainAppService.status) {
            case SMAppServiceStatusEnabled: return HEADROOM_LOGIN_ON;
            case SMAppServiceStatusRequiresApproval: return HEADROOM_LOGIN_WAITS;
            default: return HEADROOM_LOGIN_OFF;
        }
    }
}

uint32_t headroom_open_at_login(uint32_t on) {
    if (!NSBundle.mainBundle.bundleIdentifier) return HEADROOM_LOGIN_FAILED;
    @autoreleasepool {
        NSError *error;
        SMAppService *own = SMAppService.mainAppService;
        BOOL done = on ? [own registerAndReturnError:&error] : [own unregisterAndReturnError:&error];
        uint32_t now = headroom_at_login();
        if (on && now == HEADROOM_LOGIN_WAITS) return now;
        if (!done) {
            NSLog(@"headroom: the login item couldn't be changed: %@", error);
            return HEADROOM_LOGIN_FAILED;
        }
        // Nobody who has just logged in has asked for a window. Whoever chose that for themself keeps it.
        NSUserDefaults *kept = NSUserDefaults.standardUserDefaults;
        if (on && !HeadroomStartsWithIcon()) {
            HeadroomStartWithIcon(YES);
            [kept setBool:YES forKey:BY_LOGIN];
        } else if (!on && [kept boolForKey:BY_LOGIN]) {
            HeadroomStartWithIcon(NO);
            [kept removeObjectForKey:BY_LOGIN];
        }
        return now;
    }
}

void headroom_login_settings(void) { @autoreleasepool { [SMAppService openSystemSettingsLoginItems]; } }
