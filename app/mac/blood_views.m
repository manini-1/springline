// The one file that knows how Blood builds its windows. Blood doesn't promise any of this: the class
// names come from looking at version 0.0.21. When a name changes, the app still runs, but without the
// system's toolbar and sidebar, and a line in the log says why.
#import "shared.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static NSString *const DRAWING = @"UiMetal", *const PANEL = @"Ui";

// The view that Blood draws a whole window in. Nil when there is none under the known name.
NSView *HeadroomDrawing(NSWindow *window) {
    for (NSView *v in window.contentView.subviews) if ([NSStringFromClass(v.class) hasPrefix:DRAWING]) return v;
    static BOOL said;
    // A new window can still be empty.
    if (!said && window.contentView.subviews.count) {
        said = YES;
        NSLog(@"headroom: no view named %@… in the window \"%@\". Has Blood changed?", DRAWING, window.title);
    }
    return nil;
}

// Blood lets the system keep three pictures as large as the window, so that motion never waits for a free one.
// Here that's 12 MB each, and while nothing moves only the one on screen is of use. The system lets go of the
// others when their size changes, if only for a moment, and makes new ones for the next motion in 2 ms.
void HeadroomDropSpares(NSWindow *window) {
    CALayer *layer = HeadroomDrawing(window).layer;
    if (![layer isKindOfClass:CAMetalLayer.class]) return;
    CAMetalLayer *pictures = (CAMetalLayer *)layer;
    CGSize size = pictures.drawableSize;
    pictures.drawableSize = CGSizeMake(1, 1);
    pictures.drawableSize = size;
}

// Calls `ready` with each of Blood's panels right before it first comes up, when nobody can see it yet.
void HeadroomBeforePanel(void (^ready)(NSWindow *)) {
    Class panel = NSClassFromString(@"UiPanel");
    SEL show = @selector(orderFrontRegardless);
    void (*real)(id, SEL) = (void *)class_getMethodImplementation(panel ?: NSPanel.class, show);
    if (!panel) { NSLog(@"headroom: no class UiPanel. Has Blood changed?"); return; }
    static char seen;
    class_replaceMethod(panel, show, imp_implementationWithBlock(^(NSWindow *w) {
        if (!objc_getAssociatedObject(w, &seen)) {
            objc_setAssociatedObject(w, &seen, @YES, OBJC_ASSOCIATION_RETAIN);
            ready(w);
        }
        real(w, show);
    }), "v@:");
}

static NSView *(*g_hit)(id, SEL, NSPoint);
static BOOL (^g_through)(NSView *, NSPoint);

static NSView *hit(NSView *self, SEL cmd, NSPoint point) {
    return g_through(self, point) ? nil : g_hit(self, cmd, point);
}

// Lets the clicks that `through` picks go through Blood's view to what lies behind it. The view covers
// the whole window and has no setting for this, so its class gets another `hitTest:`.
void HeadroomPassClicks(NSView *drawing, BOOL (^through)(NSView *, NSPoint)) {
    g_through = through;
    if (g_hit) return;
    Method m = class_getInstanceMethod(drawing.class, @selector(hitTest:));
    g_hit = (void *)method_getImplementation(m);
    if (!class_addMethod(drawing.class, @selector(hitTest:), (IMP)hit, method_getTypeEncoding(m))) {
        method_setImplementation(m, (IMP)hit);
    }
}
