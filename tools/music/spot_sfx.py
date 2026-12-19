"""Positional ambience for the upgraded maps (map upgrade round 3, 2026-12-19).

Short seamless loops, made from scratch in numpy (FFT-shaped noise loops perfectly),
written as OGG via ffmpeg into assets/audio/spots/. Original, free to use.

    python3 tools/music/spot_sfx.py assets/audio/spots
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 22050
rng = np.random.default_rng(1219)


def shaped_noise(sec, lo, hi, tilt=0.0):
    """Noise with energy between lo and hi Hz; periodic, so it loops with no seam."""
    n = int(SR * sec)
    spec = rng.normal(size=n // 2 + 1) + 1j * rng.normal(size=n // 2 + 1)
    f = np.fft.rfftfreq(n, 1 / SR)
    band = 1.0 / (1.0 + ((f - (lo + hi) / 2) / max((hi - lo) / 2, 1)) ** 4)
    band *= (np.maximum(f, 20) / 1000.0) ** tilt
    x = np.fft.irfft(spec * band, n)
    return x / (np.abs(x).max() + 1e-9)


def loop_env(n, cycles, depth):
    t = np.arange(n) / n
    return 1.0 - depth * (0.5 + 0.5 * np.sin(2 * np.pi * cycles * t))


def norm(x, peak=0.7):
    return x / (np.abs(x).max() + 1e-9) * peak


def hum(sec=4.0):
    """Old fluorescent tube: 100 Hz buzz, harmonics, a little crackle."""
    t = np.arange(int(SR * sec)) / SR
    x = sum(np.sin(2 * np.pi * 100 * k * t) / k ** 1.3 for k in range(1, 9))
    x += 0.25 * shaped_noise(sec, 2000, 6000) * (rng.random(t.size) < 0.002).cumsum() % 2
    return norm(x * loop_env(t.size, 3, 0.15), 0.5)


def drip(sec=6.0):
    """Water dripping into a puddle at uneven intervals."""
    n = int(SR * sec)
    x = np.zeros(n)
    times = [0.4, 1.3, 1.9, 3.1, 3.6, 4.8, 5.5]
    for i, at in enumerate(times):
        f0 = rng.uniform(900, 1600)
        d = np.arange(int(0.25 * SR)) / SR
        blip = np.sin(2 * np.pi * (f0 + 900 * d) * d) * np.exp(-d * 28)
        s = int(at * SR)
        x[s:s + blip.size] += blip[: n - s] * rng.uniform(0.5, 1.0)
    return norm(x, 0.6)


def wind(sec=8.0):
    """Gusting desert wind with a sand hiss."""
    n = int(SR * sec)
    body = shaped_noise(sec, 150, 700, -0.3)
    hiss = shaped_noise(sec, 3000, 7000) * 0.3
    t = np.arange(n) / n
    gust = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * 2 * t)) * (0.5 + 0.5 * np.sin(2 * np.pi * 3 * t + 1))
    return norm((body + hiss) * gust, 0.6)


def fan(sec=4.0):
    """Slow ceiling fan: soft air whoosh chopped by the blades, a faint motor tick."""
    n = int(SR * sec)
    t = np.arange(n) / SR
    air = shaped_noise(sec, 200, 1500)
    chop = 0.6 + 0.4 * np.sin(2 * np.pi * 4.0 * t) ** 2   # 4 blade passes a second
    motor = 0.15 * np.sin(2 * np.pi * 60 * t) * np.sin(2 * np.pi * 1.0 * t) ** 8
    return norm(air * chop + motor, 0.45)


def steam(sec=5.0):
    """Steam escaping from a pot or pipe: bright hiss that breathes."""
    n = int(SR * sec)
    x = shaped_noise(sec, 2500, 9000)
    return norm(x * loop_env(n, 2, 0.4), 0.45)


def sizzle(sec=5.0):
    """Frying wok: crackle over a hiss."""
    n = int(SR * sec)
    hiss = shaped_noise(sec, 3000, 8000) * 0.5
    pops = (rng.random(n) < 0.004) * rng.uniform(-1, 1, n)
    pops = np.convolve(pops, np.exp(-np.arange(200) / 25.0), mode="same")
    return norm(hiss + pops * 2.0, 0.5)


def flap(sec=6.0):
    """Torn canvas flapping in the wind."""
    n = int(SR * sec)
    x = np.zeros(n)
    at = 0.0
    while at < sec - 0.3:
        d = np.arange(int(0.12 * SR))
        burst = shaped_noise(0.12, 100, 900)[: d.size] * np.exp(-d / (0.03 * SR))
        s = int(at * SR)
        x[s:s + d.size] += burst * rng.uniform(0.4, 1.0)
        at += rng.uniform(0.15, 0.9)
    return norm(x + 0.2 * shaped_noise(sec, 200, 800), 0.5)


def slots(sec=8.0):
    """Distant slot machines: sparse soft chimes over an electric hum."""
    n = int(SR * sec)
    t = np.arange(n) / SR
    x = 0.1 * np.sin(2 * np.pi * 60 * t)
    notes = [523.3, 659.3, 784.0, 1046.5, 880.0]
    at = 0.2
    while at < sec - 0.6:
        f0 = notes[rng.integers(len(notes))]
        d = np.arange(int(0.5 * SR)) / SR
        ping = np.sin(2 * np.pi * f0 * d) * np.exp(-d * 9)
        s = int(at * SR)
        x[s:s + d.size] += ping * 0.5
        at += rng.uniform(0.15, 1.2)
    return norm(x, 0.4)


def creak(sec=7.0):
    """A loose sheet of metal or a sign creaking."""
    n = int(SR * sec)
    x = np.zeros(n)
    for at in [0.8, 3.2, 5.1]:
        d = np.arange(int(0.7 * SR)) / SR
        f = 180 + 120 * np.sin(np.pi * d / 0.7)
        c = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * d / 0.7) ** 2
        c *= 1 + 0.5 * np.sign(np.sin(2 * np.pi * 23 * d))
        s = int(at * SR)
        x[s:s + d.size] += c
    return norm(x, 0.45)


SOUNDS = {"hum": hum, "drip": drip, "wind": wind, "fan": fan, "steam": steam, "sizzle": sizzle,
          "flap": flap, "slots": slots, "creak": creak}


def write(path, x):
    tmp = path + ".wav"
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3", path], check=True)
    os.remove(tmp)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/spots"
    os.makedirs(out, exist_ok=True)
    for name, f in SOUNDS.items():
        write(os.path.join(out, name + ".ogg"), f())
        print("wrote", name)
