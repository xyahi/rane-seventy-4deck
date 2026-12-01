#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#include <unistd.h>
#include <time.h>

static id attribute(AXUIElementRef element, CFStringRef key) {
    CFTypeRef value = NULL;
    AXUIElementCopyAttributeValue(element,key,&value);
    return CFBridgingRelease(value);
}
static void locate(AXUIElementRef e, unsigned depth, NSMutableDictionary *slots) {
    if (depth>18 || slots.count==24) return;
    NSString *desc=attribute(e,kAXDescriptionAttribute);
    BOOL wet=[desc hasPrefix:@"Wet/dry, FX "];
    if (wet || [desc hasPrefix:@"Parameter, FX "]) {
        NSArray *words=[desc componentsSeparatedByString:@" "];
        int deck=[words.lastObject intValue], slot=words.count>=3?[words[2] intValue]:0;
        if(deck>=1 && deck<=4 && slot>=1 && slot<=3 &&
           [attribute(e,kAXRoleAttribute) isEqualToString:@"AXSlider"])
            slots[@((deck-1)*6+(slot-1)*2+wet)]=(__bridge id)e;
    }
    for(id child in attribute(e,kAXChildrenAttribute))
        locate((__bridge AXUIElementRef)child,depth+1,slots);
}
int main(int argc,char **argv) {
    if(argc!=2)return 1;
    AXUIElementRef app=AXUIElementCreateApplication(atoi(argv[1]));
    NSMutableDictionary *slots=[NSMutableDictionary new];
    double nextScan=0;
    while(getppid()!=1) { @autoreleasepool {
        double now=CFAbsoluteTimeGetCurrent();
        if(slots.count<24 && now>=nextScan) {
            id window=[attribute(app,kAXWindowsAttribute) firstObject];
            if(window)locate((__bridge AXUIElementRef)window,0,slots);
            nextScan=CFAbsoluteTimeGetCurrent()+2;
        }
        int levels[24]={0};
        struct timespec begin; clock_gettime(CLOCK_REALTIME,&begin);
        for(NSNumber *key in slots.allKeys) {
            int idx=key.intValue;
            id value=attribute((__bridge AXUIElementRef)slots[key],kAXValueAttribute);
            if(![value isKindOfClass:NSString.class] || ![value hasSuffix:@"%"]) {
                [slots removeObjectForKey:key]; continue;
            }
            levels[idx]=lround(fmin(100,fmax(0,[value doubleValue]))*(idx%2?5:4)/100.);
        }
        printf("%lld %lu",(long long)begin.tv_sec*1000000000+begin.tv_nsec,(unsigned long)slots.count);
        for(int i=0;i<24;i++)printf(" %d",levels[i]);
        putchar('\n');fflush(stdout);
        usleep(30000);
    }}
    CFRelease(app);return 0;
}
