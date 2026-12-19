"""Sounds for the living maps and gun feel round (2026-12-19), synthesised from scratch.
Writes only the new sounds, so the older ones from sfx.py stay exactly as they are.
python3 tools/music/feel_sfx.py assets/audio/sfx"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sfx
from sfx import t_, sweep, mix, at, clicky, whoosh, write_mono
from synth import *

R = np.random.default_rng(1219)


def noise(sec):
    return R.normal(0, 1, int(sec * SR))


def sparkle(sec, lo, hi, density, decay):
    """Random little ticks (grit, shards, fizz)."""
    n = int(sec * SR)
    x = np.zeros(n)
    for _ in range(int(sec * density)):
        k = int(R.uniform(0, sec * 0.8) * SR)
        g = bandpass(noise(0.02), lo, hi) * np.exp(-t_(0.02) * 220) * R.uniform(0.3, 1.0)
        x[k:k + len(g)] += g[:n - k]
    return x * np.exp(-t_(sec) * decay)


S = {}
# ---- bullet impacts, one per surface (metal is in sfx.py) ----
S['impact_stone'] = mix(clicky(3800, 0.02) * 1.2, bandpass(noise(0.12), 900, 5000) * np.exp(-t_(0.12) * 45),
                        at(sparkle(0.25, 2000, 7000, 40, 12) * 0.5, 0.02), lowpass(noise(0.08), 400) * np.exp(-t_(0.08) * 50) * 0.5)
S['impact_sand'] = mix(lowpass(noise(0.16), 900) * np.exp(-t_(0.16) * 24) * 1.1, sparkle(0.3, 1500, 6000, 80, 10) * 0.6)
S['impact_wood'] = mix(np.sin(2 * np.pi * 240 * t_(0.12)) * np.exp(-t_(0.12) * 35) * 0.9, clicky(2400, 0.03),
                       bandpass(noise(0.1), 600, 3000) * np.exp(-t_(0.1) * 40) * 0.6, at(sparkle(0.2, 1500, 5000, 30, 15) * 0.3, 0.02))
S['impact_cloth'] = mix(lowpass(noise(0.1), 1200) * np.exp(-t_(0.1) * 40), np.sin(2 * np.pi * 120 * t_(0.08)) * np.exp(-t_(0.08) * 45) * 0.5)
S['impact_glass'] = mix(clicky(6000, 0.015) * 1.2, inst_glass(hz(midi('C7')), 0.3, 0.6), sparkle(0.35, 4000, 11000, 60, 9) * 0.7)
# metal: add two ricochet whines (picked at random by Audio when it finds them)
for i, (f0, f1) in enumerate([(3200, 1300), (2600, 900)]):
    S[f'ricochet_{i}'] = mix(clicky(5000, 0.02), at(sweep(f0, f1, 0.4, 'sine', 0.6) * np.exp(-t_(0.4) * 6) * 0.5, 0.02))
# ---- hit pause thuds: a heavy body blow under the kill ----
S['hit_pause_melee'] = np.tanh(mix(sweep(120, 38, 0.45) * np.exp(-t_(0.45) * 7) * 2.2, lowpass(noise(0.3), 300) * np.exp(-t_(0.3) * 14) * 1.6,
                                   clicky(1400, 0.05) * 0.8, at(lowpass(noise(0.25), 900) * np.exp(-t_(0.25) * 16) * 0.5, 0.06)) * 1.6)
S['hit_pause_head'] = np.tanh(mix(sweep(160, 45, 0.35) * np.exp(-t_(0.35) * 9) * 1.8, clicky(3200, 0.03) * 1.1,
                                  inst_fm(hz(midi('A5')), 0.25, 1.0, ratio=2.76, index=1.5, decay=14, gain=0.35),
                                  lowpass(noise(0.2), 500) * np.exp(-t_(0.2) * 18)) * 1.5)
# ---- breakables ----
_gl = 1.4
S['glass_shatter'] = mix(np.tanh(noise(0.03) * 3) * np.exp(-t_(0.03) * 150),
                         sparkle(_gl, 3000, 12000, 260, 3.2) * 1.2,
                         *[at(inst_glass(hz(midi(n)), 0.5, R.uniform(0.3, 0.7)), d) for n, d in
                           [('E7', 0.01), ('B6', 0.05), ('G7', 0.12), ('D7', 0.25), ('A7', 0.4), ('F#7', 0.6)]],
                         at(sparkle(0.6, 2000, 8000, 90, 5) * 0.6, 0.5))
S['barrel_clang'] = mix(clicky(2600, 0.03), inst_fm(hz(midi('F4')), 0.6, 1.0, ratio=2.76, index=2.5, decay=7, gain=0.6),
                        inst_fm(hz(midi('C5')), 0.4, 1.0, ratio=1.41, index=1.2, decay=10, gain=0.3))
S['barrel_fuse'] = mix(bandpass(noise(0.9), 2500, 9000) * np.minimum(t_(0.9) / 0.05, 1) * 0.5 * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t_(0.9))),
                       sweep(400, 1600, 0.9, 'sine', 2) * 0.12)
# ---- birds taking off: a burst of wing flaps ----
_fl = 1.2
_flap = np.zeros(int(_fl * SR))
for k in range(16):
    o = int((k * 0.06 + R.uniform(0, 0.03)) * SR)
    d = bandpass(noise(0.05), 300, 2200) * np.sin(np.pi * t_(0.05) / 0.05) * R.uniform(0.5, 1.0) * np.exp(-k * 0.12)
    _flap[o:o + len(d)] += d[:len(_flap) - o]
S['birds_flap'] = _flap
# a few calls: crow caw and gull cry, made of a pitched buzz
def call(f0, f1, sec, buzz=0.6):
    t = t_(sec)
    tone = sweep(f0, f1, sec, 'saw', 0.7)
    tone = bandpass(tone * (1 + buzz * np.sin(2 * np.pi * 70 * t)), f0 * 0.8, f1 * 4 + 1500)
    return tone * np.sin(np.pi * t / sec) ** 0.6
S['bird_caw'] = mix(call(700, 520, 0.28), at(call(680, 480, 0.24), 0.36)) * 0.8
S['bird_gull'] = mix(call(1500, 1100, 0.22, 0.2), at(call(1700, 1200, 0.2, 0.2), 0.26), at(call(1600, 1000, 0.35, 0.2), 0.5)) * 0.7
S['bird_chirp'] = mix(*[at(sweep(3200 + 300 * k, 4200, 0.06) * np.sin(np.pi * t_(0.06) / 0.06), 0.09 * k) for k in range(5)]) * 0.6
S['bat_squeak'] = mix(*[at(sweep(5200, 6800, 0.03) * np.sin(np.pi * t_(0.03) / 0.03), 0.07 * k) for k in range(4)]) * 0.5
# ---- spark burst from a failing light ----
S['spark_zap'] = mix(np.tanh(noise(0.25) * 4) * (R.uniform(0, 1, int(0.25 * SR)) > 0.6) * np.exp(-t_(0.25) * 12) * 0.6,
                     bandpass(noise(0.25), 3000, 9000) * np.exp(-t_(0.25) * 10) * 0.5)


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for k, v in S.items():
        write_mono(f'{out}/{k}.wav', np.asarray(v, dtype=float))
    print(len(S), 'sounds')
