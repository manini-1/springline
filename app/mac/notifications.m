// Alerts, as macOS's own notifications. The server decides what is worth one.
#import "shared.h"
#import <UserNotifications/UserNotifications.h>
#include <stdatomic.h>

@interface HeadroomNotifier : NSObject <UNUserNotificationCenterDelegate>
@end
@implementation HeadroomNotifier
// Without this macOS hides the notifications of the app that is in front.
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)note
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
    done(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList);
}
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
    didReceiveNotificationResponse:(UNNotificationResponse *)response
             withCompletionHandler:(void (^)(void))done {
    HeadroomHappened(HEADROOM_OPENED);
    done();
}
@end

static HeadroomNotifier *g_notifier;

// From the start, because a notification from before it can still be clicked.
void HeadroomHearNotes(void) {
    if (g_notifier || !NSBundle.mainBundle.bundleIdentifier) return;
    g_notifier = [HeadroomNotifier new];
    UNUserNotificationCenter.currentNotificationCenter.delegate = g_notifier;
}

void headroom_ask_for_notes(void) {
    if (!NSBundle.mainBundle.bundleIdentifier) return;
    @autoreleasepool {
        [UNUserNotificationCenter.currentNotificationCenter
            requestAuthorizationWithOptions:UNAuthorizationOptionAlert
                          completionHandler:^(BOOL granted, NSError *error) { headroom_wake(); }];
    }
}

int32_t headroom_notify(const uint8_t *title, uint64_t title_len, const uint8_t *body, uint64_t body_len) {
    if (!NSBundle.mainBundle.bundleIdentifier) return 0;
    @autoreleasepool {
        UNMutableNotificationContent *content = [UNMutableNotificationContent new];
        content.title = HeadroomString(title, title_len);
        content.body = HeadroomString(body, body_len);
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        HeadroomHearNotes();
        [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert
                              completionHandler:^(BOOL granted, NSError *error) {
            if (!granted) return;
            UNNotificationRequest *now = [UNNotificationRequest requestWithIdentifier:NSUUID.UUID.UUIDString
                                                                              content:content trigger:nil];
            [center addNotificationRequest:now withCompletionHandler:nil];
        }];
    }
    return 1;
}

// macOS answers later, on another thread. So this gives the last answer and wakes the app for a new one.
uint32_t headroom_muted(void) {
    static _Atomic uint32_t last;
    if (!NSBundle.mainBundle.bundleIdentifier) return 0;
    @autoreleasepool {
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *now) {
            uint32_t is = now.authorizationStatus == UNAuthorizationStatusDenied;
            if (atomic_exchange(&last, is) != is) headroom_wake();
        }];
    }
    return last;
}

void headroom_open_notes(void) {
    @autoreleasepool {
        NSURL *page = [NSURL URLWithString:@"x-apple.systempreferences:"
                                            "com.apple.Notifications-Settings.extension?id=local.headroom"];
        if (page) [NSWorkspace.sharedWorkspace openURL:page];
    }
}
