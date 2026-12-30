// The one file that knows how Blood builds its windows. Blood doesn't promise any of this: the class
// names come from looking at version 0.0.28. When a name changes, the app still runs, but without the
// system's toolbar and settings, and a line in the log says why.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const DRAWING = @"UiMetal", *const PANEL = @"Ui";

// The view that Blood draws a whole window in. Nil when there is none under the known name.
NSView *SpringlineDrawing(NSWindow *window) {
    for (NSView *v in window.contentView.subviews) if ([NSStringFromClass(v.class) hasPrefix:DRAWING]) return v;
    static BOOL said;
    // A new window can still be empty.
    if (!said && window.contentView.subviews.count) {
        said = YES;
        NSLog(@"springline: no view named %@… in the window \"%@\". Has Blood changed?", DRAWING, window.title);
    }
    return nil;
}

// Blood lets the system keep three pictures as large as the window, so that motion never waits for a free one.
// Here that's 12 MB each, and while nothing moves only the one on screen is of use. The system lets go of the
// others when their size changes, if only for a moment, and makes new ones for the next motion in 2 ms.
// It rarely lets go of all of them at once, so call this a few times: see `springline_settle`.
void SpringlineDropSpares(NSWindow *window) {
    CALayer *layer = SpringlineDrawing(window).layer;
    if (![layer isKindOfClass:CAMetalLayer.class]) return;
    CAMetalLayer *pictures = (CAMetalLayer *)layer;
    CGSize size = pictures.drawableSize;
    pictures.drawableSize = CGSizeMake(1, 1);
    pictures.drawableSize = size;
}

// Calls `ready` with each of Blood's panels right before it first comes up, when nobody can see it yet.
void SpringlineBeforePanel(void (^ready)(NSWindow *)) {
    Class panel = NSClassFromString(@"UiPanel");
    SEL show = @selector(orderFrontRegardless);
    void (*real)(id, SEL) = (void *)class_getMethodImplementation(panel ?: NSPanel.class, show);
    if (!panel) { NSLog(@"springline: no class UiPanel. Has Blood changed?"); return; }
    static char seen;
    class_replaceMethod(panel, show, imp_implementationWithBlock(^(NSWindow *w) {
        if (!objc_getAssociatedObject(w, &seen)) {
            objc_setAssociatedObject(w, &seen, @YES, OBJC_ASSOCIATION_RETAIN);
            ready(w);
        }
        real(w, show);
    }), "v@:");
}
