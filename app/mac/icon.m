// Draws the app icon: icon FOLDER.iconset
#import <AppKit/AppKit.h>

static NSColor *rgb(int c) {
    return [NSColor colorWithSRGBRed:(c >> 16) / 255.0
                               green:((c >> 8) & 255) / 255.0
                                blue:(c & 255) / 255.0
                               alpha:1];
}

// Most of a circle, open at the bottom. `from` and `to` run along it from 0 to 1.
static void arc(double from, double to, NSColor *ink) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p appendBezierPathWithArcWithCenter:NSMakePoint(512, 480)
                                  radius:232
                              startAngle:215 - 250 * from
                                endAngle:215 - 250 * to
                               clockwise:YES];
    p.lineWidth = 74;
    p.lineCapStyle = NSLineCapStyleRound;
    [ink setStroke];
    [p stroke];
}

// Apple's icon shape, whose sides run into the corners without a break.
static NSBezierPath *tile(void) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    for (int i = 0; i < 720; i++) {
        double t = i * M_PI / 360, c = cos(t), s = sin(t), n = 2.0 / 5.2;
        NSPoint at =
            NSMakePoint(512 + 412 * copysign(pow(fabs(c), n), c), 512 + 412 * copysign(pow(fabs(s), n), s));
        if (i)
            [p lineToPoint:at];
        else
            [p moveToPoint:at];
    }
    [p closePath];
    return p;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *dir = @(argv[1]);
        [NSFileManager.defaultManager createDirectoryAtPath:dir
                                withIntermediateDirectories:YES
                                                 attributes:nil
                                                      error:nil];
        for (int size = 16; size <= 512; size *= 2)
            for (int scale = 1; scale <= 2; scale++) {
                int px = size * scale;
                NSBitmapImageRep *rep =
                    [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                            pixelsWide:px
                                                            pixelsHigh:px
                                                         bitsPerSample:8
                                                       samplesPerPixel:4
                                                              hasAlpha:YES
                                                              isPlanar:NO
                                                        colorSpaceName:NSCalibratedRGBColorSpace
                                                           bytesPerRow:0
                                                          bitsPerPixel:0];
                [NSGraphicsContext saveGraphicsState];
                NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
                CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext, px / 1024.0, px / 1024.0);
                NSShadow *shadow = [NSShadow new];
                shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.25];
                shadow.shadowBlurRadius = 24 * px / 1024.0;
                shadow.shadowOffset = NSMakeSize(0, -10 * px / 1024.0);
                [NSGraphicsContext saveGraphicsState];
                [shadow set];
                [rgb(0x0a66e0) setFill];
                [tile() fill];
                [NSGraphicsContext restoreGraphicsState];
                [[[NSGradient alloc] initWithStartingColor:rgb(0x46abff)
                                               endingColor:rgb(0x0a5fdc)] drawInBezierPath:tile() angle:-90];
                // Light from above, on the edge.
                [NSGraphicsContext saveGraphicsState];
                [tile() addClip];
                NSBezierPath *edge = tile();
                edge.lineWidth = 9;
                [[NSColor colorWithWhite:1 alpha:0.28] setStroke];
                [edge stroke];
                [NSGraphicsContext restoreGraphicsState];
                arc(0, 1, [NSColor colorWithWhite:1 alpha:0.3]);
                arc(0, 0.66, NSColor.whiteColor);
                double a = (215 - 250 * 0.66) * M_PI / 180;
                NSBezierPath *needle = [NSBezierPath bezierPath];
                [needle moveToPoint:NSMakePoint(512, 480)];
                [needle lineToPoint:NSMakePoint(512 + 128 * cos(a), 480 + 128 * sin(a))];
                needle.lineWidth = 44;
                needle.lineCapStyle = NSLineCapStyleRound;
                [NSColor.whiteColor setStroke];
                [needle stroke];
                [NSColor.whiteColor setFill];
                [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(512 - 46, 480 - 46, 92, 92)] fill];
                [NSGraphicsContext restoreGraphicsState];
                NSString *name = [NSString
                    stringWithFormat:@"%@/icon_%dx%d%@.png", dir, size, size, scale == 2 ? @"@2x" : @""];
                [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name
                                                                                        atomically:YES];
            }
    }
    return 0;
}
