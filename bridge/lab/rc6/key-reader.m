#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#include <unistd.h>

static id attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    AXUIElementCopyAttributeValue(element, name, &value);
    return CFBridgingRelease(value);
}

static void locate(AXUIElementRef element, NSUInteger depth, NSMutableDictionary *buttons) {
    if (depth > 18 || buttons.count == 4) return;
    NSString *desc = attribute(element, kAXDescriptionAttribute);
    if ([desc hasPrefix:@"音调, 唱盘 "]) {
        NSInteger deck = [desc componentsSeparatedByString:@" "].lastObject.intValue;
        if (deck >= 1 && deck <= 4 && !buttons[@(deck)] &&
            [attribute(element, kAXValueAttribute) isKindOfClass:NSString.class])
            buttons[@(deck)] = (__bridge id)element;
    }
    for (id child in attribute(element, kAXChildrenAttribute))
        locate((__bridge AXUIElementRef)child, depth + 1, buttons);
}

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    AXUIElementRef app = AXUIElementCreateApplication(atoi(argv[1]));
    NSMutableDictionary *buttons = [NSMutableDictionary new];
    double nextScan = 0;
    while (getppid() != 1) { @autoreleasepool {
        if (buttons.count < 4 && CFAbsoluteTimeGetCurrent() >= nextScan) {
            id window = [attribute(app, kAXWindowsAttribute) firstObject];
            if (window) locate((__bridge AXUIElementRef)window, 0, buttons);
            nextScan = CFAbsoluteTimeGetCurrent() + 2;
        }
        NSMutableArray *values = [NSMutableArray new];
        for (NSInteger deck = 1; deck <= 4; deck++) {
            id button = buttons[@(deck)];
            id value = button ? attribute((__bridge AXUIElementRef)button, kAXValueAttribute) : nil;
            if (![value isKindOfClass:NSString.class]) {
                [buttons removeObjectForKey:@(deck)];
                value = NSNull.null;
            }
            [values addObject:value];
        }
        NSData *data = [NSJSONSerialization dataWithJSONObject:values options:0 error:NULL];
        fwrite(data.bytes, 1, data.length, stdout);
        putchar('\n'); fflush(stdout);
        usleep(40000);
    }}
    CFRelease(app);
    return 0;
}
