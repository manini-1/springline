// The two ways between the app and these parts: what they should show, and what someone did in them.
#import "shared.h"

static NSDictionary<NSString *, id> *g_shown;
static NSMutableArray<NSString *> *g_lines;

BOOL HeadroomIsTold(void) { return g_shown != nil; }
id HeadroomValue(NSString *key) { return g_shown[key]; }
NSString *HeadroomText(NSString *key) { return [g_shown[key] description] ?: @""; }
BOOL HeadroomYes(NSString *key) { return [g_shown[key] boolValue]; }
BOOL HeadroomIs(NSString *key, NSString *value) { return [HeadroomText(key) isEqualToString:value]; }

BOOL HeadroomTake(const uint8_t *json, uint64_t len) {
    NSData *data = [NSData dataWithBytes:json length:(NSUInteger)len];
    id shown = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![shown isKindOfClass:NSDictionary.class]) return NO;
    g_shown = shown;
    return YES;
}

static NSString *line_of(HeadroomCommand command) {
#define HEADROOM_LINE(name, text) @text,
    return @[HEADROOM_COMMANDS(HEADROOM_LINE)][(NSUInteger)command];
#undef HEADROOM_LINE
}

HeadroomCommand HeadroomRefreshHere(void) {
    if (!HeadroomIs(@"agent", @"")) return HeadroomRefreshBoth;
    return HeadroomIs(@"screen", @"tokens") ? HeadroomRefreshTokens : HeadroomRefresh;
}

BOOL HeadroomCanRefresh(HeadroomCommand which) {
    BOOL asking = HeadroomYes(@"asking"), counting = HeadroomYes(@"counting");
    BOOL busy = which == HeadroomRefresh ? asking : which == HeadroomRefreshTokens ? counting : asking || counting;
    return HeadroomYes(@"up") && !busy && !HeadroomYes(@"first");
}

BOOL HeadroomHolds(HeadroomCommand command) {
    NSArray<NSString *> *words = [line_of(command) componentsSeparatedByString:@" "];
    return HeadroomIs(words[0], words.count > 1 ? words[1] : @"1");
}

NSString *HeadroomAmountsMode(void) { return HeadroomYes(@"counts_left") ? @"Left Now" : @"Used So Far"; }

void HeadroomDo(HeadroomCommand command) { HeadroomDoWith(command, @""); }

void HeadroomDoWith(HeadroomCommand command, NSString *value) {
    NSString *line = line_of(command);
    if (value.length) line = [NSString stringWithFormat:@"%@ %@", line, value];
    if (!g_lines) g_lines = [NSMutableArray new];
    [g_lines addObject:line];
    headroom_wake();
}

uint64_t headroom_action(uint8_t *out, uint64_t cap) {
    if (!g_lines.count) return 0;
    @autoreleasepool {
        NSData *data = [g_lines[0] dataUsingEncoding:NSUTF8StringEncoding];
        [g_lines removeObjectAtIndex:0];
        uint64_t n = MIN(data.length, cap);
        memcpy(out, data.bytes, n);
        return n;
    }
}

NSString *HeadroomString(const uint8_t *bytes, uint64_t len) {
    return [[NSString alloc] initWithBytes:bytes length:(NSUInteger)len encoding:NSUTF8StringEncoding] ?: @"";
}

NSImage *HeadroomSymbol(NSString *name, NSString *description) {
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:description];
    if (!image) NSLog(@"headroom: this macOS has no symbol named %@", name);
    return image ?: [NSImage new];
}
