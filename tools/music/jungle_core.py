"""Shared jungle / drum & bass core used by every BulletMan level track.
Each level adds its own theme melody and instruments on top."""
from synth import *

BPM = 172

# 16-step break patterns (synthesised, original). X = accent, x = ghost
BREAKS = {
    'main': [(kick, 'X.........X.....'), (snare, '....X.......X...'),
             (lambda v: snare(v * 0.4, 260), '.......x.x....x.'), (hat, 'x.x.x.x.x.x.x.x.')],
    'roll': [(kick, 'X.X.......X..x..'), (snare, '....X..x.x..X...'),
             (lambda v: snare(v * 0.4, 260), '.x....x......x.x'), (hat, 'x.xxx.x.x.xxx.x.')],
    'fill': [(kick, 'X.........X.....'), (snare, '....X.x.X.xxXxXX'), (hat, 'x.x.x.x.........')],
    'hats': [(hat, 'x.x.x.x.x.x.x.x.'), (lambda v: hat(v, True), '..............x.')],
    'half': [(kick, 'X...............'), (snare, '........X.......'), (hat, 'x...x...x...x...')],
}


def break_track(song, plan, gain=0.95):
    """plan: list of (bar, pattern_name). Appends drum tracks to the song."""
    buf = song.new_track()
    for bar, name in plan:
        if name is None:
            continue
        for sound, pat in BREAKS[name]:
            for k, ch in enumerate(pat):
                if ch in 'xX':
                    song.place(buf, sound(1.0 if ch == 'X' else 0.6), bar * 16 + k)
    song.add(buf, gain=gain, send=0.1)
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
