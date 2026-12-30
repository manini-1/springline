// Starting with only the menu bar icon. Blood sets the app up when it opens its first window, which loads
// its drawing part too and doubles the app. So when no window is wanted, the app is set up here, and Blood
// does its share once the panel or the window is opened.
#import "shared.h"
#import <objc/runtime.h>

// Kept by macOS, not by the server: it has to be known before anything can be asked, or the window would
// come up first.
static NSString *const KEY = @"StartsWithIconOnly";

BOOL SpringlineStartsWithIcon(void) { return [NSUserDefaults.standardUserDefaults boolForKey:KEY]; }
void SpringlineStartWithIcon(BOOL on) { [NSUserDefaults.standardUserDefaults setBool:on forKey:KEY]; }

// Stands in until Blood brings its own. NSApplication doesn't keep its delegate, so g_start does.
@interface SpringlineStart : NSObject <NSApplicationDelegate>
@end
@implementation SpringlineStart
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    SpringlineHappened(SPRINGLINE_QUIT);
    return NSTerminateCancel;
}
@end

static SpringlineStart *g_start;
static BOOL g_ours;

void SpringlineShowInDock(BOOL shown) {
    g_ours = YES;
    [NSApp setActivationPolicy:shown ? NSApplicationActivationPolicyRegular
                                     : NSApplicationActivationPolicyAccessory];
    g_ours = NO;
}

// Blood finishes the launch and puts the app in the Dock with its first window, even if that is only the
// panel. By then the launch is long over, and the Dock is up to SpringlineShowInDock.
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

uint32_t springline_start(void) {
    if (!NSThread.isMainThread) return 0;
    @autoreleasepool {
        [NSApplication sharedApplication];
        // Info.plist keeps the app out of the Dock, and Blood leaves it as it finds it here.
        BOOL small = SpringlineStartsWithIcon();
        SpringlineShowInDock(!small);
        if (!small) return 0;
        g_start = [SpringlineStart new];
        NSApp.delegate = g_start;
        [NSApp finishLaunching];
        keep_out_of_the_dock();
        SpringlineHearMac();
        SpringlineStartOnce();
    }
    return 1;
}
