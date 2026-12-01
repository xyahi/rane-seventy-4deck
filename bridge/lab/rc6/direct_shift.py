import subprocess
import threading
import time
from pathlib import Path


class DirectShift:
    def __init__(self):
        self.values = (None,) * 4

    def listen(self):
        helper = Path(__file__).with_name('tonal').resolve()
        while True:
            try:
                with subprocess.Popen([helper], stdout=subprocess.PIPE, text=True) as reader:
                    for line in reader.stdout:
                        packet = bytes.fromhex(line)
                        for i in range(0, len(packet)-2, 3):
                            status, cc, value = packet[i:i+3]
                            if status == 0xb0 and 20 <= cc < 24 and value <= 127:
                                values = list(self.values)
                                values[cc-20] = round(value * 24 / 127 - 12)
                                self.values = tuple(values)
            except (OSError, ValueError):
                pass
            self.values = (None,) * 4
            time.sleep(1)


class KeyFrame:
    def __init__(self):
        self.pending = None
        self.visible = None

    def update(self, names, shifts):
        pair = tuple(names), tuple(shifts)
        now = time.monotonic()
        if pair != self.pending:
            self.pending = pair
            self.changed = now
        if self.visible is None or now - self.changed >= .055:
            self.visible = pair
        return [list(values) for values in self.visible]
