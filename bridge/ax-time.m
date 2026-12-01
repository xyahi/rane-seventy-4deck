#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
static id attr(AXUIElementRef e,CFStringRef k){CFTypeRef v=NULL;AXUIElementCopyAttributeValue(e,k,&v);return CFBridgingRelease(v);}
static void walk(AXUIElementRef e,int level){if(level>18)return; NSString *r=attr(e,kAXRoleAttribute), *d=attr(e,kAXDescriptionAttribute),*t=attr(e,kAXTitleAttribute);id v=attr(e,kAXValueAttribute); NSString *line=[NSString stringWithFormat:@"%@ %@ %@ %@",r,d?:@"",t?:@"",[v isKindOfClass:NSString.class]?v:@""]; if(line.length>17)printf("%*s%s\n",level,"",line.UTF8String); for(id c in attr(e,kAXChildrenAttribute)) walk((__bridge AXUIElementRef)c,level+1);}
int main(int argc,char **argv){@autoreleasepool{AXUIElementRef app=AXUIElementCreateApplication(atoi(argv[1]));walk((__bridge AXUIElementRef)[attr(app,kAXWindowsAttribute) firstObject],0);}}
