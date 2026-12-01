import re

SLIDER = re.compile(r'^\s*AXSlider (Parameter|Wet/dry), FX ([123]), 唱盘 ([1-4])\s+([0-9.]+)%\s*$',re.M)

def read_levels(ui):
    slots = [[[0,0] for _ in range(3)] for _ in range(4)]
    for name,slot,deck,value in SLIDER.findall(ui):
        wet = name == 'Wet/dry'
        percent = min(100,max(0,float(value)))
        slots[int(deck)-1][int(slot)-1][int(wet)] = int(percent*(5 if wet else 4)/100+.5)
    return slots
