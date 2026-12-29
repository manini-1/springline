// Finds the apps of the agents on this Mac. Their icons are macOS's to give, so Springline holds none.
#import "shared.h"

uint64_t springline_app(const uint8_t *id, uint64_t len, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *bundle = SpringlineString(id, len);
        NSURL *app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:bundle];
        NSData *path = [app.path dataUsingEncoding:NSUTF8StringEncoding];
        if (!path || path.length > cap) return 0;
        [path getBytes:out length:path.length];
        return path.length;
    }
}

int32_t springline_icon(const uint8_t *path, uint64_t len, uint32_t wanted, uint8_t *out, uint64_t cap) {
    const NSInteger side = wanted, row = side * 4;
    if (!side || side > 1024 || cap < (uint64_t)(row * side)) return 0;
    @autoreleasepool {
        NSImage *icon = [NSWorkspace.sharedWorkspace iconForFile:SpringlineString(path, len)];
        NSMutableData *drawn = [NSMutableData dataWithLength:(NSUInteger)(row * side)];
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef into = CGBitmapContextCreate(drawn.mutableBytes, side, side, 8, row, space,
                                                  (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(space);
        if (!into) return 0;
        NSGraphicsContext *before = NSGraphicsContext.currentContext;
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:into flipped:NO];
        [icon drawInRect:NSMakeRect(0, 0, side, side) fromRect:NSZeroRect
               operation:NSCompositingOperationSourceOver fraction:1];
        NSGraphicsContext.currentContext = before;
        CGContextRelease(into);
        // Blood wants the colours as they are, not multiplied with how much they cover.
        const uint8_t *from = drawn.bytes;
        for (NSInteger i = 0; i < row * side; i += 4) {
            uint8_t a = from[i + 3];
            for (int c = 0; c < 3; c++) out[i + c] = a ? (uint8_t)MIN(255, (from[i + c] * 255 + a / 2) / a) : 0;
            out[i + 3] = a;
        }
    }
    return 1;
}
