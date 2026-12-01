#include <CoreMIDI/CoreMIDI.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <stdatomic.h>
#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
static AXUIElementRef clockButton[4];
static AXUIElementRef rateButton[4];
static AXUIElementRef bpmButton[4];
static char rateText[4][12];
static char clockText[4][8];
static id ax(AXUIElementRef el,CFStringRef key){
 CFTypeRef value=NULL;
 AXUIElementCopyAttributeValue(el,key,&value);
 return CFBridgingRelease(value);
}
static void locateClocks(void){
 NSRunningApplication *djay=[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.algoriddim.djay-iphone-free"].firstObject;
 if(!djay)return;
 AXUIElementRef app=AXUIElementCreateApplication(djay.processIdentifier);
 NSArray *wins=ax(app,kAXWindowsAttribute);
 if(wins.count){
 AXUIElementRef w=(__bridge AXUIElementRef)wins.firstObject;
 NSMutableArray *candidates=[NSMutableArray arrayWithArray:ax(w,kAXChildrenAttribute)?:@[]];
 for(id child in [candidates copy]){NSArray *nested=ax((__bridge AXUIElementRef)child,kAXChildrenAttribute);if(nested)[candidates addObjectsFromArray:nested];}
 for(id obj in candidates){
 AXUIElementRef e=(__bridge AXUIElementRef)obj;
 NSString *label=ax(e,kAXDescriptionAttribute);
 int deck=[[label componentsSeparatedByString:@" "].lastObject intValue]-1;
 if(deck<0||deck>=4)continue;
 if(!bpmButton[deck] && [[[label componentsSeparatedByString:@","] firstObject] doubleValue]>0 && ![label containsString:@"%"] && [[ax(e,kAXValueAttribute) description] hasSuffix:@"%"]) bpmButton[deck]=(AXUIElementRef)CFRetain(e);
 if([label containsString:@"%,"] && !rateButton[deck])rateButton[deck]=(AXUIElementRef)CFRetain(e);
 if(([label hasPrefix:@"Elapsed time,"] || [label hasPrefix:@"Remaining time,"]) && !clockButton[deck])clockButton[deck]=(AXUIElementRef)CFRetain(e);
 }}
 CFRelease(app);
}
static bool updateClocks(void){
 static double retry;
 if(CFAbsoluteTimeGetCurrent()>retry){for(int i=0;i<4;i++)if(!clockButton[i]||!rateButton[i]){locateClocks();break;}retry=CFAbsoluteTimeGetCurrent()+3;}
 bool changed=false;
 for(int i=0;i<4;i++){char next[8]="-:--";
 char rate[12]="--";
 if(rateButton[i]){
  NSString *value=ax(rateButton[i],kAXValueAttribute);
  if([value isKindOfClass:NSString.class] && [value hasSuffix:@"%"]){
   double speed=[value doubleValue];
   int tenths=(int)lround(speed*10);
   if(tenths==0)strcpy(rate,"0");
   else if(tenths%10==0)snprintf(rate,sizeof rate,"%+d",tenths/10);
   else snprintf(rate,sizeof rate,"%+.1f",tenths/10.0);
  }else{CFRelease(rateButton[i]);rateButton[i]=NULL;}
 }
 if(strcmp(rateText[i],rate)){strcpy(rateText[i],rate);changed=true;}
 if(clockButton[i]){
 NSString *value=ax(clockButton[i],kAXValueAttribute);
 int min,sec; if([value isKindOfClass:NSString.class]&&sscanf(value.UTF8String,"%d:%d",&min,&sec)==2 && min>=0 && min<=999 && sec>=0 && sec<60)snprintf(next,sizeof next,"%d:%02d",min,sec);
 if(!value){CFRelease(clockButton[i]);clockButton[i]=NULL;}
 }
 if(strcmp(clockText[i],next)){strcpy(clockText[i],next);changed=true;}
 }
 return changed;
}

static atomic_int state[32];
static void receive(const MIDIPacketList *list,void *ctx,void *unused){
 const MIDIPacket *p=&list->packet[0];
 for(unsigned n=0;n<list->numPackets;n++,p=MIDIPacketNext(p)){
  for(size_t j=0;j+2<p->length;j+=3){
   const unsigned char *m=p->data+j;
   if((m[0]==0x90||m[0]==0x80)&&m[1]>=36&&m[1]<68){
    atomic_store(&state[m[1]-36],m[0]==0x90&&m[2]?1:0);
   }
  }
 }
}
int main(){
 MIDIClientRef client; MIDIEndpointRef input,output;
 for(int k=0;k<32;k++)atomic_init(&state[k],-1);
 if(MIDIClientCreate(CFSTR("Offline lab"),NULL,NULL,&client)||MIDIDestinationCreate(client,CFSTR("OLEDLabLive"),receive,NULL,&output)||MIDISourceCreate(client,CFSTR("OLEDLabLive"),&input))return 1;
 NSString *last=nil;
 while(1){@autoreleasepool{
 CFRunLoopRunInMode(kCFRunLoopDefaultMode,.10,false);
 updateClocks();
 NSMutableArray *flags=[NSMutableArray new],*times=[NSMutableArray new],*bpms=[NSMutableArray new];
 for(int i=0;i<32;i++)[flags addObject:@(atomic_load(&state[i]))];
 for(int i=0;i<4;i++){[times addObject:@(clockText[i])];NSString *b=bpmButton[i]?ax(bpmButton[i],kAXDescriptionAttribute):nil;[bpms addObject:[b componentsSeparatedByString:@","].firstObject?:@"--"];}
 NSData *json=[NSJSONSerialization dataWithJSONObject:@{@"flags":flags,@"time":times,@"bpm":bpms} options:NSJSONWritingSortedKeys error:NULL];
 NSString *s=[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding];if(![last isEqual:s]){[json writeToFile:@"state.json" options:NSDataWritingAtomic error:NULL];last=s;}
 NSString *command=[NSString stringWithContentsOfFile:@"press" encoding:NSUTF8StringEncoding error:NULL];if(command){
 [[NSFileManager defaultManager]removeItemAtPath:@"press" error:NULL];int n=command.intValue;
 if(n>=36&&n<=68){ for(int down=1;down>=0;down--){MIDIPacketList l;MIDIPacket *p=MIDIPacketListInit(&l);UInt8 m[]={0x90,(UInt8)n,(UInt8)(down?127:0)};MIDIPacketListAdd(&l,sizeof l,p,0,3,m);MIDIReceived(input,&l);usleep(40000);} }}
 }}
}
