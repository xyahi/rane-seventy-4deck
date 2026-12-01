import ctypes as c
import json
import re
import subprocess
import time
import threading
import os
from pathlib import Path
from direct_shift import DirectShift, KeyFrame
from protocol import snapshot_sysex
from shift_values import read_shifts
from fx_levels import read_levels


def bind(lib, name, result, *args):
    f = getattr(lib, name)
    f.restype, f.argtypes = result, args
    return f

p, u = c.c_void_p, c.c_uint32
cf = c.CDLL('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation')
midi = c.CDLL('/System/Library/Frameworks/CoreMIDI.framework/CoreMIDI')
label = bind(cf,'CFStringCreateWithCString',p,p,c.c_char_p,u)(None,b'Seventy RC2 display',0x08000100)
key = p.in_dll(midi,'kMIDIPropertyDisplayName')
get_name = bind(midi,'MIDIObjectGetStringProperty',c.c_int,u,p,c.POINTER(p))
get_text = bind(cf,'CFStringGetCString',c.c_bool,p,p,c.c_long,u)
release = bind(cf,'CFRelease',None,p)
targets = []
for i in range(midi.MIDIGetNumberOfDestinations()):
    dest = midi.MIDIGetDestination(i)
    name, buf = p(), c.create_string_buffer(256)
    if get_name(dest,key,c.byref(name)) == 0:
        if get_text(name,buf,256,0x08000100) and buf.value == b'Rane Seventy MIDI':
            targets.append(dest)
        release(name)
if len(targets) != 1:
    raise RuntimeError('Expected one Seventy MIDI destination')
client, port = u(), u()
assert bind(midi,'MIDIClientCreate',c.c_int,p,p,p,c.POINTER(u))(label,None,None,c.byref(client)) == 0
assert bind(midi,'MIDIOutputPortCreate',c.c_int,u,p,c.POINTER(u))(client,label,c.byref(port)) == 0
init = bind(midi,'MIDIPacketListInit',p,p)
add = bind(midi,'MIDIPacketListAdd',p,p,c.c_ulong,p,c.c_uint64,c.c_ulong,p)
send = bind(midi,'MIDISend',c.c_int,u,u,p)
pid = subprocess.check_output(['pgrep','-x','djay Pro'],text=True).strip()
seq = 0
last = None
metadata = ([None]*4,['--']*4,read_levels(''))
def refresh_metadata():
    global metadata
    while True:
        try:
            ui = subprocess.check_output(['../ax-time',pid],text=True,timeout=10)
        except (OSError, subprocess.SubprocessError):
            time.sleep(2)
            continue
        rates, keys = [], []
        for n in range(1,5):
            rate = re.search(r'AXButton ([-+.\d]+)%, 唱盘 '+str(n)+r' ',ui)
            note = re.search(r'AXButton 音调, 唱盘 '+str(n)+r'  ([^\n]+)',ui)
            rates.append(float(rate[1]) if rate else None)
            text = note[1].strip() if note else ''
            keys.append(text[-1].upper()+('b' if text.startswith('降') else '') if text and text[-1].upper() in 'ABCDEFG' else '--')
        metadata = rates, keys, read_levels(ui)
        time.sleep(2)

fast_keys = None
shifts = [None] * 4

def refresh_keys():
    global fast_keys
    helper = Path(__file__).with_name('key-reader').resolve()
    while True:
        try:
            with subprocess.Popen([helper, pid], stdout=subprocess.PIPE, text=True) as reader:
                for line in reader.stdout:
                    notes = []
                    for raw in json.loads(line):
                        match = re.fullmatch(r'(降|升)?\s*([A-Ga-g])([#b]?)(m?)', (raw or '').strip())
                        if match:
                            prefix, root, accidental, minor = match.groups()
                            notes.append(root.upper() + {'降':'b','升':'#'}.get(prefix, accidental) + minor)
                        else:
                            notes.append('--' if raw is not None else None)
                    if len(notes) == 4:
                        fast_keys = time.monotonic(), notes
        except (OSError, ValueError):
            pass
        fast_keys = None
        time.sleep(1)

direct_shift = DirectShift()
key_frame = KeyFrame()

def refresh_shifts():
    global shifts
    while True:
        try:
            if None in direct_shift.values:
                shifts = read_shifts(pid)
        except (OSError, ValueError, subprocess.SubprocessError):
            shifts = [None] * 4
        time.sleep(.25)

# Cache direct references to the FX sliders in a separate AX reader.
fast_levels = None
def refresh_levels():
    global fast_levels
    helper = Path(__file__).with_name('fx-sliders').resolve()
    while True:
        try:
            with subprocess.Popen([helper,pid],stdout=subprocess.PIPE,text=True) as reader:
                for line in reader.stdout:
                    begin,count,*values = map(int,line.split())
                    if count == 24 and len(values)==24:
                        groups = [[values[i:i+2] for i in range(base,base+6,2)] for base in range(0,24,6)]
                        fast_levels = begin,groups
                    else:
                        fast_levels = None
        except (OSError,ValueError):
            pass
        fast_levels = None
        time.sleep(1)

threading.Thread(target=direct_shift.listen,daemon=True).start()
threading.Thread(target=refresh_keys,daemon=True).start()
threading.Thread(target=refresh_shifts,daemon=True).start()
threading.Thread(target=refresh_levels,daemon=True).start()
threading.Thread(target=refresh_metadata,daemon=True).start()
while True:
    with open('state.json') as f:
        updated_ns = os.fstat(f.fileno()).st_mtime_ns
        state = json.load(f)
    rates,keys,levels = metadata
    notes = fast_keys
    if notes and time.monotonic() - notes[0] < .5:
        keys = [name or fallback for name, fallback in zip(notes[1], keys)]
    sample = fast_levels
    sample_ns = sample[0] if sample and time.time_ns()-sample[0]<500_000_000 else 0
    if sample_ns:
        levels=sample[1]
    current = direct_shift.values
    keys, offsets = key_frame.update(keys, [v if v is not None else fallback for v, fallback in zip(current, shifts)])
    state.update(speed=rates,key=keys,shift=offsets,selected_deck=None,fx_levels=levels)
    if state != last or time.monotonic() >= resend:
        data = snapshot_sysex(state,seq)
        buf = c.create_string_buffer(512)
        assert add(buf,512,init(buf),0,len(data),data)
        assert send(port,targets[0],buf)==0
        if seq == 0 or state != last:
            print(seq, state, time.time_ns(), updated_ns, sample_ns, flush=True)
        seq = (seq+1)&0xffffff
        last, resend = state,time.monotonic()+1
    time.sleep(.015)
