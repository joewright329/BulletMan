"""BulletMan ambient sound beds: one seamless 40-second loop per map, synthesised from scratch.
python3 tools/music/ambience.py /tmp/amb [map ...]   (writes <map>.wav)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import *

LEN = 40.0
FOLD = 4.0
N = int((LEN + FOLD) * SR)


def rng(name):
    return np.random.default_rng(abs(hash(name)) % (2 ** 32))


def smooth_rand(r, sec, rate, lo=0.0, hi=1.0):
    """Slowly wandering value between lo and hi (rate = changes per second)."""
    k = max(int(sec * rate) + 2, 2)
    pts = r.uniform(lo, hi, k)
    return np.interp(np.linspace(0, k - 1, int(sec * SR)), np.arange(k), pts)


def noise_n(r, n=N):
    return r.normal(0, 1, n)


def wind(r, strength=1.0, lo=200, hi=1200, gust=0.15):
    a = lowpass(bandpass(noise_n(r), lo, hi), hi) * smooth_rand(r, N / SR, gust, 0.25, 1.0)
    b = bandpass(noise_n(r), hi, hi * 2.5) * smooth_rand(r, N / SR, gust * 1.7, 0.0, 0.5)
    return (a + b * 0.4) * strength


def hum(freqs, amp=0.1, wobble=0.002):
    t = np.arange(N) / SR
    return sum(np.sin(2 * np.pi * f * t * (1 + wobble * np.sin(2 * np.pi * 0.1 * t + i))) for i, f in enumerate(freqs)) * amp / len(freqs)


def scatter(r, fn, count, out, gain=1.0, pan=True):
    """Place `count` copies of fn(r) at random times into stereo `out`.
    With AMB_BASE=1 nothing is baked in: since 2026-12-21 the one-off sounds play at random
    times and places in the game (scripts/art/sound_life.gd), so the 40 s bed never repeats
    the same thunderclap or gull at the same moment."""
    if os.environ.get("AMB_BASE") == "1":
        return
    for _ in range(count):
        x = fn(r) * gain * r.uniform(0.5, 1.0)
        i = int(r.uniform(0, LEN) * SR)
        p = r.uniform(-0.8, 0.8) if pan else 0.0
        end = min(N, i + len(x))
        out[i:end, 0] += x[:end - i] * np.sqrt(0.5 * (1 - p))
        out[i:end, 1] += x[:end - i] * np.sqrt(0.5 * (1 + p))


def stereo(x, width=0.0, r=None):
    if width and r is not None:
        y = lowpass(noise_n(r), 1) * 0  # placeholder for symmetry
        d = int(0.012 * SR)
        return np.stack([x, np.concatenate([np.zeros(d), x[:-d]])], 1)
    return np.stack([x, x], 1)


def tt(sec):
    return np.arange(int(sec * SR)) / SR


# ---------- one-shot events ----------
def bird(r):
    out = []
    f0 = r.uniform(2200, 4200)
    for k in range(r.integers(2, 6)):
        d = r.uniform(0.05, 0.12)
        f = np.linspace(f0 * r.uniform(0.8, 1.3), f0 * r.uniform(0.7, 1.4), int(d * SR))
        out.append(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * tt(d) / d) ** 2)
        out.append(np.zeros(int(r.uniform(0.03, 0.1) * SR)))
    return np.concatenate(out) * 0.15


def gull(r):
    d = r.uniform(0.35, 0.6)
    f = np.linspace(r.uniform(1400, 1800), r.uniform(700, 900), int(d * SR))
    x = sum(np.sin(2 * np.pi * np.cumsum(f * h) / SR) / h for h in (1, 2, 3))
    return lowpass(x, 4000) * np.sin(np.pi * tt(d) / d) * 0.12


def drip(r):
    d = 0.08
    f = np.linspace(r.uniform(900, 1500), r.uniform(1800, 2600), int(d * SR))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt(d) * 40) * 0.25


def creak(r):
    d = r.uniform(0.6, 1.4)
    f = r.uniform(70, 140) * (1 + 0.3 * np.sin(2 * np.pi * r.uniform(1, 3) * tt(d)))
    x = 2 * ((np.cumsum(f) / SR) % 1) - 1
    return bandpass(x, 300, 2500) * np.sin(np.pi * tt(d) / d) * 0.15


def thunder(r):
    d = 4.0
    x = lowpass(r.normal(0, 1, int(d * SR)), 200) * np.exp(-tt(d) * 1.0) * smooth_rand(r, d, 6, 0.3, 1.0)
    return x * 0.6


def beep(r):
    d = r.uniform(0.05, 0.15)
    return np.sin(2 * np.pi * r.choice([880, 1320, 1760, 2093]) * tt(d)) * np.minimum(tt(d) / 0.005, 1) * 0.06


def clank_ev(r):
    return inst_metal(r.uniform(150, 400), 0.8, 0.5)


def hiss(r):
    d = r.uniform(1.0, 2.0)
    return highpass(r.normal(0, 1, int(d * SR)), 3000) * np.sin(np.pi * tt(d) / d) ** 0.5 * 0.12


def bubble_ev(r):
    out = [np.zeros(1)]
    for _ in range(r.integers(3, 9)):
        d = r.uniform(0.03, 0.08)
        f = np.linspace(r.uniform(300, 600), r.uniform(900, 1600), int(d * SR))
        out += [np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt(d) * 30), np.zeros(int(r.uniform(0.02, 0.15) * SR))]
    return np.concatenate(out) * 0.12


def whale(r):
    d = r.uniform(2.0, 3.5)
    f = r.uniform(120, 250) * (1 + 0.4 * np.sin(np.pi * tt(d) / d))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * tt(d) / d) ** 2 * 0.1


def phone(r):
    d = 1.6
    t = tt(d)
    x = (np.sin(2 * np.pi * 440 * t) + np.sin(2 * np.pi * 480 * t)) * (np.sin(2 * np.pi * 20 * t) > 0) * ((t % 0.8) < 0.4)
    return bandpass(x, 300, 3000) * 0.04


def printer(r):
    d = 1.5
    t = tt(d)
    return bandpass(r.normal(0, 1, len(t)), 500, 3000) * ((t * 9) % 1 < 0.5) * 0.06


def slot(r):
    notes = r.choice(['C6', 'E6', 'G6', 'C7', 'D6', 'A6'], size=int(r.integers(3, 7)))
    out = []
    for nm in notes:
        out.append(inst_fm(hz(midi(nm)), 0.09, 1.0, ratio=2.0, index=0.5, decay=14, gain=0.12, hold=True))
    return np.concatenate(out)


def crowd_burst(r):
    d = r.uniform(1.0, 2.0)
    x = bandpass(r.normal(0, 1, int(d * SR)), 400, 2500) * np.sin(np.pi * tt(d) / d) * 0.25
    return x


def sizzle(r):
    d = r.uniform(1.5, 3.0)
    x = highpass(r.normal(0, 1, int(d * SR)), 2500) * (r.uniform(0, 1, int(d * SR)) > 0.97) * 2
    return x * np.sin(np.pi * tt(d) / d) * 0.1


def cart(r):
    d = 3.0
    t = tt(d)
    x = lowpass(r.normal(0, 1, len(t)), 400) * (0.5 + 0.5 * ((t * 6) % 1 < 0.2)) * np.sin(np.pi * t / d)
    return x * 0.3


def crowd_bed(r, amp=0.12):
    """Many distant voices: band-limited noise with syllable-rate wobble per voice."""
    out = np.zeros(N)
    for v in range(8):
        f = r.uniform(300, 1000)
        x = bandpass(noise_n(r), f, f * 2.5) * (0.6 + 0.4 * np.sin(2 * np.pi * r.uniform(3, 6) * np.arange(N) / SR + v))
        out += x * smooth_rand(r, N / SR, 0.5, 0.2, 1.0)
    return out * amp / 4


def waves(r, period=7.0):
    t = np.arange(N) / SR
    env = (0.5 + 0.5 * np.sin(2 * np.pi * t / period - np.pi / 2)) ** 3
    return lowpass(noise_n(r), 1200) * env * 0.5 + lowpass(noise_n(r), 400) * 0.08


def rain(r, amp=0.15):
    return highpass(lowpass(noise_n(r), 8000), 1500) * amp * smooth_rand(r, N / SR, 0.1, 0.7, 1.0)


def insects(r):
    t = np.arange(N) / SR
    return np.sin(2 * np.pi * 4800 * t) * (np.sin(2 * np.pi * 28 * t) > 0.3) * smooth_rand(r, N / SR, 0.3, 0.0, 1.0) * 0.015


# ---------- one bed per map ----------
def bed(name):
    r = rng(name)
    out = np.zeros((N, 2))
    add = lambda x, g=1.0: out.__iadd__(np.stack([x, np.roll(x, int(0.011 * SR))], 1) * g)
    if name == 'desert':
        add(wind(r, 0.6, 150, 900, 0.12))
        scatter(r, hiss, 3, out, 0.6)
        scatter(r, bird, 3, out, 0.5)
    elif name == 'underwater':
        add(lowpass(noise_n(r), 250) * 0.5)
        add(hum([55, 82.5], 0.15))
        scatter(r, bubble_ev, 16, out)
        scatter(r, whale, 3, out)
        scatter(r, creak, 3, out, 0.5)
    elif name == 'space':
        add(hum([60, 120, 180], 0.12))
        add(lowpass(noise_n(r), 600) * 0.12)
        scatter(r, beep, 25, out)
        scatter(r, hiss, 3, out, 0.5)
    elif name == 'rainforest':
        add(rain(r, 0.08))
        add(insects(r))
        scatter(r, bird, 22, out)
        scatter(r, drip, 12, out, 0.6)
        scatter(r, thunder, 1, out, 0.6)
    elif name == 'antarctica':
        add(wind(r, 1.0, 300, 1800, 0.2))
        add(wind(r, 0.5, 80, 300, 0.1))
        scatter(r, creak, 2, out, 0.3)
    elif name == 'steel_mill':
        add(hum([50, 100, 150], 0.2))
        add(lowpass(noise_n(r), 300) * 0.25)
        scatter(r, clank_ev, 14, out, 0.5)
        scatter(r, hiss, 6, out)
    elif name == 'data_centre':
        add(bandpass(noise_n(r), 200, 3000) * 0.18)
        add(hum([120, 240, 480], 0.08))
        scatter(r, beep, 30, out)
    elif name == 'mine':
        add(lowpass(noise_n(r), 150) * 0.4)
        add(wind(r, 0.25, 100, 400, 0.08))
        scatter(r, drip, 25, out)
        scatter(r, creak, 4, out, 0.6)
        scatter(r, cart, 2, out, 0.6)
    elif name == 'wet_market':
        add(crowd_bed(r, 0.16))
        add(rain(r, 0.04))
        scatter(r, sizzle, 5, out)
        scatter(r, crowd_burst, 6, out, 0.5)
        scatter(r, clank_ev, 4, out, 0.2)
    elif name == 'haunted_house':
        add(wind(r, 0.5, 150, 700, 0.1))
        add(rain(r, 0.05))
        scatter(r, creak, 10, out)
        scatter(r, thunder, 2, out, 0.8)
        add(hum([55, 58.3], 0.05))
    elif name == 'office':
        add(bandpass(noise_n(r), 150, 2500) * 0.1)
        add(hum([60, 120], 0.05))
        scatter(r, phone, 3, out)
        scatter(r, printer, 2, out)
        scatter(r, beep, 4, out, 0.5)
    elif name == 'beach':
        add(waves(r, 7.5))
        add(wind(r, 0.2, 400, 2000, 0.15))
        scatter(r, gull, 6, out)
    elif name == 'casino':
        add(crowd_bed(r, 0.2))
        scatter(r, slot, 30, out, 0.6)
        scatter(r, lambda _r: coin(1.0), 15, out, 0.25)
        scatter(r, crowd_burst, 4, out, 0.5)
    # fold the tail onto the start for a seamless loop, then normalise quietly
    body = out[:int(LEN * SR)].copy()
    tail = out[int(LEN * SR):]
    fade = np.linspace(0, 1, len(tail))[:, None]
    body[:len(tail)] = body[:len(tail)] * fade + tail * (1 - fade)
    body = body / (np.max(np.abs(body)) + 1e-9) * 0.7
    return body


MAPS = ['desert', 'underwater', 'space', 'rainforest', 'antarctica', 'steel_mill', 'data_centre', 'mine',
        'wet_market', 'haunted_house', 'office', 'beach', 'casino']

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for m in sys.argv[2:] or MAPS:
        write_wav(f'{out}/{m}.wav', bed(m))
        print('ambience', m, flush=True)
