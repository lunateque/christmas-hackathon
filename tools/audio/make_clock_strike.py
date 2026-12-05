"""One stroke of the tower clock's bell, made in code (our own work, CC0): additive synthesis of the partials of a
church bell (hum, prime, minor third, fifth, nominal and the upper partials), each with its own decay, plus a short
metallic strike. Writes a WAV; tools/audio encodes it:

    python3 tools/audio/make_clock_strike.py /tmp/clock_strike.wav && oggenc -q 3 -o assets/audio/clock_strike.ogg /tmp/clock_strike.wav
"""
import math
import random
import struct
import sys
import wave

RATE = 32000
LEN = 4.6
F = 146.8   # strike note D3

# (ratio to the strike note, amplitude, decay seconds)
PARTIALS = [(0.5, 0.55, 3.8), (1.0, 0.8, 2.6), (1.19, 0.45, 2.0), (1.5, 0.25, 1.6), (2.0, 0.7, 1.4),
            (2.52, 0.3, 0.9), (2.67, 0.25, 0.8), (3.01, 0.2, 0.6), (4.17, 0.15, 0.35), (5.43, 0.1, 0.22)]


def main(out):
    rnd = random.Random(12)
    n = int(RATE * LEN)
    data = []
    phases = [rnd.random() * math.tau for _ in PARTIALS]
    for i in range(n):
        t = i / RATE
        s = 0.0
        for (r, a, d), ph in zip(PARTIALS, phases):
            beat = 1.0 + 0.04 * math.sin(t * 2.1 * r)       # a slow shimmer, like a real bell
            s += a * beat * math.exp(-t / d) * math.sin(math.tau * F * r * t + ph)
        if t < 0.025:
            s += (rnd.random() * 2 - 1) * 0.5 * (1 - t / 0.025)
        s *= min(1.0, t / 0.002) * min(1.0, (LEN - t) / 0.3)
        data.append(s)
    peak = max(abs(v) for v in data)
    k = 0.7 / peak   # -3 dBFS
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v * k * 32767)) for v in data))


if __name__ == "__main__":
    main(sys.argv[1])
