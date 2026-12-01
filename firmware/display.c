#include <stdint.h>
#include <stddef.h>

struct deck {
    uint8_t sync, stems, fx, direction, dots[3], wet[3];
    char rate[8], time[8], bpm[8], key[5], shift[5];
};

struct page {
    uint8_t selected;
    struct deck deck[4];
};

static const uint8_t font[][5] = {
#include "font.inc"
};

struct band { uint8_t *pixels; unsigned y; };

static void dot(struct band *image, unsigned x, unsigned y, int on) {
    y -= image->y;
    if (x >= 128 || y >= 16) return;
    uint8_t *cell = &image->pixels[(y / 8) * 128 + x];
    uint8_t mask = 1u << (y % 8);
    if (on) *cell |= mask;
    else *cell &= (uint8_t)~mask;
}

static int width(const char *s, size_t limit) {
    int w = 0;
    for (size_t i = 0; i < limit && s[i]; ++i) w += s[i]=='m' ? 6 : 4;
    return w ? w-1 : 0;
}

static void label(struct band *image,int x,int y,const char *s,size_t cap,int ink) {
    for (size_t i=0; i<cap && s[i]; ++i) {
        unsigned c=(unsigned char)s[i], w=c=='m'?5:3;
        if(c<32 || c>126) return;
        for(unsigned row=0;row<5;++row)
            for(unsigned k=0;k<w;++k)
                if(font[c-32][row] & (1u<<(w-1-k))) dot(image,x+k,y+row,ink);
        x+=w+1;
    }
}

static void center(struct band *im,int x,int y,const char *s,size_t cap,int ink) {
    label(im,x+16-width(s,cap)/2,y,s,cap,ink);
}

static void draw_band(struct band *im,const struct page *p) {
    const uint8_t order[]={2,0,1,3};
    for(unsigned i=0;i<256;++i) im->pixels[i]=0;
    for(int col=0; col<4; ++col) {
        int x=32*col, id=order[col];
        const struct deck *d=&p->deck[id];
        if(col) for(unsigned y=im->y;y<im->y+16;++y) dot(im,x,y,1);
        if(im->y==0) {
        if(d->sync) for(int y=2;y<=10;++y) for(int k=12;k<=20;++k) dot(im,x+k,y,1);
        char number='1'+id;
        center(im,x,4,&number,1,!d->sync);
        if(d->direction==1 || d->direction==2) {
            for(int i=0;i<=2;++i) for(int j=-i;j<=i;++j)
                dot(im,x+(d->direction==1?5+i:27-i),6+j,1);
        }
        }
        if(im->y<=16) center(im,x,13,d->rate,sizeof d->rate,1);
        if(im->y==16) center(im,x,22,d->time,sizeof d->time,1);
        if (im->y == 16 || im->y == 32) {
            for (unsigned slot = 0; slot < 3; ++slot) {
                unsigned left = x + 4 + 9 * slot;
                for (unsigned k = 0; k < d->dots[slot]; ++k) dot(im,left+2*k,28,1);
                for (unsigned k = 0; k < 7; ++k) {
                    dot(im,left+k,30,1);
                    dot(im,left+k,33,1);
                    if (k == 0 || k == 6 || k <= d->wet[slot]) {
                        dot(im,left+k,31,1);
                        dot(im,left+k,32,1);
                    }
                    if (d->fx & (1u<<slot)) dot(im,left+k,35,1);
                }
            }
        }
        if(im->y==32 && p->selected==id+1) {
            for(int y=-4;y<=4;++y) {
                int left=3+(y<0?-y:y);
                for(int k=left;k<=29;++k)
                    if(k==left || k==29 || y==-4 || y==4) dot(im,x+(col<2?k:32-k),42+y,1);
            }
        }
        if(im->y==32) center(im,x,40,d->bpm,sizeof d->bpm,1);
        if(im->y!=48) continue;
        for(int j=0;j<4;++j) for(int y=0;y<5;++y) {
            int edge=y==0||y==4?1:0;
            for(int k=edge;k<=4-edge;++k)
                if(edge || k==0 || k==4 || (d->stems & (1u<<j))) dot(im,x+5+6*j+k,49+y,1);
        }
        label(im,x+5,57,d->key,sizeof d->key,1);
        label(im,x+28-width(d->shift,sizeof d->shift),57,d->shift,sizeof d->shift,1);
    }
}

#ifndef ON_DEVICE
void four_columns(uint8_t *image,const struct page *page) {
    for(unsigned y=0;y<64;y+=16) {
        struct band part={image+y*16,y};
        draw_band(&part,page);
    }
}
#endif
