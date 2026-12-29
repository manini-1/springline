// The two ways between the app and these parts: what they should show, and what someone did in them.
#import "shared.h"

static NSDictionary<NSString *, id> *g_shown;
static NSMutableArray<NSString *> *g_lines;

BOOL SpringlineIsTold(void) { return g_shown != nil; }
id SpringlineValue(NSString *key) { return g_shown[key]; }
NSString *SpringlineText(NSString *key) { return [g_shown[key] description] ?: @""; }
BOOL SpringlineYes(NSString *key) { return [g_shown[key] boolValue]; }
BOOL SpringlineIs(NSString *key, NSString *value) { return [SpringlineText(key) isEqualToString:value]; }

BOOL SpringlineTake(const uint8_t *json, uint64_t len) {
    NSData *data = [NSData dataWithBytes:json length:(NSUInteger)len];
    id shown = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![shown isKindOfClass:NSDictionary.class]) return NO;
    g_shown = shown;
    return YES;
}

static NSString *line_of(SpringlineCommand command) {
#define SPRINGLINE_LINE(name, text) @text,
    return @[SPRINGLINE_COMMANDS(SPRINGLINE_LINE)][(NSUInteger)command];
#undef SPRINGLINE_LINE
}

SpringlineCommand SpringlineRefreshHere(void) {
    if (!SpringlineIs(@"agent", @"")) return SpringlineRefreshBoth;
    return SpringlineIs(@"screen", @"tokens") ? SpringlineRefreshTokens : SpringlineRefresh;
}

BOOL SpringlineCanRefresh(SpringlineCommand which) {
    BOOL asking = SpringlineYes(@"asking"), counting = SpringlineYes(@"counting");
    BOOL busy = which == SpringlineRefresh ? asking : which == SpringlineRefreshTokens ? counting : asking || counting;
    return SpringlineYes(@"up") && !busy && !SpringlineYes(@"first");
}

BOOL SpringlineHolds(SpringlineCommand command) {
    NSArray<NSString *> *words = [line_of(command) componentsSeparatedByString:@" "];
    return SpringlineIs(words[0], words.count > 1 ? words[1] : @"1");
}

NSString *SpringlineAmountsMode(void) { return SpringlineYes(@"counts_left") ? @"Left Now" : @"Used So Far"; }

void SpringlineDo(SpringlineCommand command) { SpringlineDoWith(command, @""); }

void SpringlineDoWith(SpringlineCommand command, NSString *value) {
    NSString *line = line_of(command);
    if (value.length) line = [NSString stringWithFormat:@"%@ %@", line, value];
    if (!g_lines) g_lines = [NSMutableArray new];
    [g_lines addObject:line];
    springline_wake();
}

uint64_t springline_action(uint8_t *out, uint64_t cap) {
    if (!g_lines.count) return 0;
    @autoreleasepool {
        NSData *data = [g_lines[0] dataUsingEncoding:NSUTF8StringEncoding];
        [g_lines removeObjectAtIndex:0];
        uint64_t n = MIN(data.length, cap);
        memcpy(out, data.bytes, n);
        return n;
    }
}

NSString *SpringlineString(const uint8_t *bytes, uint64_t len) {
    return [[NSString alloc] initWithBytes:bytes length:(NSUInteger)len encoding:NSUTF8StringEncoding] ?: @"";
}

NSImage *SpringlineSymbol(NSString *name, NSString *description) {
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:description];
    if (!image) NSLog(@"springline: this macOS has no symbol named %@", name);
    return image ?: [NSImage new];
}
