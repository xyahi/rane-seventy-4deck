#define ON_DEVICE
#include "display.c"

static int symbol(unsigned c) {
    if(c>='A' && c<='Z') return c-'A';
    return c>='2' && c<='7' ? c-'2'+26 : -1;
}

static int decode(const volatile char *s, unsigned chars, uint8_t *o, unsigned length) {
    unsigned used=0, bits=0, acc=0;
    for(unsigned i=0;i<chars;++i) {
        int n=symbol(s[i]);
        if(n<0) return 0;
        acc=(acc<<5)|(unsigned)n; bits+=5;
        if(bits>=8) {
            bits-=8;
            if(used>=length) return 0;
            o[used++]=(uint8_t)(acc>>bits);
        }
    }
    return used==length && !(acc&((1u<<bits)-1)) && s[chars]==0;
}
static uint32_t crc_byte(uint32_t c,uint8_t v) {
    c^=v;
    for(int i=0;i<8;i++) c=(c>>1)^((0u-(c&1u))&0xedb88320u);
    return c;
}
static char *decimal(char *p,unsigned v) {
    if(v>=1000)*p++='0'+v/1000%10;
    if(v>=100)*p++='0'+v/100%10;
    if(v>=10)*p++='0'+v/10%10;
    *p++='0'+v%10; *p=0; return p;
}
static void unknown(char *p){p[0]='-';p[1]='-';p[2]=0;}
static void unpack(struct deck *d,const uint8_t b[8],uint8_t *selected,unsigned id) {
    unsigned time=(b[0]<<10)|(b[1]<<2)|(b[2]>>6);
    unsigned bpm=((b[2]&63)<<8)|b[3];
    unsigned speed=(b[4]<<3)|(b[5]>>5);
    unsigned key=((b[5]&31)<<1)|(b[6]>>7);
    unsigned shift=(b[6]>>1)&63;
    d->stems=((b[6]&1)<<3)|(b[7]>>5);
    d->fx=(b[7]>>2)&7; d->sync=(b[7]>>1)&1;
    if(b[7]&1)*selected=id+1;
    char *p;
    if(time>=60000) unknown(d->time);
    else {p=decimal(d->time,time/60);*p++=':';*p++='0'+time%60/10;*p++='0'+time%10;*p=0;}
    if(bpm>9999)unknown(d->bpm);
    else {p=decimal(d->bpm,bpm/10);*p++='.';*p++='0'+bpm%10;*p=0;}
    d->direction=0;
    if(speed>2000)unknown(d->rate);
    else {
        p=d->rate;
        *p++=speed<1000?'-':(speed==1000?'~':'+');
        d->direction=speed<1000?1:(speed>1000?2:0);
        unsigned value=speed<1000?1000-speed:speed-1000;
        p=decimal(p,value/10); if(value%10){*p++='.';*p++='0'+value%10;}
        *p++='%';*p=0;
    }
    if(key>=42)unknown(d->key);
    else {p=d->key;*p++='A'+key/6;if(key%6>=2)*p++=key%6<4?'#':'b';if(key&1)*p++='m';*p=0;}
    if(shift>48)unknown(d->shift);
    else {p=d->shift;if(shift!=24)*p++=shift<24?'-':'+';decimal(p,shift<24?24-shift:shift-24);}
}

typedef char snapshot_rows[2][3][14];

static int decode_page(snapshot_rows rows,struct page *p) {
    const uint8_t order[4]={2,0,1,3};
    unsigned version=rows[0][2][0];
    uint32_t previous=0, combined_crc=~0u, expected_crc=0;
    p->selected=0;
    for(unsigned side=0;side<2;++side) {
        uint8_t tag[7],payload[8];
        if ((version!='Q' && version!='V') || rows[side][2][0]!=version ||
            !decode(rows[side][2]+1,12,tag,7)) return 0;
        uint32_t seq=tag[0], levels=0;
        uint32_t crc=crc_byte(crc_byte(~0u,0x51),side);
        if(version=='V') {
            levels=((uint32_t)tag[1]<<24)|((uint32_t)tag[2]<<16)|(tag[3]<<8)|tag[4];
            if(levels>>30)return 0;
            for(unsigned k=0;k<5;++k)combined_crc=crc_byte(combined_crc,tag[k]);
            expected_crc=(expected_crc<<16)|(tag[5]<<8)|tag[6];
        } else {
            seq=(seq<<16)|(tag[1]<<8)|tag[2];
            for(unsigned k=0;k<3;++k)crc=crc_byte(crc,tag[k]);
        }
        if(side && seq!=previous)return 0;
        previous=seq;
        for(unsigned j=0;j<2;++j) {
            const char *row=rows[side][j];
            if(!decode(row,13,payload,8) || (payload[0]&0xc0))return 0;
            if(p->selected && (payload[7]&1))return 0;
            unsigned id=order[side*2+j];
            struct deck *deck=&p->deck[id];
            unpack(deck,payload,&p->selected,id);
            for(unsigned k=0;k<13;++k) {
                if(version=='V')combined_crc=crc_byte(combined_crc,row[k]);
                else crc=crc_byte(crc,row[k]);
            }
            for(unsigned slot=0;slot<3;++slot) {
                unsigned level=(levels>>(25-5*(3*j+slot)))&31;
                if(level>=30)return 0;
                deck->dots[slot]=level/6;
                deck->wet[slot]=level%6;
            }
        }
        if(version=='Q' && ~crc!=(((uint32_t)tag[3]<<24)|((uint32_t)tag[4]<<16)|(tag[5]<<8)|tag[6]))return 0;
    }
    return version=='Q' || ~combined_crc==expected_crc;
}

static int read_page(struct page *p) {
    snapshot_rows rows;
    for(unsigned side=0;side<2;++side) {
        uintptr_t base=side?0x200071ac:0x20006f44;
        for(unsigned row=0;row<3;++row) {
            const volatile char *label=(const volatile char *)(base+0x44*row);
            for(unsigned k=0;k<14;++k)rows[side][row][k]=label[k];
        }
    }
    return decode_page(rows,p);
}

typedef void (*flush_fn)(void *);
#define STOCK_FLUSH ((flush_fn)(uintptr_t)0x1000fc5f)
__attribute__((section(".entry")))
void send_page(void *screen) {
    if(*(volatile uint8_t*)0x1008606d!=1 || !*(volatile uint8_t*)0x20006cd8 || !*(volatile uint8_t*)0x20007330) {
        STOCK_FLUSH(screen);
        return;
    }
    struct page page;
    if(!read_page(&page)) {
        STOCK_FLUSH(screen);
        return;
    }
    // Stock Software FX button selections, before the paddle enable gate.
    const volatile uint8_t *selected_slots = (const volatile uint8_t *)0x10085fdc;
    for (unsigned bank = 0; bank < 2; ++bank) {
        unsigned mask = 0;
        for (unsigned slot = 0; slot < 3; ++slot) {
            if (selected_slots[bank * 24 + slot]) mask |= 1u << slot;
        }
        page.deck[bank].fx = mask;
    }
    // With no explicit deck assignment, mirror the stock BPM focus outline.
    // The top border at y=51 is clear in the native (active-low) buffer.
    if (!page.selected) {
        const uint8_t *native = *(const uint8_t * const *)((uintptr_t)screen + 8);
        unsigned left = 0, right = 0;
        for (unsigned x = 12; x < 24; ++x) {
            left |= native[6*128+x] & 8;
            right |= native[6*128+127-x] & 8;
        }
        if (!!left != !!right) page.selected = left ? 2 : 1;
    }
    void (*send_byte)(uintptr_t,unsigned)=(void (*)(uintptr_t,unsigned))(uintptr_t)0x1000fbe5;
    send_byte(0x1c000000,0x21);
    send_byte(0x1c000000,0);
    send_byte(0x1c000000,127);
    uint8_t pixels[256];
    for(unsigned y=0;y<64;y+=16) {
        struct band band={pixels,y};
        draw_band(&band,&page);
        for(unsigned i=0;i<sizeof pixels;++i)send_byte(0x1c000004,(uint8_t)~pixels[i]);
    }
}

// Each of the three 32-byte native fields carries two 13-character values.
// All six widget strings belong to the stock application. Commit only after
// validating both halves, before returning to the display loop.
__attribute__((used,noinline))
int commit_snapshot(const char *fields, uintptr_t host) {
    if((unsigned char)fields[-1]!=2) return 0;
    uintptr_t const *routes=(uintptr_t const *)0x10016f10;
    if(routes[0x54/4]!=host || routes[0x58/4]!=host) return 1;
    char rows[2][3][14];
    for(unsigned row=0; row<3; ++row) {
        const char *f=fields+32*row;
        if(f[0]!='Q' || (f[1]!='2' && f[1]!='6') || f[1]!=fields[1] || f[28]!=0) return 1;
        for(unsigned side=0; side<2; ++side) {
            for(unsigned k=0;k<13;++k) rows[side][row][k]=f[2+13*side+k];
            rows[side][row][13]=0;
        }
    }
    struct page checked;
    if(rows[0][2][0]!=(fields[1]=='6'?'V':'Q') || !decode_page(rows,&checked))return 1;
    typedef void (*set_label)(uintptr_t,const char *);
    set_label set=(set_label)(uintptr_t)0x1001253d;
    for(unsigned side=0;side<2;++side)
        for(unsigned row=0;row<3;++row)
            set((side?0x20007178u:0x20006f10u)+0x44*row,rows[side][row]);
    return 1;
}
