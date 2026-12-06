"""A win in the last half minute: four quick bell strokes going up (G5 B5 D6 G6) over a sleigh-bell shimmer.
Made in code, CC0. Writes a WAV:

    python3 tools/audio/make_close_call.py /tmp/close_call.wav && ffmpeg -i /tmp/close_call.wav -c:a libvorbis -q:a 3 assets/audio/close_call.ogg
"""
import math
import random
import struct
import sys
import wave

RATE = 32000
LEN = 3.2
NOTES = [(0.0, 784.0), (0.11, 987.8), (0.22, 1174.7), (0.33, 1568.0)]
PARTIALS = [(1.0, 1.0, 1.1), (2.0, 0.45, 0.6), (2.76, 0.25, 0.35), (5.4, 0.12, 0.15)]


def main(out):
    rnd = random.Random(7)
    n = int(RATE * LEN)
    data = [0.0] * n
    for start, f in NOTES:
        s0 = int(start * RATE)
        for i in range(s0, n):
            t = (i - s0) / RATE
            v = 0.0
            for r, a, d in PARTIALS:
                v += a * math.exp(-t / d) * math.sin(math.tau * f * r * t)
            data[i] += v * min(1.0, t / 0.002)
    jingle = 0.0
    for i in range(n):
        t = i / RATE
        if rnd.random() < 0.004 * math.exp(-t / 1.2):
            jingle = 1.0
        jingle *= 0.997
        data[i] += jingle * 0.25 * math.sin(math.tau * 4200.0 * t) * (rnd.random() * 0.5 + 0.5)
        data[i] *= min(1.0, (LEN - t) / 0.4)
    k = 0.7 / max(abs(v) for v in data)
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v * k * 32767)) for v in data))


if __name__ == "__main__":
    main(sys.argv[1])
