#!/usr/bin/env python3
"""Generates the placeholder game SFX into assets/audio/sfx/ (mono, 22.05 kHz, 16-bit).

Procedural synthesis written for this project (no external assets, no licence issues).
Peaks are normalised to 0.5 (about -6 dBFS) to leave mixing headroom. Replace with authored
sounds later; keep the file names so the .tres data keeps working.

    python3 tools/generate_sfx.py
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "sfx")
rng = random.Random(11)  # deterministic output


def write(name, samples, peak=0.5):
    top = max(abs(s) for s in samples) or 1.0
    data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s / top * peak)) * 32767)) for s in samples)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data)


def env(t, length, attack=0.01, power=2.0):
    if t < 0.0 or t >= length:
        return 0.0
    if attack > 0.0 and t < attack:
        return t / attack
    return max(0.0, 1.0 - (t - attack) / max(1e-6, length - attack)) ** power


def lowpass(samples, alpha):
    out, y = [], 0.0
    for s in samples:
        y += alpha * (s - y)
        out.append(y)
    return out


def highpass(samples, alpha):
    out, y, prev_x = [], 0.0, 0.0
    for s in samples:
        y = alpha * (y + s - prev_x)
        prev_x = s
        out.append(y)
    return out


def bandpass(samples, lp_alpha, hp_alpha):
    return highpass(lowpass(samples, lp_alpha), hp_alpha)


def cast_frost():
    """Crisp icy wind whoosh + micro ice-crystal crackle (no cartoon rising whistle)."""
    length = 0.38
    n = int(RATE * length)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    # Swept icy air: bright high-mid noise band that breathes forward and cools off.
    airy = bandpass(raw, 0.52, 0.72)
    hiss = highpass(raw, 0.88)

    # Staggered tiny ice-crystal formation crackles (very short, delicate, inharmonic).
    sparkles = [0.0] * n
    shard_specs = [
        (0.008, 3150.0, 0.022, 0.35),
        (0.026, 4420.0, 0.018, 0.30),
        (0.048, 2790.0, 0.028, 0.25),
        (0.075, 5180.0, 0.016, 0.22),
        (0.110, 3840.0, 0.024, 0.18),
    ]
    for start_t, freq, dur, amp in shard_specs:
        start_i = int(start_t * RATE)
        for j in range(int(dur * RATE)):
            idx = start_i + j
            if idx >= n:
                break
            dt = j / RATE
            e = math.exp(-dt / (dur * 0.28))
            sparkles[idx] += amp * e * (math.sin(2 * math.pi * freq * dt)
                                        + 0.45 * math.sin(2 * math.pi * freq * 1.47 * dt))

    # Crisp cold snap at launch + breathy icy whoosh body.
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        whoosh_e = env(t, length, 0.025, 1.8)
        snap_e = math.exp(-t * 48.0)
        freq = 170.0 - 95.0 * min(1.0, t / 0.09)
        phase += 2 * math.pi * freq / RATE
        thump = math.sin(phase) * 0.32 * math.exp(-t * 32.0)
        sample = airy[i] * 0.95 * whoosh_e + hiss[i] * 0.42 * snap_e + sparkles[i] + thump
        out.append(sample)
    return out


def cast_flame():
    length = 0.55
    noise = [rng.uniform(-1, 1) for _ in range(int(RATE * length))]
    soft = lowpass(noise, 0.12)
    return [s * env(i / RATE, length, 0.08, 1.4)
            + 0.5 * math.sin(2 * math.pi * 70 * i / RATE) * env(i / RATE, length, 0.1, 2)
            for i, s in enumerate(soft)]


def impact_frost():
    """Shattering ice crunch + cold impact thud + brief crystalline shard scatter."""
    length = 0.45
    n = int(RATE * length)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    crunch = highpass(raw, 0.78)
    dust = highpass(raw, 0.92)

    shards = [0.0] * n
    for k in range(9):
        start_t = 0.002 + k * 0.018 + rng.uniform(0.0, 0.012)
        freq = rng.uniform(2900.0, 5600.0)
        dur = rng.uniform(0.014, 0.032)
        amp = 0.32 * (0.85 ** k)
        start_i = int(start_t * RATE)
        for j in range(int(dur * RATE)):
            idx = start_i + j
            if idx >= n:
                break
            dt = j / RATE
            e = math.exp(-dt / (dur * 0.25))
            shards[idx] += amp * e * (math.sin(2 * math.pi * freq * dt)
                                      + 0.5 * math.sin(2 * math.pi * freq * 1.63 * dt))

    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        freq = 135.0 - 85.0 * min(1.0, t / 0.11)
        phase += 2 * math.pi * freq / RATE
        thud = math.sin(phase) * 0.65 * math.exp(-t * 26.0)
        burst = crunch[i] * 1.15 * math.exp(-t * 19.0)
        scatter = dust[i] * 0.45 * env(t, length, 0.01, 2.4)
        out.append((thud + burst + scatter + shards[i]) * env(t, length, 0.002, 1.3))
    return out


def impact_flame():
    length, out = 0.65, []
    noise = lowpass([rng.uniform(-1, 1) for _ in range(int(RATE * length))], 0.25)
    phase = 0.0
    for i in range(int(RATE * length)):
        t = i / RATE
        phase += 2 * math.pi * (110 - 70 * (t / length)) / RATE
        out.append((math.sin(phase) * 1.0 + noise[i] * 1.3) * env(t, length, 0.004, 2.2))
    return out


def fizzle():
    length, out, phase = 0.25, [], 0.0
    for i in range(int(RATE * length)):
        t = i / RATE
        phase += 2 * math.pi * (320 - 200 * (t / length)) / RATE
        out.append((1.0 if math.sin(phase) > 0 else -1.0) * 0.5 * env(t, length, 0.005, 1.5))
    return lowpass(out, 0.35)


def pickup():
    length = 0.28
    out = []
    for i in range(int(RATE * length)):
        t = i / RATE
        a = math.sin(2 * math.pi * 660 * t) * env(t, 0.14, 0.004, 1.8)
        b = math.sin(2 * math.pi * 990 * max(0.0, t - 0.06)) * env(t - 0.06, 0.22, 0.005, 1.8)
        out.append(a * 0.7 + b * 0.9)
    return out


def chest_open():
    length = 0.55
    n = int(RATE * length)
    raw = lowpass([rng.uniform(-1, 1) for _ in range(n)], 0.22)
    out = []
    notes = [(0.05, 440.0), (0.14, 554.37), (0.23, 659.25)]
    for i in range(n):
        t = i / RATE
        creak = raw[i] * 0.5 * env(t, 0.18, 0.01, 1.5)
        chime = 0.0
        for st, f in notes:
            if t >= st:
                dt = t - st
                chime += 0.35 * (math.sin(2 * math.pi * f * dt) + 0.3 * math.sin(4 * math.pi * f * dt)) * env(dt, length - st, 0.008, 1.8)
        out.append(creak + chime)
    return out


def potion():
    length = 0.42
    out = []
    for i in range(int(RATE * length)):
        t = i / RATE
        f1 = 520.0 + 380.0 * math.sin(t * 24.0) * math.exp(-t * 6.0)
        shimmer = math.sin(2 * math.pi * f1 * t) * 0.5 * env(t, length, 0.02, 1.7)
        warm = math.sin(2 * math.pi * 330.0 * t) * 0.35 * env(t, 0.25, 0.01, 1.6)
        out.append(shimmer + warm)
    return out


def quest_update():
    length = 0.7
    out = []
    notes = [(0.0, 392.0), (0.12, 493.88), (0.24, 587.33), (0.36, 783.99)]
    for i in range(int(RATE * length)):
        t = i / RATE
        s = 0.0
        for st, f in notes:
            if t >= st:
                dt = t - st
                s += 0.35 * (math.sin(2 * math.pi * f * dt) + 0.25 * math.sin(4 * math.pi * f * dt)) * env(dt, length - st, 0.01, 1.7)
        out.append(s)
    return out


def boss_slam():
    length = 0.75
    n = int(RATE * length)
    rumble = lowpass([rng.uniform(-1, 1) for _ in range(n)], 0.14)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        phase += 2 * math.pi * (95.0 - 65.0 * min(1.0, t / 0.4)) / RATE
        out.append((math.sin(phase) * 1.15 + rumble[i] * 1.1) * env(t, length, 0.005, 1.9))
    return out


def shield_break():
    length = 0.55
    n = int(RATE * length)
    crackle = highpass([rng.uniform(-1, 1) for _ in range(n)], 0.82)
    out = []
    for i in range(n):
        t = i / RATE
        ring = (math.sin(2 * math.pi * 1650 * t) + 0.7 * math.sin(2 * math.pi * 2480 * t)
                + 0.5 * math.sin(2 * math.pi * 3710 * t)) * math.exp(-t * 9.0)
        out.append((ring * 0.55 + crackle[i] * 0.9 * math.exp(-t * 10.0)) * env(t, length, 0.003, 1.6))
    return out


for name, fn in [
    ("cast_frost.wav", cast_frost),
    ("cast_flame.wav", cast_flame),
    ("impact_frost.wav", impact_frost),
    ("impact_flame.wav", impact_flame),
    ("fizzle.wav", fizzle),
    ("pickup.wav", pickup),
    ("chest_open.wav", chest_open),
    ("potion.wav", potion),
    ("quest_update.wav", quest_update),
    ("boss_slam.wav", boss_slam),
    ("shield_break.wav", shield_break),
]:
    write(name, fn())
    print("wrote", name)
