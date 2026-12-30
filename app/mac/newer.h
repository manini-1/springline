// What macOS 27 has for menu bar items and Xcode 26 doesn't know yet, in Apple's own words. With this the app can be
// built with either, and does the same on macOS 27. Newer tools bring all of it themselves.
#pragma once
#import <AppKit/AppKit.h>

#if __MAC_OS_X_VERSION_MAX_ALLOWED < 270000
NS_ASSUME_NONNULL_BEGIN

API_AVAILABLE(macos(27.0))
@interface NSStatusItemExpandedInterfaceSession : NSObject
- (void)cancel;
@end

API_AVAILABLE(macos(27.0))
@protocol NSStatusItemExpandedInterfaceDelegate <NSObject>
- (void)statusItem:(NSStatusItem *)statusItem
    didBeginExpandedInterfaceSession:(NSStatusItemExpandedInterfaceSession *)expandedInterfaceSession;
- (void)statusItemDidEndExpandedInterfaceSession:(NSStatusItem *)statusItem animated:(BOOL)animated;
@end

@interface NSStatusItem (SpringlineNewer)
@property (nullable, weak) id<NSStatusItemExpandedInterfaceDelegate> expandedInterfaceDelegate API_AVAILABLE(macos(27.0));
@property (nullable, readonly, strong) NSStatusItemExpandedInterfaceSession *expandedInterfaceSession API_AVAILABLE(macos(27.0));
@end

NS_ASSUME_NONNULL_END
#endif
