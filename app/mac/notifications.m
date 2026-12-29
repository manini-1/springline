// Alerts, as macOS's own notifications. The server decides what is worth one.
#import "shared.h"
#import <UserNotifications/UserNotifications.h>
#include <stdatomic.h>

@interface SpringlineNotifier : NSObject <UNUserNotificationCenterDelegate>
@end
@implementation SpringlineNotifier
// Without this macOS hides the notifications of the app that is in front.
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)note
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
    done(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList);
}
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
    didReceiveNotificationResponse:(UNNotificationResponse *)response
             withCompletionHandler:(void (^)(void))done {
    SpringlineHappened(SPRINGLINE_OPENED);
    done();
}
@end

static SpringlineNotifier *g_notifier;

// From the start, because a notification from before it can still be clicked.
void SpringlineHearNotes(void) {
    if (g_notifier || !NSBundle.mainBundle.bundleIdentifier) return;
    g_notifier = [SpringlineNotifier new];
    UNUserNotificationCenter.currentNotificationCenter.delegate = g_notifier;
}

void springline_ask_for_notes(void) {
    if (!NSBundle.mainBundle.bundleIdentifier) return;
    @autoreleasepool {
        [UNUserNotificationCenter.currentNotificationCenter
            requestAuthorizationWithOptions:UNAuthorizationOptionAlert
                          completionHandler:^(BOOL granted, NSError *error) { springline_wake(); }];
    }
}

int32_t springline_notify(const uint8_t *title, uint64_t title_len, const uint8_t *body, uint64_t body_len) {
    if (!NSBundle.mainBundle.bundleIdentifier) return 0;
    @autoreleasepool {
        UNMutableNotificationContent *content = [UNMutableNotificationContent new];
        content.title = SpringlineString(title, title_len);
        content.body = SpringlineString(body, body_len);
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        SpringlineHearNotes();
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
uint32_t springline_muted(void) {
    static _Atomic uint32_t last;
    if (!NSBundle.mainBundle.bundleIdentifier) return 0;
    @autoreleasepool {
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *now) {
            uint32_t is = now.authorizationStatus == UNAuthorizationStatusDenied;
            if (atomic_exchange(&last, is) != is) springline_wake();
        }];
    }
    return last;
}

void springline_open_notes(void) {
    @autoreleasepool {
        NSURL *page = [NSURL URLWithString:[@"x-apple.systempreferences:com.apple.Notifications-Settings.extension?id="
            stringByAppendingString:NSBundle.mainBundle.bundleIdentifier ?: @""]];
        if (page) [NSWorkspace.sharedWorkspace openURL:page];
    }
}
