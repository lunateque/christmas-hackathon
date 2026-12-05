"""Sounds of the firework pranks (game/fireworks.gd), made in code (our own work, CC0). Standard library only, so it
runs anywhere; writes WAV straight into assets/audio (Audio loads .wav when there is no .ogg):
    fw_whistle   the rocket's rising whistle with a hiss of sparks, 1.6 s
    fw_bang      the burst: a thump, a bright crack and the crackle of falling sparks, 1.8 s
    fw_ring      dazed: a ringing in the ears and three cartoon bird chirps, 2.4 s
    fw_muffled   the bang through earmuffs: dull and short, 0.7 s

    python3 tools/audio/make_firework_sounds.py
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "audio")


def write(name, data, peak=0.89):
    m = max(1e-9, max(abs(v) for v in data))
    k = peak / m
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v * k)) * 32767)) for v in data))


def lowpass(data, cutoff):
    a = 1.0 - math.exp(-math.tau * cutoff / RATE)
    out, y = [], 0.0
    for v in data:
        y += a * (v - y)
        out.append(y)
    return out


def highpass(data, cutoff):
    lo = lowpass(data, cutoff)
    return [v - l for v, l in zip(data, lo)]


def fade(data, fin=0.005, fout=0.05):
    n = len(data)
    a, b = int(fin * RATE), int(fout * RATE)
    for i in range(min(a, n)):
        data[i] *= i / a
    for i in range(min(b, n)):
        data[n - 1 - i] *= i / b
    return data


def whistle(rnd):
    n = int(1.6 * RATE)
    out, ph = [], 0.0
    hiss = highpass([rnd.uniform(-1, 1) for _ in range(n)], 3000)
    for i in range(n):
        t = i / RATE
        f = 1100 + 1700 * (t / 1.6) ** 0.7 + 25 * math.sin(math.tau * 11 * t)
        ph += math.tau * f / RATE
        env = min(1.0, t / 0.08) * (1.0 - 0.35 * t / 1.6)
        out.append(0.55 * math.sin(ph) * env + 0.18 * math.sin(2 * ph) * env + 0.22 * hiss[i] * env)
    return fade(out, 0.01, 0.12)


def bang(rnd):
    n = int(1.8 * RATE)
    noise = [rnd.uniform(-1, 1) for _ in range(n)]
    body = lowpass(lowpass(noise, 900), 900)
    crack = highpass(noise, 1500)
    out = []
    for i in range(n):
        t = i / RATE
        thump = math.sin(math.tau * (70 - 30 * t) * t) * math.exp(-t / 0.18)
        out.append(1.6 * body[i] * math.exp(-t / 0.22) + 0.7 * crack[i] * math.exp(-t / 0.05) + 0.9 * thump)
    # falling sparks: short clicks thinning out
    for _ in range(140):
        t0 = 0.15 + rnd.random() ** 1.6 * 1.5
        i0 = int(t0 * RATE)
        amp = 0.5 * rnd.uniform(0.3, 1.0) * math.exp(-(t0 - 0.15) / 0.8)
        for j in range(int(0.004 * RATE)):
            if i0 + j < n:
                out[i0 + j] += amp * rnd.uniform(-1, 1) * (1 - j / (0.004 * RATE))
    return fade(out, 0.001, 0.2)


def ring(rnd):
    n = int(2.4 * RATE)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / 0.05) * math.exp(-t / 1.1)
        out.append(0.16 * math.sin(math.tau * 3150 * t) * env + 0.05 * math.sin(math.tau * 4410 * t) * env)
    # three birds: quick rising chirps, each a pair
    for k, t0 in enumerate((0.35, 0.95, 1.55)):
        for c in range(2):
            ts = t0 + c * 0.11
            i0 = int(ts * RATE)
            ph = 0.0
            for j in range(int(0.08 * RATE)):
                tt = j / RATE
                f = 2300 + 260 * k + 9000 * tt
                ph += math.tau * f / RATE
                e = math.sin(math.pi * tt / 0.08) ** 2
                if i0 + j < n:
                    out[i0 + j] += 0.45 * math.sin(ph) * e
    return fade(out, 0.005, 0.3)


def muffled(rnd):
    n = int(0.7 * RATE)
    noise = [rnd.uniform(-1, 1) for _ in range(n)]
    body = lowpass(lowpass(lowpass(noise, 300), 300), 300)
    out = []
    for i in range(n):
        t = i / RATE
        thump = math.sin(math.tau * (60 - 20 * t) * t) * math.exp(-t / 0.12)
        out.append(2.5 * body[i] * math.exp(-t / 0.15) + thump)
    return fade(out, 0.002, 0.15)


def main():
    rnd = random.Random(2026)
    write("fw_whistle", whistle(rnd), 0.7)
    write("fw_bang", bang(rnd))
    write("fw_ring", ring(rnd), 0.6)
    write("fw_muffled", muffled(rnd), 0.8)


if __name__ == "__main__":
    main()
