// Finds the apps of the agents on this Mac. Their icons are macOS's to give, so Headroom holds none.
#import "shared.h"

uint64_t headroom_app(const uint8_t *id, uint64_t len, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *bundle = HeadroomString(id, len);
        NSURL *app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:bundle];
        NSData *path = [app.path dataUsingEncoding:NSUTF8StringEncoding];
        if (!path || path.length > cap) return 0;
        [path getBytes:out length:path.length];
        return path.length;
    }
}
