#include <CoreMIDI/CoreMIDI.h>
#include <stdio.h>
#include <unistd.h>
static void receive(const MIDIPacketList *list,void *a,void *b) {
    const MIDIPacket *p=&list->packet[0];
    for(unsigned i=0;i<list->numPackets;i++,p=MIDIPacketNext(p)) {
        for(int j=0;j<p->length;j++) printf("%02x ",p->data[j]);
        putchar('\n'); fflush(stdout);
    }
}
int main(void) {
    MIDIClientRef client; MIDIEndpointRef source,dest;
    CFStringRef name=CFSTR("Tonal");
    if(MIDIClientCreate(name,NULL,NULL,&client)||MIDIDestinationCreate(client,name,receive,NULL,&dest)||MIDISourceCreate(client,name,&source)) return 1;
    while(getppid()!=1) CFRunLoopRunInMode(kCFRunLoopDefaultMode,.1,false);
    return 0;
}
