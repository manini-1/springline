// Export as CSV: macOS's own panel asks where the file goes.
#import "shared.h"

void springline_open_page(const uint8_t *page, uint64_t len) {
    @autoreleasepool {
        NSURL *url = [NSURL URLWithString:SpringlineString(page, len)];
        if ([url.scheme isEqual:@"https"]) [NSWorkspace.sharedWorkspace openURL:url];
    }
}

void springline_export(const uint8_t *name, uint64_t name_len, const uint8_t *text, uint64_t text_len) {
    @autoreleasepool {
        NSWindow *window = SpringlineWindow();
        if (!window || window.attachedSheet) return;
        NSData *data = [NSData dataWithBytes:text length:text_len];
        NSSavePanel *panel = [NSSavePanel savePanel];
        panel.nameFieldStringValue = SpringlineString(name, name_len);
        panel.canCreateDirectories = YES;
        [panel beginSheetModalForWindow:window completionHandler:^(NSModalResponse answer) {
            NSURL *file = panel.URL;
            if (answer != NSModalResponseOK || !file) return;
            NSError *error = nil;
            if ([data writeToURL:file options:NSDataWritingAtomic error:&error]) return;
            [panel orderOut:nil];
            if (error) [[NSAlert alertWithError:error] beginSheetModalForWindow:window completionHandler:nil];
        }];
    }
}
