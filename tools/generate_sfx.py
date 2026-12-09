#!/usr/bin/env python3
"""Generates the placeholder spell SFX into assets/audio/sfx/ (mono, 22.05 kHz, 16-bit).

Procedural synthesis written for this project (no external assets, no licence issues).
Peaks are normalised to 0.5 (about -6 dBFS) to leave mixing headroom. Replace with authored
sounds later; keep the file names so the .tres spell data keeps working.

    python3 tools/generate_sfx.py
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "sfx")
rng = random.Random(7)  # deterministic output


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
    if t < attack:
        return t / attack
    return max(0.0, 1.0 - (t - attack) / (length - attack)) ** power


def lowpass(samples, alpha):
    out, y = [], 0.0
    for s in samples:
        y += alpha * (s - y)
        out.append(y)
    return out


def cast_frost():
    length, out, phase = 0.4, [], 0.0
    for i in range(int(RATE * length)):
        t = i / RATE
        freq = 700 + 900 * (t / length)
        phase += 2 * math.pi * freq / RATE
        tone = math.sin(phase) + 0.4 * math.sin(2.01 * phase) + 0.2 * math.sin(3.02 * phase)
        out.append(tone * env(t, length, 0.02, 1.6))
    return out


def cast_flame():
    length = 0.55
    noise = [rng.uniform(-1, 1) for _ in range(int(RATE * length))]
    soft = lowpass(noise, 0.12)
    return [s * env(i / RATE, length, 0.08, 1.4) + 0.5 * math.sin(2 * math.pi * 70 * i / RATE) * env(i / RATE, length, 0.1, 2)
            for i, s in enumerate(soft)]


def impact_frost():
    length, out = 0.4, []
    for i in range(int(RATE * length)):
        t = i / RATE
        crackle = rng.uniform(-1, 1) if rng.random() < 0.18 else 0.0
        ring = math.sin(2 * math.pi * 2100 * t) * math.exp(-t * 14)
        out.append((crackle * 0.8 + ring) * env(t, length, 0.002, 1.5))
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


for name, fn in [("cast_frost.wav", cast_frost), ("cast_flame.wav", cast_flame),
                 ("impact_frost.wav", impact_frost), ("impact_flame.wav", impact_flame),
                 ("fizzle.wav", fizzle)]:
    write(name, fn())
    print("wrote", name)
