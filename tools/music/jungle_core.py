"""Shared jungle / drum & bass core used by every BulletMan level track.
Each level adds its own theme melody and instruments on top."""
from synth import *

BPM = 172


# ---- hard jungle kit: punchier, saturated, layered ----
def hard_kick(vel=1.0):
    n = int(0.4 * SR)
    t = np.arange(n) / SR
    f = 48 + 180 * np.exp(-t * 28)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7)
    click = highpass(np.random.default_rng(2).normal(0, 1, n), 2000) * np.exp(-t * 300) * 0.6
    return np.tanh((body + click) * 3.0) * vel * 0.9


def hard_snare(vel=1.0, tone=185):
    """Dry, fat snare: strong low body, darker noise, short tail (not tinny)."""
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    noise = lowpass(bandpass(np.random.default_rng(3).normal(0, 1, n), 300, 6000), 5000)
    crack = noise * np.exp(-t * 40)
    tail = noise * np.exp(-t * 28) * 0.35
    pitch = tone + 90 * np.exp(-t * 45)
    body = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.exp(-t * 16)
    body2 = np.sin(2 * np.pi * np.cumsum(pitch * 1.78) / SR) * np.exp(-t * 26) * 0.4
    cl = np.zeros(n); c = lowpass(clap(1.0), 4000); cl[:len(c)] = c[:n]
    x = crack * 0.8 + tail + body * 1.6 + body2 + cl * 0.35
    return np.tanh(x * 2.2) * vel * 0.8


def ghost(vel=1.0):
    return hard_snare(vel * 0.45, 260)


def hard_hat(vel=1.0):
    return hat(vel * 1.3)

# 16-step break patterns (synthesised, original). X = accent, x = ghost
BREAKS = {
    'main': [(hard_kick, 'X.X.......X..x..'), (hard_snare, '....X.......X...'),
             (ghost, '.x.....x.x.x..x.'), (hard_hat, 'x.xxx.x.x.xxx.xx')],
    'roll': [(hard_kick, 'X.........XX....'), (hard_snare, '....X..X.x..X..x'),
             (ghost, '.x.x..x.....x.x.'), (hard_hat, 'xxx.x.xxx.x.x.xx')],
    'fill': [(hard_kick, 'X.X.......X.....'), (hard_snare, '....X.xXX.xXXxXX'), (hard_hat, 'x.x.x.x.........')],
    'hats': [(hard_hat, 'x.x.x.x.x.x.x.x.'), (lambda v: hat(v, True), '..............x.')],
    'half': [(hard_kick, 'X.....X.........'), (hard_snare, '........X.......'), (hard_hat, 'x.x.x.x.x.x.x.x.')],
}


def break_track(song, plan, gain=1.25):
    """plan: list of (bar, pattern_name). Appends drum tracks to the song."""
    buf = song.new_track()
    for bar, name in plan:
        if name is None:
            continue
        for sound, pat in BREAKS[name]:
            for k, ch in enumerate(pat):
                if ch in 'xX':
                    song.place(buf, sound(1.0 if ch == 'X' else 0.6), bar * 16 + k)
    buf = np.tanh(buf * 1.8) / 1.8 * 1.3  # drum-bus saturation: thicker, harder hits
    song.add(buf, gain=gain, send=0.0)  # drums stay dry
    # ride cymbal over full sections for that rolling jungle shimmer
    rb = song.new_track()
    for bar, name in plan:
        if name in ('main', 'roll'):
            for k in range(0, 16, 4):
                song.place(rb, ride(0.8 if k % 8 == 0 else 0.5), bar * 16 + k + 2)
    song.add(rb, gain=0.7, pan=0.35, send=0.2)


def standard_plan(sections):
    """sections: list of (n_bars, style) with style in full/intro/breakdown/half.
    Returns per-bar break plan with a fill on every 8th bar of full sections."""
    plan, bar = [], 0
    for n, style in sections:
        for i in range(n):
            if style == 'full':
                name = 'fill' if i % 8 == 7 else ('roll' if i % 4 == 2 else 'main')
            elif style == 'intro':
                name = 'hats' if i < n - 1 else 'fill'
            elif style == 'half':
                name = 'half'
            else:
                name = None
            plan.append((bar, name))
            bar += 1
    return plan


def bassline(song, prog, sections, reese_gain=0.8, sub_gain=1.0):
    """prog: list of root note names, one per bar (cycled). Sub + reese under full/half sections."""
    subs, reeses = [], []
    bar = 0
    for n, style in sections:
        for i in range(n):
            r = prog[bar % len(prog)]
            if style in ('full', 'half'):
                subs += [f"{r}1"] + ['-'] * 9 + ['.', '.', f"{r}1", '-', '-', '.']
                reeses += [f"{r}2"] + ['-'] * 5 + ['.', '.', f"{r}2", '-', '.', f"{r}3", '-', '.', '.', '.']
            elif style == 'breakdown':
                subs += [f"{r}1"] + ['-'] * 15
                reeses += ['.'] * 16
            else:
                subs += ['.'] * 16
                reeses += ['.'] * 16
            bar += 1
    song.add(song.melody(sub, ' '.join(subs)), gain=sub_gain, send=0.0)
    song.add(song.melody(inst_reese, ' '.join(reeses)), gain=reese_gain, send=0.05)


def risers(song, bars, length_bars=2, gain=1.0):
    buf = song.new_track()
    for b in bars:
        dur = length_bars * 16 * song.step
        song.place(buf, riser(dur), (b - length_bars) * 16)
    song.add(buf, gain=gain, send=0.4)
