from functools import lru_cache
import io
import re
import subprocess
import tempfile
from pathlib import Path
from PIL import Image, ImageOps

@lru_cache(maxsize=64)
def recognize_shift(png):
    output=subprocess.run(['/opt/homebrew/bin/tesseract','stdin','stdout','--psm','7','-c','tessedit_char_whitelist=0123456789+-'],input=png,capture_output=True,timeout=3)
    value = output.stdout.decode().strip()
    if re.fullmatch(r'[+-]\d{1,2}|0', value) and abs(int(value)) <= 24:
        return int(value)
    return '--'

def read_shifts(pid):
    result = ['--']*4
    lines = subprocess.check_output([str(Path(__file__).with_name('shift-rects').resolve()),pid], text=True,timeout=5).splitlines()
    if len(lines) < 2:
        return result
    window, width = map(int, lines[0].split())
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory)/'window.png'
        subprocess.run(['screencapture','-x','-o',f'-l{window}',str(path)],check=True,timeout=4)
        with Image.open(path) as image:
            scale = image.width/width
            for line in lines[1:]:
                deck,x,y,w,h = map(int,line.split())
                if deck not in range(1,5):continue
                crop = image.crop(tuple(round(v*scale) for v in (x,y,x+w,y+h))).convert('L')
                crop = ImageOps.expand(ImageOps.invert(ImageOps.autocontrast(crop)).resize((w*6,h*6)),15,255)
                stream=io.BytesIO()
                crop.save(stream,format='PNG')
                result[deck-1] = recognize_shift(stream.getvalue())
    return result
