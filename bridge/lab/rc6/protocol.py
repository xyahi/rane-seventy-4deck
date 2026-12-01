"""Two stock FX-name messages per snapshot. Printable uppercase base32 survives the stock widgets."""
import base64,zlib
ALPHABET='ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'
KEYS=[a+b+c for a in 'ABCDEFG' for b in ('','#','b') for c in ('','m')]
def number(s,scale,low,high):
 try:
  v=round(float(s)*scale)
 except (TypeError,ValueError,OverflowError):return high+1
 return v if low<=v<=high else high+1
def names(state,seq):
 rows=[]
 for deck in range(4):
  s=state; clock=s['time'][deck].split(':')
  try:
   minutes,sec=map(int,clock)
   time=minutes*60+sec if 0<=minutes<=999 and 0<=sec<60 else 65535
  except ValueError:time=65535
  speed=number(s['speed'][deck],10,-1000,1000)+1000
  bpm=number(s['bpm'][deck],10,0,9999)
  key=s['key'][deck]
  shift=number(s['shift'][deck],1,-24,24)+24
  f=s['flags']
  bits=lambda a:sum(v<<j for j,v in enumerate(a))
  assert len(f)==32 and set(f)<={0,1}
  values=[(time,16),(bpm,14),(speed,11),(KEYS.index(key) if key in KEYS else 63,6),(shift,6),(bits(f[4*deck:4*deck+4]),4),(bits(f[20+3*deck:23+3*deck]),3),(f[16+deck],1),(s.get('selected_deck')==deck+1,1)]
  word=0
  for v,n in values:word=(word<<n)|v
  rows.append(base64.b32encode(word.to_bytes(8,'big')).decode().rstrip('='))
 sides=[]
 for side,(a,b) in enumerate([(2,0),(1,3)]):
  pair=rows[a]+rows[b]
  tag=bytes([0x51,side])+seq.to_bytes(3,'big')+pair.encode()
  crc=zlib.crc32(tag)
  meta='Q'+base64.b32encode(seq.to_bytes(3,'big')+crc.to_bytes(4,'big')).decode().rstrip('=')
  sides.append([rows[a],rows[b],meta])
 return sides

def snapshot(state, seq):
    """Three native labels, all four decks delivered in one MIDI message."""
    left, right = names(state, seq)
    if 'fx_levels' not in state:
        return ['Q2' + a + b for a, b in zip(left, right)]
    sides = [left, right]
    tags = []
    checksum = 0
    for side, decks in enumerate(((2,0),(1,3))):
        word = 0
        for deck in decks:
            for dots, wet in state['fx_levels'][deck]:
                if not (0 <= dots <= 4 and 0 <= wet <= 5):
                    raise ValueError('FX level outside display range')
                word = (word << 5) | (6*dots + wet)
        tag = bytes([seq & 255]) + word.to_bytes(4,'big')
        tags.append(tag)
        checksum = zlib.crc32(tag + ''.join(sides[side][:2]).encode('ascii'),checksum)
    digest = checksum.to_bytes(4,'big')
    for side in range(2):
        tag = tags[side] + digest[2*side:2*side+2]
        sides[side][2] = 'V'+base64.b32encode(tag).decode().rstrip('=')
    return ['Q6' + a + b for a,b in zip(left,right)]

def snapshot_sysex(state, seq):
    """Return one complete RC2 MIDI SysEx message without opening a MIDI port."""
    rows = snapshot(state, seq)
    fields = b''.join(row.encode('ascii').ljust(32, b'\0') for row in rows)
    # Native transport uses consecutive little-endian seven-bit groups.
    value = int.from_bytes(bytes([2]) + fields, 'little')
    header = bytes.fromhex('f0 00 00 17 00 20 05 0a 00 71 00 6f')
    return header + bytes((value >> offset) & 127 for offset in range(0, 776, 7)) + b'\xf7'

def reconnect_sysex(state, first_sequence):
    """Send both messages in order when restarting an interrupted stream."""
    return (snapshot_sysex(state, first_sequence),
            snapshot_sysex(state, (first_sequence + 1) & 0xffffff))
