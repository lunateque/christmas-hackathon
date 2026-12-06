"""Synthesises dramatic CC0 orchestral-toy stingers for the Tree Raid and Mouse King arrival.
Mono 22050 Hz 16-bit WAV (matching make_firework_sounds.py, loaded directly by game/audio.gd).
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio"))


def write_wav(name: str, samples: list[float]) -> None:
    peak = max((abs(s) for s in samples), default=1.0)
    gain = 0.86 / max(peak, 1e-6)
    data = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * gain))
        data += struct.pack("<h", int(v * 32767.0))
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(bytes(data))
    print(f"Wrote {path} ({len(samples)/SR:.2f}s, {os.path.getsize(path)} bytes)")


def env_ad(t: float, a: float, d: float) -> float:
    if t < 0.0:
        return 0.0
    if t < a:
        return t / max(a, 1e-5)
    return math.exp(-(t - a) / max(d, 1e-5))


def make_raid_alarm() -> list[float]:
    # ~1.45 s: urgent Nutcracker toy-woodwind minor arpeggio + chittering mouse squeaks + crisp alert chime
    n = int(SR * 1.45)
    buf = [0.0] * n
    rng = random.Random(42)

    # Staccato minor warning motif: D5 (587.3), F5 (698.5), Ab5 (830.6), G5 (784.0), D5 (587.3)
    notes = [
        (0.00, 587.33, 0.14, 0.55),
        (0.14, 698.46, 0.14, 0.62),
        (0.28, 830.61, 0.18, 0.72),
        (0.46, 783.99, 0.24, 0.68),
        (0.72, 587.33, 0.45, 0.50),
    ]
    for t0, freq, dur, amp in notes:
        i0 = int(t0 * SR)
        i1 = min(n, int((t0 + dur + 0.12) * SR))
        for i in range(i0, i1):
            t = (i - i0) / SR
            e = env_ad(t, 0.008, dur * 0.65)
            # Reedy toy-clarion timbre (odd + subtle even harmonics)
            val = (
                math.sin(2 * math.pi * freq * t)
                + 0.42 * math.sin(2 * math.pi * freq * 2.0 * t)
                + 0.28 * math.sin(2 * math.pi * freq * 3.0 * t)
                + 0.12 * math.sin(2 * math.pi * freq * 5.0 * t)
            )
            buf[i] += val * e * amp

    # Urgent metallic sleigh/bell warning pulse
    for hit_t in [0.00, 0.28, 0.72]:
        i0 = int(hit_t * SR)
        for i in range(i0, min(n, i0 + int(0.45 * SR))):
            t = (i - i0) / SR
            e = env_ad(t, 0.003, 0.12)
            bell = (
                math.sin(2 * math.pi * 1174.66 * t)
                + 0.5 * math.sin(2 * math.pi * 2349.32 * t)
                + 0.35 * math.sin(2 * math.pi * 3135.96 * t)
            )
            buf[i] += bell * e * 0.26

    # Three frantic mouse scurrying squeak chirps layered over the tail
    for ch_t, f0, f1 in [(0.36, 1550.0, 2450.0), (0.56, 1700.0, 2650.0), (0.88, 1600.0, 2300.0)]:
        i0 = int(ch_t * SR)
        dur = 0.16
        phase = 0.0
        for i in range(i0, min(n, i0 + int(dur * SR))):
            t = (i - i0) / SR
            u = t / dur
            f = f0 + (f1 - f0) * math.sin(u * math.pi) + 90.0 * math.sin(2 * math.pi * 34.0 * t)
            phase += 2 * math.pi * f / SR
            e = math.sin(u * math.pi) ** 1.3
            buf[i] += (math.sin(phase) + 0.25 * math.sin(2 * phase)) * e * 0.24

    # Crisp toy snare roll accent at 0.0..0.35s
    for i in range(int(0.35 * SR)):
        t = i / SR
        e = env_ad(t, 0.02, 0.11)
        buf[i] += (rng.random() * 2.0 - 1.0) * e * 0.12

    # Smooth tail fade-out
    fade = int(0.08 * SR)
    for k in range(fade):
        buf[n - 1 - k] *= k / fade
    return buf


def make_boss_arrive() -> list[float]:
    # ~2.35 s: deep dramatic Nutcracker Mouse King brass/organ chord + cathedral bell + sinister royal drum roll
    n = int(SR * 2.35)
    buf = [0.0] * n
    rng = random.Random(98)

    # 1. Deep royal timpani + sub-bass impact at 0.0s and 0.42s
    for hit_t, f_start, f_end, amp in [(0.00, 145.0, 58.0, 0.95), (0.42, 130.0, 52.0, 0.82)]:
        i0 = int(hit_t * SR)
        phase = 0.0
        for i in range(i0, min(n, i0 + int(0.85 * SR))):
            t = (i - i0) / SR
            f = f_end + (f_start - f_end) * math.exp(-t / 0.065)
            phase += 2 * math.pi * f / SR
            e = env_ad(t, 0.005, 0.24)
            thump = math.sin(phase) + 0.35 * math.sin(phase * 1.52)
            click = (rng.random() * 2.0 - 1.0) * math.exp(-t / 0.015) * 0.45
            buf[i] += (thump + click) * e * amp

    # 2. Menacing low brass / organ chord (D2, A2, D3, F3 -> dramatic minor tension + tritone Ab3 accent)
    brass_notes = [
        (0.02, 73.42, 1.95, 0.55),   # D2
        (0.02, 110.00, 1.90, 0.44),  # A2
        (0.04, 146.83, 1.85, 0.40),  # D3
        (0.06, 174.61, 1.80, 0.34),  # F3 (dark minor third)
        (0.42, 207.65, 1.45, 0.36),  # Ab3 (ominous royal tritone)
        (0.88, 220.00, 1.25, 0.38),  # A3 (dominant tension resolve)
    ]
    for t0, freq, dur, amp in brass_notes:
        i0 = int(t0 * SR)
        i1 = min(n, int((t0 + dur) * SR))
        for i in range(i0, i1):
            t = (i - i0) / SR
            u = t / dur
            # Swell in, sustain, decay
            a_env = min(1.0, t / 0.09) * (1.0 - max(0.0, (u - 0.62) / 0.38) ** 1.4)
            # Brass-like warm sawtooth approximation with slight detuned chorus
            val = 0.0
            for k in range(1, 7):
                val += (1.0 / (k ** 0.9)) * math.sin(2 * math.pi * freq * k * t)
            val += 0.35 * math.sin(2 * math.pi * (freq * 1.004) * t)
            buf[i] += val * a_env * amp * 0.45

    # 3. Dark cathedral bell toll at 0.02s and high eerie royal shimmer at 0.44s
    for hit_t, base_f, amp in [(0.02, 293.66, 0.52), (0.44, 440.00, 0.32)]:
        i0 = int(hit_t * SR)
        partials = [(0.5, 0.35, 1.5), (1.0, 1.0, 1.15), (1.2, 0.65, 0.9), (1.5, 0.45, 0.7), (2.0, 0.55, 0.55), (2.76, 0.28, 0.35)]
        for i in range(i0, min(n, i0 + int(1.9 * SR))):
            t = (i - i0) / SR
            s = 0.0
            for ratio, pamp, pdec in partials:
                s += pamp * math.sin(2 * math.pi * base_f * ratio * t) * math.exp(-t / pdec)
            buf[i] += s * min(1.0, t / 0.004) * amp * 0.48

    # 4. Crisp toy-soldier snare crescendo (0.15s..0.85s)
    lp = 0.0
    for i in range(int(0.12 * SR), int(0.95 * SR)):
        t = (i - int(0.12 * SR)) / SR
        u = t / 0.83
        roll = 0.55 + 0.45 * math.sin(2 * math.pi * 16.0 * t)
        nz = rng.random() * 2.0 - 1.0
        lp = lp * 0.65 + nz * 0.35
        env = (u ** 1.1) * (1.0 - max(0.0, (u - 0.82) / 0.18))
        buf[i] += (nz - lp * 0.5) * roll * env * 0.16

    # Smooth tail fade-out
    fade = int(0.12 * SR)
    for k in range(fade):
        buf[n - 1 - k] *= k / fade
    return buf


if __name__ == "__main__":
    write_wav("raid_alarm.wav", make_raid_alarm())
    write_wav("boss_arrive.wav", make_boss_arrive())
