// Starting with only the menu bar icon. Blood sets the app up when it opens its first window, which loads
// its drawing part too and doubles the app. So when no window is wanted, the app is set up here, and Blood
// does its share once the panel, the window or the settings are opened.
#import "shared.h"
#import <objc/runtime.h>

// Kept by macOS, not by the server: it has to be known before anything can be asked, or the window would
// come up first.
static NSString *const KEY = @"StartsWithIconOnly";

BOOL HeadroomStartsWithIcon(void) { return [NSUserDefaults.standardUserDefaults boolForKey:KEY]; }
void HeadroomStartWithIcon(BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:KEY]; }

// Stands in until Blood brings its own. NSApplication doesn't keep its delegate, so g_start does.
@interface HeadroomStart : NSObject <NSApplicationDelegate>
@end
@implementation HeadroomStart
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    HeadroomHappened(HEADROOM_QUIT);
    return NSTerminateCancel;
}
@end

static HeadroomStart *g_start;
static BOOL g_ours;

void HeadroomShowInDock(BOOL shown) {
    g_ours = YES;
    [NSApp setActivationPolicy:shown ? NSApplicationActivationPolicyRegular
                                     : NSApplicationActivationPolicyAccessory];
    g_ours = NO;
}

// Blood finishes the launch and puts the app in the Dock with its first window, even if that is only the
// panel. By then the launch is long over, and the Dock is up to HeadroomShowInDock.
static void keep_out_of_the_dock(void) {
    SEL policy = @selector(setActivationPolicy:), finish = @selector(finishLaunching);
    Method set = class_getInstanceMethod(NSApplication.class, policy);
    Method launch = class_getInstanceMethod(NSApplication.class, finish);
    if (!set || !launch) return;
    BOOL (*real)(id, SEL, NSApplicationActivationPolicy) = (void *)method_getImplementation(set);
    id block = ^BOOL(NSApplication *a, NSApplicationActivationPolicy p) {
        return g_ours ? real(a, policy, p) : YES;
    };
    method_setImplementation(set, imp_implementationWithBlock(block));
    method_setImplementation(launch, imp_implementationWithBlock(^(NSApplication *a) {}));
}

uint32_t headroom_start(void) {
    if (!NSThread.isMainThread || !HeadroomStartsWithIcon()) return 0;
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        g_start = [HeadroomStart new];
        NSApp.delegate = g_start;
        [NSApp finishLaunching];
        keep_out_of_the_dock();
        HeadroomHearMac();
        HeadroomStartOnce();
    }
    return 1;
}

uint32_t headroom_is_ready(void) { return NSApp.mainMenu != nil; }
