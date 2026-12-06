"""A bright two-note ding for a bucket set on the belt, made in code (our own work, CC0): two small bell tones
a fifth apart with a short metallic tick. Writes a WAV; tools/audio encodes it:

    python3 tools/audio/make_belt_ding.py /tmp/belt_ding.wav && oggenc -q 3 -o assets/audio/belt_ding.ogg /tmp/belt_ding.wav
"""
import math
import random
import struct
import sys
import wave

RATE = 32000
LEN = 1.1
NOTES = [(0.0, 1318.5), (0.075, 1975.5)]
PARTIALS = [(1.0, 1.0, 0.55), (2.0, 0.35, 0.25), (2.76, 0.22, 0.12), (5.4, 0.08, 0.05)]


def main(out):
    rnd = random.Random(7)
    n = int(RATE * LEN)
    data = []
    for i in range(n):
        t = i / RATE
        s = 0.0
        for start, f in NOTES:
            u = t - start
            if u < 0.0:
                continue
            attack = min(1.0, u / 0.003)
            for r, a, d in PARTIALS:
                s += attack * a * math.exp(-u / d) * math.sin(math.tau * f * r * u)
        if t < 0.01:
            s += (rnd.random() * 2.0 - 1.0) * 0.4 * (1.0 - t / 0.01)
        data.append(s)
    peak = max(abs(x) for x in data)
    gain = 0.79 / peak
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x * gain * 32767)) for x in data))


if __name__ == "__main__":
    main(sys.argv[1])
