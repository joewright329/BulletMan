"""BulletMan sound effects, all synthesised from scratch (original, free to use).
python3 tools/music/sfx.py assets/audio/sfx"""
import os, sys, wave
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import *

R = np.random.default_rng(42)


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return R.normal(0, 1, int(sec * SR))


def sweep(f0, f1, sec, kind='sine', curve=1.0):
    t = t_(sec)
    f = f0 + (f1 - f0) * (t / t[-1]) ** curve
    ph = np.cumsum(f) / SR
    if kind == 'sine':
        return np.sin(2 * np.pi * ph)
    if kind == 'saw':
        return 2 * (ph % 1) - 1
    return np.where(ph % 1 < 0.5, 1.0, -1.0)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, sec):
    return np.concatenate([np.zeros(int(sec * SR)), x])


def gunshot(body=1.0, crack=1.0, tail=0.35, low=80, bright=6000, dist=2.5, mech=0.25):
    """Punchy firearm, in layers: a sharp transient, a noise crack, a falling sub thump,
    a metallic action ring, and a room tail with an early echo, then hard saturation."""
    sec = tail + 0.15
    t = t_(sec)
    n = noise(sec)
    click = n * np.exp(-t * 1500) * 1.5
    c = bandpass(n, 1000, bright) * np.exp(-t * 45) * crack
    pitch = low * 0.6 + low * 2.5 * np.exp(-t * 35)
    th = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.exp(-t * 14) * body * 1.6
    ring = inst_fm(low * 14, 0.12, 1.0, ratio=1.41, index=3.0, decay=30, gain=1.0)[:len(t)] * mech
    tl = lowpass(n, 2200) * np.exp(-t * (3 / tail)) * 0.4
    x = mix(click, c, th, ring, tl)
    x = mix(x, at(lowpass(x, 3000) * 0.25, 0.075))  # slap-back off nearby walls
    return np.tanh(x * dist)


def whoosh(sec=0.25, lo=400, hi=2500, vel=1.0):
    t = t_(sec)
    e = np.sin(np.pi * t / t[-1]) ** 2
    return bandpass(noise(sec), lo, hi) * e * vel


def clicky(f=2500, sec=0.03):
    t = t_(sec)
    return bandpass(noise(sec), f * 0.6, min(f * 1.6, 20000)) * np.exp(-t * 200)


def blip(notes, step=0.07, inst=inst_pulse, **kw):
    out = []
    for i, nme in enumerate(notes):
        out.append(at(inst(hz(midi(nme)), step * 1.4, 1.0, **kw), i * step))
    return mix(*out)


S = {}
# ---- weapons ----
S['fire_rifle'] = gunshot(body=0.8, crack=1.0, tail=0.25, low=90)
S['fire_pistol'] = gunshot(body=0.6, crack=1.1, tail=0.3, low=120, bright=8000)
S['fire_shotgun'] = gunshot(body=1.4, crack=1.2, tail=0.6, low=60, bright=5000, dist=3.5)
S['fire_burst'] = gunshot(body=0.7, crack=1.0, tail=0.2, low=100)
S['fire_smg'] = gunshot(body=0.5, crack=0.9, tail=0.15, low=130, bright=9000)
S['fire_hornet'] = mix(gunshot(body=0.3, crack=0.6, tail=0.12, low=200), sweep(1800, 900, 0.12, 'square') * np.exp(-t_(0.12) * 25) * 0.25)
S['fire_revolver'] = gunshot(body=1.0, crack=1.3, tail=0.55, low=85, bright=7000, dist=3)
S['fire_longhorn'] = gunshot(body=1.2, crack=1.2, tail=0.7, low=70, dist=3)
S['fire_twinbarrel'] = mix(gunshot(body=1.4, crack=1.2, tail=0.6, low=55, dist=3.5), at(gunshot(body=1.0, crack=0.8, tail=0.5, low=60), 0.04))
S['fire_crossbow'] = mix(inst_pluck(hz(midi('E3')), 0.35, 1.5, bright=0.9), whoosh(0.18, 1500, 6000, 0.5))
S['fire_harpoon'] = mix(gunshot(body=0.9, crack=0.3, tail=0.2, low=70), whoosh(0.35, 300, 2000, 0.8), inst_metal(hz(midi('A3')), 0.4, 0.6))
S['fire_machete'] = whoosh(0.22, 800, 5000, 1.0)
S['fire_sniper'] = mix(gunshot(body=1.3, crack=1.5, tail=1.0, low=65, bright=9000, dist=3.5), at(lowpass(noise(1.2), 600) * np.exp(-t_(1.2) * 3) * 0.4, 0.05))
S['fire_rocket'] = mix(gunshot(body=1.0, crack=0.4, tail=0.3, low=50), lowpass(noise(0.9), 1500) * np.minimum(t_(0.9) / 0.05, 1) * np.exp(-t_(0.9) * 3) * 0.8)
S['fire_sheriff'] = mix(gunshot(body=1.5, crack=1.6, tail=1.2, low=60, dist=4), at(inst_bell(hz(midi('E6')), 1.0, 0.8), 0.02))
S['fire_minigun'] = gunshot(body=0.5, crack=0.8, tail=0.08, low=110)
S['fire_bouncer'] = mix(sweep(300, 900, 0.15, 'square') * np.exp(-t_(0.15) * 15) * 0.5, gunshot(body=0.6, crack=0.3, tail=0.15, low=150))
S['fire_railgun'] = mix(sweep(3000, 200, 0.5, 'saw', 0.3) * np.exp(-t_(0.5) * 6) * 0.5, gunshot(body=0.8, crack=1.0, tail=0.4, low=60, bright=12000),
                        sweep(150, 2000, 0.4, 'sine') * np.exp(-t_(0.4) * 5) * 0.3)
S['fire_flamer'] = bandpass(noise(0.3), 200, 3000) * np.sin(np.pi * t_(0.3) / 0.3) * (1 + 0.3 * np.sin(2 * np.pi * 23 * t_(0.3)))
S['fire_pan'] = whoosh(0.25, 500, 3500, 1.0)
S['dry_fire'] = clicky(3000, 0.04)
S['reload'] = mix(clicky(2200, 0.05), at(clicky(1500, 0.06), 0.25), at(mix(clicky(3500, 0.05), inst_metal(hz(midi('C5')), 0.08, 0.3)), 0.55))
def boom(sec=2.4, size=1.0):
    """Layered blast: a sharp crack, a chesty mid boom, a long sub rumble, a rolling
    tail, then debris pattering down."""
    t = t_(sec)
    crack = bandpass(noise(sec), 1500, 9000) * np.exp(-t * 40) * 1.2
    pop = noise(sec) * np.exp(-t * 900) * 2.0
    mid = lowpass(noise(sec), 700) * np.exp(-t * 5) * 1.6
    sub = np.sin(2 * np.pi * np.cumsum(28 + 70 * np.exp(-t * 6)) / SR) * np.exp(-t * 1.8) * 1.8 * size
    roll = lowpass(noise(sec), 250) * np.exp(-t * 1.2) * smooth(sec) * 1.2
    patter = np.zeros(len(t))
    for _ in range(int(14 * size)):
        k = int(R.uniform(0.25, 1.6) * SR)
        d = bandpass(noise(0.05), 1500, 6000) * np.exp(-t_(0.05) * 90) * R.uniform(0.1, 0.35)
        patter[k:k + len(d)] += d[:len(patter) - k]
    x = np.tanh((pop + crack + mid + sub + roll) * 2.2) + patter
    return mix(x, at(lowpass(x, 1200) * 0.3, 0.11))  # echo off the walls


def smooth(sec, rate=6):
    k = int(sec * rate) + 2
    pts = R.uniform(0.4, 1.0, k)
    return np.interp(np.linspace(0, k - 1, int(sec * SR)), np.arange(k), pts)


S['explosion'] = boom()
S['explosion_small'] = boom(1.6, 0.6)
# ---- loose bits bouncing (casings, debris) ----
for i in range(4):
    f = 3200 + 700 * i
    S[f'brass_{i}'] = mix(inst_fm(f, 0.25, 1.0, ratio=2.76, index=1.2, decay=18, gain=0.5), inst_fm(f * 1.5, 0.15, 1.0, ratio=1.41, index=0.6, decay=30, gain=0.25), clicky(7000, 0.01) * 0.4)
    S[f'shell_{i}'] = mix(lowpass(noise(0.05), 1500 + 300 * i) * np.exp(-t_(0.05) * 70), inst_fm(600 + 90 * i, 0.06, 1.0, ratio=1.0, index=0.5, decay=60, gain=0.4))
    S[f'debris_{i}'] = mix(bandpass(noise(0.07), 600 + 250 * i, 3500) * np.exp(-t_(0.07) * 55), lowpass(noise(0.1), 300) * np.exp(-t_(0.1) * 40) * 0.6)
# ---- bodies and gore ----
for i in range(3):
    S[f'body_thud_{i}'] = mix(lowpass(noise(0.2), 220 + 60 * i) * np.exp(-t_(0.2) * 22) * 1.6,
                              sweep(110 - 15 * i, 50, 0.15) * np.exp(-t_(0.15) * 25), bandpass(noise(0.1), 800, 3000) * np.exp(-t_(0.1) * 40) * 0.3)
S['gore_pop'] = mix(lowpass(noise(0.25), 1200) * np.exp(-t_(0.25) * 14) * 1.2, sweep(300, 80, 0.2) * np.exp(-t_(0.2) * 15) * 0.6,
                    at(bandpass(noise(0.4), 300, 2000) * np.exp(-t_(0.4) * 8) * (R.uniform(0, 1, int(0.4 * SR)) > 0.85) * 1.5, 0.05))
_sp = 2.6
_pulse = (0.55 + 0.45 * np.sin(2 * np.pi * 2.2 * t_(_sp))) * np.exp(-t_(_sp) * 0.9)
S['neck_spurt'] = (bandpass(noise(_sp), 250, 1800) * _pulse * 0.7 + bandpass(noise(_sp), 1500, 5000) * (R.uniform(0, 1, int(_sp * SR)) > 0.9) * _pulse * 0.5) * np.minimum(t_(_sp) / 0.02, 1)
# ---- reload steps, timed to the hand moves (scripts/art/gun_moves.gd events) ----
S['ev_unlatch'] = mix(clicky(2600, 0.04) * 1.2, at(clicky(1800, 0.04), 0.03))
S['ev_unlatch_canister'] = mix(clicky(1500, 0.05), highpass(noise(0.4), 2500) * np.exp(-t_(0.4) * 7) * 0.5)
S['ev_unlatch_cell'] = mix(clicky(3000, 0.04), sweep(1600, 300, 0.25, 'sine') * np.exp(-t_(0.25) * 10) * 0.4)
S['ev_eject'] = mix(clicky(2000, 0.05), *[at(inst_fm(4000 + 300 * k, 0.15, 0.6, ratio=2.76, index=1.0, decay=20, gain=0.3), 0.05 + k * 0.03) for k in range(5)])
S['ev_slap'] = mix(clicky(1300, 0.06) * 1.8, lowpass(noise(0.08), 900) * np.exp(-t_(0.08) * 50), inst_metal(hz(midi('A4')), 0.08, 0.5))
S['ev_slap_box'] = mix(clicky(900, 0.08) * 2.0, lowpass(noise(0.12), 500) * np.exp(-t_(0.12) * 35) * 1.2, inst_metal(hz(midi('D4')), 0.12, 0.5))
S['ev_slap_cell'] = mix(clicky(2200, 0.05) * 1.4, sweep(300, 2400, 0.35, 'sine', 2) * np.sin(np.pi * t_(0.35) / 0.35) * 0.4)
S['ev_slap_canister'] = mix(clicky(1000, 0.07) * 1.8, inst_metal(hz(midi('F3')), 0.15, 0.5), at(highpass(noise(0.2), 3000) * np.exp(-t_(0.2) * 15) * 0.3, 0.05))
S['ev_push'] = mix(clicky(2400, 0.04) * 1.3, inst_fm(hz(midi('C6')), 0.05, 0.6, ratio=1.5, index=2, decay=40, gain=0.3))
S['ev_push_rocket'] = mix(lowpass(noise(0.2), 600) * np.exp(-t_(0.2) * 18) * 1.3, inst_metal(hz(midi('C3')), 0.3, 0.7), clicky(900, 0.08))
S['ev_push_bolt'] = mix(whoosh(0.1, 1000, 5000, 0.5), at(clicky(2000, 0.05) * 1.3, 0.08))
S['ev_push_harpoon'] = mix(inst_metal(hz(midi('E3')), 0.3, 0.6), clicky(1200, 0.08) * 1.4)
S['ev_rack'] = mix(clicky(3000, 0.04), at(clicky(2100, 0.05) * 1.5, 0.09), at(inst_metal(hz(midi('E5')), 0.06, 0.35), 0.09))
S['ev_pump'] = mix(whoosh(0.07, 800, 4000, 0.6), clicky(1600, 0.05), at(clicky(1100, 0.07) * 1.6, 0.11))
S['ev_open'] = mix(clicky(1100, 0.07) * 1.5, inst_metal(hz(midi('B3')), 0.1, 0.3))
S['ev_close'] = mix(clicky(900, 0.09) * 1.8, inst_metal(hz(midi('G3')), 0.12, 0.45))
S['ev_settle'] = mix(bandpass(noise(0.08), 500, 2500) * np.sin(np.pi * t_(0.08) / 0.08) * 0.4, clicky(1800, 0.03) * 0.5)
S['ev_flip'] = whoosh(0.15, 700, 3500, 0.4)
# ---- movement ----

def step(surface, i):
    """One footstep. surface: sand, metal, wood, snow, stone, carpet."""
    v = 1 + 0.08 * (i - 1.5)
    thud = lowpass(noise(0.12), 300) * np.exp(-t_(0.12) * 35) * 1.3
    if surface == 'sand':
        grit = bandpass(noise(0.14), 900, 5000) * np.exp(-t_(0.14) * 22) * (R.uniform(0, 1, int(0.14 * SR)) > 0.6)
        return mix(thud * 0.8, grit * 0.9)
    if surface == 'snow':
        grit = bandpass(noise(0.16), 500, 3000) * np.exp(-t_(0.16) * 16) * (R.uniform(0, 1, int(0.16 * SR)) > 0.75)
        return mix(thud * 0.7, grit * 1.2)
    if surface == 'metal':
        return mix(thud, inst_fm(hz(midi('D5')) * v, 0.15, 1.0, ratio=2.76, index=2.0, decay=22, gain=0.6), clicky(4000, 0.02) * 0.5)
    if surface == 'wood':
        knock = np.sin(2 * np.pi * 180 * v * t_(0.1)) * np.exp(-t_(0.1) * 40)
        return mix(thud, knock * 0.8, clicky(2000, 0.02) * 0.4)
    if surface == 'carpet':
        return thud * 0.9
    return mix(thud, clicky(2600 * v, 0.03) * 0.7, bandpass(noise(0.05), 2000, 7000) * np.exp(-t_(0.05) * 80) * 0.3)


SURFACES = ['sand', 'metal', 'wood', 'snow', 'stone', 'carpet']
for sf in SURFACES:
    for i in range(4):
        S[f'step_{sf}_{i}'] = step(sf, i)
for i in range(4):
    S[f'footstep_{i}'] = step('stone', i)
S['jump'] = mix(whoosh(0.15, 300, 1500, 0.5), lowpass(noise(0.05), 600) * np.exp(-t_(0.05) * 60) * 0.6)
S['land'] = mix(lowpass(noise(0.15), 500) * np.exp(-t_(0.15) * 25) * 1.2, clicky(1800, 0.05) * 0.4)
S['slide'] = bandpass(noise(0.5), 400, 3000) * np.minimum(t_(0.5) / 0.03, 1) * np.exp(-t_(0.5) * 4) * 0.7
S['melee'] = mix(whoosh(0.2, 600, 4000, 0.9), at(lowpass(noise(0.1), 700) * np.exp(-t_(0.1) * 40), 0.12))
# ---- combat feedback ----
S['hit_marker'] = inst_fm(hz(midi('E6')), 0.06, 1.0, ratio=3.0, index=1.0, decay=40, gain=0.6)
S['kill_confirm'] = blip(['B5', 'E6'], 0.06, inst_fm, ratio=2.0, index=0.8, decay=12, gain=0.5)
S['damage_taken'] = mix(lowpass(noise(0.2), 400) * np.exp(-t_(0.2) * 20) * 1.2, sweep(220, 90, 0.2) * np.exp(-t_(0.2) * 12) * 0.6)
S['death'] = sweep(500, 60, 0.8, 'square', 0.6) * np.exp(-t_(0.8) * 3) * 0.35
S['spawn'] = mix(sweep(200, 1200, 0.4, 'sine', 2) * np.sin(np.pi * t_(0.4) / 0.4) * 0.4, at(inst_glass(hz(midi('E6')), 0.5, 0.8), 0.3))
S['weapon_pickup'] = mix(clicky(2000, 0.04), at(clicky(3000, 0.05), 0.08), at(inst_metal(hz(midi('G5')), 0.1, 0.25), 0.08))
S['powerup'] = blip(['C5', 'E5', 'G5', 'C6', 'E6', 'G6'], 0.05, inst_pulse, duty=0.25)
S['medal'] = blip(['G5', 'C6', 'E6', 'G6'], 0.08, inst_bell)
S['match_start'] = mix(blip(['E4', 'E4', 'E4'], 0.5, inst_brass), at(inst_brass(hz(midi('B4')), 0.8, 1.2), 1.5), at(inst_brass(hz(midi('E5')), 0.8, 1.2), 1.5))
S['match_over'] = blip(['E5', 'D5', 'B4', 'G4', 'E4'], 0.15, inst_brass)
# ---- impacts and shields ----
S['impact_default'] = mix(bandpass(noise(0.08), 800, 6000) * np.exp(-t_(0.08) * 50), lowpass(noise(0.1), 500) * np.exp(-t_(0.1) * 40) * 0.6)
S['impact_metal'] = mix(clicky(5000, 0.03), sweep(4200, 2600, 0.25) * np.exp(-t_(0.25) * 14) * 0.4)
S['impact_flesh'] = mix(lowpass(noise(0.12), 700) * np.exp(-t_(0.12) * 30) * 1.2, sweep(160, 70, 0.1) * np.exp(-t_(0.1) * 30))
S['hit_shield'] = mix(sweep(2400, 1600, 0.09, 'square') * np.exp(-t_(0.09) * 35) * 0.25, bandpass(noise(0.08), 3000, 9000) * np.exp(-t_(0.08) * 45) * 0.4)
S['hit_flesh'] = mix(inst_fm(hz(midi('A5')), 0.05, 1.0, ratio=1.0, index=0.8, decay=50, gain=0.5), lowpass(noise(0.06), 600) * np.exp(-t_(0.06) * 60) * 0.6)
S['hit_head'] = mix(inst_fm(hz(midi('E6')), 0.08, 1.0, ratio=3.0, index=1.5, decay=25, gain=0.6), clicky(5000, 0.03) * 0.6)
S['shield_broken'] = mix(bandpass(noise(0.45), 2000, 10000) * np.exp(-t_(0.45) * 9) * (R.uniform(0, 1, int(0.45 * SR)) > 0.5) * 0.8,
                         sweep(1800, 200, 0.35, 'saw', 0.5) * np.exp(-t_(0.35) * 7) * 0.4, lowpass(noise(0.2), 400) * np.exp(-t_(0.2) * 20))
S['shield_recharging'] = sweep(180, 720, 1.0, 'saw', 1.5) * np.sin(np.pi * t_(1.0) / 1.0) ** 0.5 * 0.25 + sweep(360, 1440, 1.0, 'sine', 1.5) * np.sin(np.pi * t_(1.0)) * 0.2
S['shield_full'] = blip(['E6', 'B6'], 0.07, inst_glass)
# ---- weapon handling ----
def mag_out():
    return mix(clicky(1800, 0.05), at(lowpass(noise(0.08), 1500) * np.exp(-t_(0.08) * 40) * 0.5, 0.02))


def mag_in():
    return mix(clicky(1400, 0.06) * 1.3, inst_metal(hz(midi('A4')), 0.08, 0.4))


def bolt():
    return mix(clicky(3000, 0.04), at(clicky(2200, 0.05) * 1.2, 0.12), at(inst_metal(hz(midi('E5')), 0.06, 0.3), 0.12))


def shell():
    return mix(clicky(2500, 0.04), inst_fm(hz(midi('C6')), 0.05, 0.5, ratio=1.5, index=2, decay=40, gain=0.3))


def pump():
    return mix(whoosh(0.08, 800, 4000, 0.6), clicky(1600, 0.05), at(clicky(1200, 0.07) * 1.4, 0.14))


def whir(sec=0.6, f0=80, f1=300):
    return sweep(f0, f1, sec, 'saw', 0.7) * np.sin(np.pi * t_(sec) / sec) ** 0.5 * 0.25


S['reload_rifle'] = mix(mag_out(), at(mag_in(), 0.45), at(bolt(), 0.75))
S['reload_smg'] = mix(mag_out(), at(mag_in(), 0.35), at(clicky(2600, 0.04), 0.55))
S['reload_pistol'] = mix(mag_out(), at(mag_in(), 0.35), at(clicky(3200, 0.04) * 1.2, 0.55))
S['reload_revolver'] = mix(clicky(1500, 0.06), *[at(clicky(3500, 0.03), 0.25 + k * 0.09) for k in range(6)], at(clicky(1200, 0.08) * 1.5, 0.9))
S['reload_shotgun'] = mix(shell(), at(shell(), 0.3), at(shell(), 0.6), at(pump(), 0.9))
S['reload_twinbarrel'] = mix(clicky(1000, 0.08) * 1.5, at(shell(), 0.35), at(shell(), 0.55), at(clicky(900, 0.1) * 1.6, 0.85))
S['reload_sniper'] = mix(bolt(), at(mag_out(), 0.25), at(mag_in(), 0.65), at(bolt(), 0.95))
S['reload_heavy'] = mix(lowpass(noise(0.15), 600) * np.exp(-t_(0.15) * 20), at(inst_metal(hz(midi('D3')), 0.3, 0.8), 0.4), at(clicky(900, 0.1) * 1.5, 0.8))
S['reload_crossbow'] = mix(whir(0.5, 200, 500), at(inst_pluck(hz(midi('A2')), 0.3, 1.0, bright=0.7), 0.55))
S['reload_motor'] = mix(whir(0.8, 60, 240), at(clicky(1500, 0.06), 0.8))
S['reload_energy'] = mix(sweep(200, 1600, 0.8, 'sine', 1.5) * np.sin(np.pi * t_(0.8) / 0.8) * 0.4, at(inst_glass(hz(midi('E6')), 0.3, 0.6), 0.75))
S['weapon_swap'] = mix(bandpass(noise(0.12), 600, 3000) * np.sin(np.pi * t_(0.12) / 0.12) * 0.5, at(clicky(2000, 0.05) * 1.2, 0.1), at(inst_metal(hz(midi('G4')), 0.08, 0.3), 0.1))
S['grenade_throw'] = mix(clicky(4000, 0.03), at(whoosh(0.25, 500, 3000, 0.8), 0.05))
S['mine_place'] = mix(lowpass(noise(0.08), 800) * np.exp(-t_(0.08) * 30), at(blip(['A6', 'A6'], 0.12, inst_fm, ratio=1.0, index=0.3, decay=30, gain=0.3), 0.15))
# ---- movement extras ----
S['sprint_start'] = mix(bandpass(noise(0.2), 400, 2500) * np.sin(np.pi * t_(0.2) / 0.2) * 0.5, lowpass(noise(0.1), 400) * np.exp(-t_(0.1) * 30))
for i in range(3):
    d = 0.45 + 0.1 * i
    S[f'breath_{i}'] = bandpass(noise(d), 500 + 150 * i, 2600) * np.sin(np.pi * t_(d) / d) ** 1.5 * (0.7 + 0.3 * np.sin(2 * np.pi * 7 * t_(d))) * 0.5
S['jump_pad'] = mix(sweep(150, 900, 0.45, 'sine', 0.5) * np.exp(-t_(0.45) * 4) * 0.6, whoosh(0.5, 300, 2500, 0.8), lowpass(noise(0.1), 300) * np.exp(-t_(0.1) * 30))
S['teleport'] = mix(sweep(2000, 300, 0.5, 'saw', 0.4) * np.exp(-t_(0.5) * 5) * 0.25, sweep(300, 2400, 0.5, 'sine', 2) * np.sin(np.pi * t_(0.5) / 0.5) * 0.35,
                    bandpass(noise(0.5), 3000, 10000) * np.sin(np.pi * t_(0.5) / 0.5) * 0.3)
S['ui_click'] = inst_fm(hz(midi('A5')), 0.03, 1.0, ratio=2.0, index=0.6, decay=60, gain=0.5)
S['ui_back'] = inst_fm(hz(midi('E5')), 0.03, 1.0, ratio=2.0, index=0.6, decay=60, gain=0.5)


# ---- brass casings v2 (Joe 2026-12-20: "assault rifle shells sound too tinny") ----
# Lower, heavier and duller than v1: a soft knock on the floor plus a short ring
# around 1.1-1.7 kHz, with everything above 5 kHz rolled off. Own random numbers,
# so the other sounds above stay exactly as they were.
_RB = np.random.default_rng(2026)


def _brass_v2(i):
    sec = 0.22
    t = t_(sec)
    f0 = 1150 + 170 * i
    ring = sum(a * np.sin(2 * np.pi * f0 * r * t + _RB.uniform(0, 6.28)) * np.exp(-t * d)
               for r, a, d in [(1.0, 1.0, 26), (2.31, 0.45, 38), (3.87, 0.18, 55)])
    knock = lowpass(_RB.normal(0, 1, len(t)), 900) * np.exp(-t * 90) * 2.2
    tick = bandpass(_RB.normal(0, 1, len(t)), 1800, 3200) * np.exp(-t * 260) * 0.5
    return lowpass(ring * 0.55 + knock + tick, 5000, 4)


for i in range(4):
    S[f'brass_{i}'] = _brass_v2(i)


def write_mono(path, x, peak=0.85):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    fade = min(len(x), int(0.005 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (x * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(data.tobytes())


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    only = os.environ.get('SFX_ONLY', '')  # e.g. SFX_ONLY=brass_ writes just those
    for k, v in S.items():
        if only and not k.startswith(only):
            continue
        write_mono(f'{out}/{k}.wav', np.asarray(v, dtype=float))
    print(len(S), 'sounds')
