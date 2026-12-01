#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
static id attr(AXUIElementRef e,CFStringRef key){CFTypeRef v=NULL;AXUIElementCopyAttributeValue(e,key,&v);return CFBridgingRelease(v);}
static void walk(AXUIElementRef e,int depth,CGRect window){
 if(depth>4)return;
 NSString *d=attr(e,kAXDescriptionAttribute);
 if([d hasPrefix:@"Key shift,"]){
   CGPoint pt;CGSize sz;id pos=attr(e,kAXPositionAttribute),size=attr(e,kAXSizeAttribute);
   if(pos&&size&&AXValueGetValue((__bridge AXValueRef)pos,kAXValueCGPointType,&pt)&&AXValueGetValue((__bridge AXValueRef)size,kAXValueCGSizeType,&sz)&&sz.width>0)
    printf("%d %.0f %.0f %.0f %.0f\n",[d componentsSeparatedByString:@" "].lastObject.intValue,pt.x-window.origin.x,pt.y-window.origin.y,sz.width,sz.height);
 }
 for(id child in attr(e,kAXChildrenAttribute))walk((__bridge AXUIElementRef)child,depth+1,window);
}
int main(int argc,char **argv){@autoreleasepool{
 int pid=atoi(argv[1]);for(NSDictionary *w in CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly,kCGNullWindowID))){
 if([w[@"kCGWindowOwnerPID"] intValue]!=pid||![w[@"kCGWindowName"] isEqual:@"djay Pro"])continue;
 CGRect bounds;CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)w[@"kCGWindowBounds"],&bounds);
 printf("%u %.0f\n",[w[@"kCGWindowNumber"] unsignedIntValue],bounds.size.width);
 AXUIElementRef a=AXUIElementCreateApplication(pid);id win=[attr(a,kAXWindowsAttribute) firstObject];if(win)walk((__bridge AXUIElementRef)win,0,bounds);CFRelease(a);break;
 }
}}
