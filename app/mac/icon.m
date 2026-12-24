// Draws the app icon: icon FOLDER.iconset
#import <AppKit/AppKit.h>

static NSColor *rgb(int c) { return [NSColor colorWithSRGBRed:(c >> 16) / 255.0 green:((c >> 8) & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1]; }

static void arc(double from, double to, NSColor *ink) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p appendBezierPathWithArcWithCenter:NSMakePoint(512, 420) radius:250 startAngle:180 - 180 * from endAngle:180 - 180 * to clockwise:YES];
    p.lineWidth = 84;
    p.lineCapStyle = NSLineCapStyleRound;
    [ink setStroke];
    [p stroke];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *dir = @(argv[1]);
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        for (int size = 16; size <= 512; size *= 2) for (int scale = 1; scale <= 2; scale++) {
            int px = size * scale;
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:px pixelsHigh:px bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext, px / 1024.0, px / 1024.0);
            NSShadow *shadow = [NSShadow new];
            shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.25];
            shadow.shadowBlurRadius = 24 * px / 1024.0;
            shadow.shadowOffset = NSMakeSize(0, -10 * px / 1024.0);
            [NSGraphicsContext saveGraphicsState];
            [shadow set];
            [rgb(0xfcf9f7) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100, 100, 824, 824) xRadius:186 yRadius:186] fill];
            [NSGraphicsContext restoreGraphicsState];
            arc(0, 1, rgb(0xdbedfe));
            arc(0, 0.68, rgb(0x037fed));
            double a = M_PI * (1 - 0.68);
            NSBezierPath *needle = [NSBezierPath bezierPath];
            [needle moveToPoint:NSMakePoint(512, 420)];
            [needle lineToPoint:NSMakePoint(512 + 165 * cos(a), 420 + 165 * sin(a))];
            needle.lineWidth = 48;
            needle.lineCapStyle = NSLineCapStyleRound;
            [rgb(0x1f2225) setStroke];
            [needle stroke];
            [NSGraphicsContext restoreGraphicsState];
            NSString *name = [NSString stringWithFormat:@"%@/icon_%dx%d%@.png", dir, size, size, scale == 2 ? @"@2x" : @""];
            [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name atomically:YES];
        }
    }
    return 0;
}
