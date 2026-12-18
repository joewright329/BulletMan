"""Every BulletMan level loop except desert (see desert.py) plus the menu music.
Same jungle / drum & bass core for all; each level swaps the key, chords, melody and
instruments to fit its setting.

Melodies are written in scale steps counted from each bar's chord root (0 = root,
2 = third, 4 = fifth, 7 = octave), so a tune always sits on its chords.
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from jungle_core import *

SCALES = {
    'minor': [0, 2, 3, 5, 7, 8, 10], 'dorian': [0, 2, 3, 5, 7, 9, 10], 'major': [0, 2, 4, 5, 7, 9, 11],
    'phrygian': [0, 1, 3, 5, 7, 8, 10], 'mixolydian': [0, 2, 4, 5, 7, 9, 10],
}
SECTIONS = [(8, 'intro'), (16, 'full'), (8, 'breakdown'), (16, 'full')]

# Original melodies, one per level (bar | bar | ... , "step:length", r = rest)
TUNES = {
    'float':   "4:6 7:6 9:4 | 7:10 6:3 4:3 | 2:8 4:4 2:4 | 0:12 r:4 | 4:6 7:6 8:4 | 9:10 7:3 4:3 | 4:8 2:4 1:4 | 0:12 r:4",
    'orbit':   "0:2 4:2 7:2 9:4 7:2 4:4 | 2:4 4:4 6:8 | 7:2 6:2 4:2 2:4 0:2 2:4 | 4:12 r:4 | 0:2 4:2 7:2 9:4 11:2 9:4 | 7:8 9:4 7:4 | 4:2 2:2 0:4 2:4 4:4 | 0:12 r:4",
    'temple':  "4:3 4:3 2:2 4:8 | 7:4 4:4 2:8 | 0:3 2:3 4:2 7:4 4:4 | 2:12 r:4 | 4:3 4:3 2:2 4:8 | 9:4 7:4 4:8 | 2:3 4:3 2:2 0:4 -1:4 | 0:12 r:4",
    'ice':     "7:8 4:8 | 2:8 4:4 7:4 | 9:12 7:4 | 4:16 | 7:8 9:8 | 11:8 9:4 7:4 | 4:8 2:8 | 0:16",
    'forge':   "0:2 0:2 r:2 0:2 1:4 0:4 | 4:2 4:2 r:2 4:2 3:4 1:4 | 0:2 0:2 r:2 0:2 1:4 4:4 | 3:8 1:4 0:4 | 7:2 7:2 r:2 7:2 6:4 4:4 | 4:2 4:2 r:2 4:2 3:4 1:4 | 0:2 1:2 3:2 4:2 3:4 1:4 | 0:12 r:4",
    'circuit': "0:2 7:2 4:2 7:2 0:2 7:2 4:2 9:2 | 7:4 4:4 2:4 4:4 | 0:2 7:2 4:2 7:2 0:2 7:2 11:2 9:2 | 7:12 r:4 | 4:2 9:2 7:2 9:2 4:2 9:2 7:2 11:2 | 9:4 7:4 4:4 2:4 | 0:2 2:2 4:2 7:2 4:2 2:2 0:4 | 0:12 r:4",
    'dig':     "0:4 2:2 4:2 7:6 4:2 | 2:4 0:4 2:8 | 4:4 7:2 9:2 7:6 4:2 | 4:12 r:4 | 0:4 2:2 4:2 7:6 9:2 | 7:4 4:4 2:8 | 4:4 2:2 0:2 -1:4 1:4 | 0:12 r:4",
    'lantern': "4:4 7:4 4:2 2:2 0:4 | 2:8 4:8 | 7:4 9:4 7:2 4:2 2:4 | 4:12 r:4 | 4:4 7:4 9:2 7:2 4:4 | 2:8 0:8 | 2:4 4:4 7:4 4:4 | 0:12 r:4",
    'spook':   "4:8 3:4 2:4 | 0:12 r:4 | 4:4 7:4 6:8 | 4:12 r:4 | 7:8 6:4 4:4 | 2:12 r:4 | 4:4 3:4 1:4 -1:4 | 0:12 r:4",
    'memo':    "2:3 4:3 6:2 7:8 | 6:3 4:3 2:2 4:8 | 2:3 4:3 6:2 9:6 7:2 | 6:12 r:4 | 4:3 6:3 7:2 9:8 | 7:3 6:3 4:2 2:8 | 1:3 2:3 4:2 6:4 4:4 | 0:12 r:4",
    'sunny':   "0:2 2:2 4:4 7:2 4:2 r:4 | 4:2 7:2 9:4 7:4 4:4 | 0:2 2:2 4:4 7:2 9:2 r:4 | 7:12 r:4 | 9:2 7:2 4:4 2:2 4:2 r:4 | 7:2 4:2 2:4 0:4 2:4 | 4:4 2:4 1:4 2:4 | 0:12 r:4",
    'jackpot': "7:2 7:2 4:2 7:2 9:2 7:2 4:2 2:2 | 4:2 4:2 2:2 4:2 7:4 r:4 | 7:2 7:2 9:2 11:2 9:2 7:2 4:2 7:2 | 9:4 11:4 14:8 | 7:2 7:2 4:2 7:2 9:2 7:2 4:2 2:2 | 4:2 7:2 9:2 7:2 4:4 2:4 | 0:2 2:2 4:2 7:2 9:2 7:2 4:2 2:2 | 0:12 r:4",
    'title':   "0:4 4:4 7:6 6:2 | 4:6 2:2 4:8 | 2:4 4:4 7:4 9:4 | 7:12 r:4 | 0:4 4:4 7:6 9:2 | 11:6 9:2 7:8 | 4:4 2:4 1:4 2:4 | 0:12 r:4",
}

# key, scale, chord roots per bar (scale steps; 'M' = force a major chord), lead octave,
# instruments, accompaniment style and flavour hits
THEMES = {
    'menu':          dict(key='E', scale='minor', prog=[0, 5, 2, 6, 0, 5, 3, '4M'], tune='title', oct=4,
                          lead=inst_supersaw, lead2=inst_pulse, double=inst_pulse, accomp=inst_pulse, style='arp16',
                          bd=inst_glass, extra=[(whip, 'sections')]),
    'underwater':    dict(key='D', scale='dorian', prog=[0, 0, 3, 3, 6, 6, 4, 4], tune='float', oct=4,
                          lead=inst_glass, lead2=inst_flute, accomp=inst_rhodes, style='arp8', bd=inst_theremin,
                          extra=[(bubble, 'random')]),
    'space':         dict(key='F#', scale='minor', prog=[0, 0, 5, 5, 3, 3, '4M', '4M'], tune='orbit', oct=3,
                          lead=inst_pulse, lead2=inst_glass, accomp=inst_chip, style='arp16', bd=inst_theremin,
                          extra=[(chime, 'bars')]),
    'rainforest':    dict(key='G', scale='dorian', prog=[0, 0, 6, 6, 3, 3, 4, 4], tune='temple', oct=3,
                          lead=inst_flute, lead2=inst_marimba, accomp=inst_marimba, style='arp8', bd=inst_marimba,
                          extra=[(lambda v: tom(v, 220), 'offbeats')]),
    'antarctica':    dict(key='B', scale='minor', prog=[0, 5, 2, 6, 0, 5, 3, '4M'], tune='ice', oct=3,
                          lead=inst_glass, lead2=inst_flute, accomp=inst_glass, style='sparse', bd=inst_whistle,
                          extra=[(chime, 'bars')]),
    'steel_mill':    dict(key='E', scale='phrygian', prog=[0, 0, 1, 1, 5, 5, 6, 1], tune='forge', oct=3,
                          lead=inst_brass, lead2=inst_metal, accomp=inst_metal, style='stab', bd=inst_metal,
                          extra=[(clank, 'offbeats')]),
    'data_centre':   dict(key='C', scale='minor', prog=[0, 0, 5, 5, 3, 3, '4M', '4M'], tune='circuit', oct=4,
                          lead=inst_chip, lead2=inst_pulse, accomp=inst_chip, style='arp16', bd=inst_glass, extra=[]),
    'mine':          dict(key='D', scale='minor', prog=[0, 0, 3, 3, 5, 5, '4M', '4M'], tune='dig', oct=4,
                          lead=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.95), lead2=inst_organ,
                          accomp=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.5), style='gallop', bd=inst_organ,
                          extra=[(clank, 'bars')]),
    'wet_market':    dict(key='G', scale='major', prog=[0, 0, 5, 5, 3, 3, 4, 4], tune='lantern', oct=3,
                          lead=inst_erhu, lead2=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=1.0),
                          accomp=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.8), style='arp8', bd=inst_erhu,
                          extra=[(gong, 'sections')]),
    'haunted_house': dict(key='C', scale='minor', prog=[0, 0, 5, 5, 3, 3, '4M', '4M'], tune='spook', oct=4,
                          lead=inst_theremin, lead2=inst_organ, accomp=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=1.0),
                          style='arp8', bd=inst_organ, pad=inst_organ, extra=[(chime, 'bars')]),
    'office':        dict(key='D#', scale='major', prog=[0, 0, 5, 5, 1, 1, 4, 4], tune='memo', oct=4,
                          lead=inst_rhodes, lead2=inst_flute, accomp=inst_rhodes, style='stab7', bd=inst_flute, extra=[]),
    'beach':         dict(key='C', scale='major', prog=[0, 0, 3, 3, 5, 5, 4, 4], tune='sunny', oct=4,
                          lead=inst_steeldrum, lead2=inst_whistle, accomp=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.8),
                          style='offbeat', bd=inst_steeldrum, extra=[(shaker, 'eighths')]),
    'casino':        dict(key='A#', scale='minor', prog=[0, 0, 5, 5, 3, 3, '4M', '4M'], tune='jackpot', oct=3,
                          lead=inst_brass, lead2=inst_organ, double=inst_supersaw, accomp=inst_chip, style='arp16',
                          accomp2=inst_brass, bd=inst_organ, extra=[(coin, 'random'), (coin, 'random'), (whip, 'sections')]),
}


class Harmony:
    def __init__(self, key, scale):
        self.off = SCALES[scale]

    def step(self, d, base):
        return base + self.off[d % 7] + 12 * (d // 7)

    def chord(self, deg):
        major = isinstance(deg, str) and deg.endswith('M')
        d = int(str(deg).rstrip('M'))
        r = self.step(d, 0)
        third, fifth = self.step(d + 2, 0), self.step(d + 4, 0)
        fix = (major and third - r == 3)
        return d, r, third + (1 if fix else 0), fifth, (third % 12) if fix else None

    def note(self, chord_deg, rel, octave):
        d, r, t, f, fix_pc = self.chord(chord_deg)
        base = midi(f"C{octave}") + (midi(f"{KEY_NAME[self.key_pc]}0") - midi("C0"))
        if self.off[d % 7] > 7:  # keep chord roots near the key note so tunes stay in range
            base -= 12
        m = self.step(d + rel, base)
        if fix_pc is not None and (m - base) % 12 == fix_pc:
            m += 1
        return m


KEY_NAME = NAMES12


def tune_tokens(h, tune, prog, octave, bar_offset=0, shift=0):
    toks = []
    for i, bar in enumerate(tune.split('|')):
        c = prog[(i + bar_offset) % len(prog)]
        for tok in bar.split():
            s, ln = tok.split(':')
            ln = int(ln)
            if s == 'r':
                toks += ['.'] * ln
            else:
                toks += [name_of(h.note(c, int(s) + shift, octave))] + ['-'] * (ln - 1)
    return toks


def accomp_bar(h, c, style, octave):
    n = lambda rel, o=octave: name_of(h.note(c, rel, o))
    if style == 'arp16':
        seq = [n(0), n(2), n(4), n(7), n(4), n(2)]
        return [seq[i % 6] for i in range(16)]
    if style == 'arp8':
        seq = [n(0), n(4), n(7), n(2, octave + 1)]
        return sum([[seq[i % 4], '.'] for i in range(8)], [])
    if style == 'gallop':
        return [n(0, octave - 1), '.', n(4), n(7), n(0, octave - 1), '.', n(4), n(7)] * 2
    if style == 'sparse':
        return [n(7), '-', '-', '-', '.', '.', n(4), '-', '-', '.', '.', '.', n(9), '-', '.', '.']
    if style in ('stab', 'stab7', 'offbeat'):
        top = n(6) if style == 'stab7' else n(4)
        if style == 'offbeat':
            return ['.', '.', n(2), '.'] * 4
        return [n(0), '.', '.', top, '.', '.', n(2), '.', '.', '.', top, '.', '.', '.', '.', '.']
    return ['.'] * 16


def chord_track(song, h, prog, inst, style, octave, sections, which=('intro', 'full', 'breakdown')):
    toks, bar = [], 0
    for nb, sty in sections:
        for i in range(nb):
            toks += accomp_bar(h, prog[bar % len(prog)], style, octave) if sty in which else ['.'] * 16
            bar += 1
    return song.melody(inst, ' '.join(toks))


def build(name, out_dir):
    cfg = THEMES[name]
    h = Harmony(cfg['key'], cfg['scale'])
    h.key_pc = NAMES12.index(cfg['key'])
    prog = cfg['prog']
    total = sum(n for n, _ in SECTIONS)
    s = Song(BPM, total)
    break_track(s, standard_plan(SECTIONS))
    roots = [name_of(h.note(c, 0, 2))[:-1] for c in prog]
    bassline(s, roots, SECTIONS)
    risers(s, [8, 32])

    tune = TUNES[cfg['tune']]
    o = cfg['oct']
    rest = ['.'] * (8 * 16)
    tune_a = tune_tokens(h, tune, prog, o + 1)
    tune_b = tune_tokens(h, tune, prog, o + 1, shift=2)[:64] + tune_a[64:]  # variation: first half up a third
    main = rest + tune_a + tune_a + rest + tune_b + tune_a
    bd = rest * 3 + tune_tokens(h, tune, prog, o) + rest * 2
    plucky = (inst_glass, inst_marimba, inst_steeldrum, inst_rhodes, inst_metal)
    lg = 1.9 if cfg['lead'] in plucky or 'pluck' in getattr(cfg['lead'], '__qualname__', '') or cfg['lead'].__name__ == '<lambda>' else 1.3
    s.add(s.melody(cfg['lead'], ' '.join(main)), gain=lg, pan=0.12, send=0.45)
    if cfg.get('double'):
        s.add(s.melody(cfg['double'], ' '.join(main)), gain=0.35, pan=-0.12, send=0.45)
    s.add(s.melody(cfg['bd'], ' '.join(bd)), gain=1.8 if cfg['bd'] in plucky else 1.2, pan=-0.1, send=0.55)
    # second voice: harmony a third below in the last section
    harm = rest * 5 + tune_tokens(h, tune, prog, o + 1, shift=-2)
    s.add(s.melody(cfg['lead2'], ' '.join(harm[:total * 16])), gain=0.45, pan=-0.3, send=0.5)

    s.add(chord_track(s, h, prog, cfg['accomp'], cfg['style'], o, SECTIONS), gain=0.5, pan=-0.3, send=0.35)
    if cfg.get('accomp2'):
        s.add(chord_track(s, h, prog, cfg['accomp2'], 'stab', o, SECTIONS, ('full',)), gain=0.5, pan=0.3, send=0.3)
    pad_inst = cfg.get('pad', inst_pad)
    pad = []
    for b in range(total):
        c = prog[b % len(prog)]
        pad += [name_of(h.note(c, 0, o))] + ['-'] * 15
    pad3 = []
    for b in range(total):
        c = prog[b % len(prog)]
        pad3 += [name_of(h.note(c, 2, o))] + ['-'] * 15
    s.add(s.melody(pad_inst, ' '.join(pad)), gain=0.5, pan=0.25, send=0.6)
    s.add(s.melody(pad_inst, ' '.join(pad3)), gain=0.4, pan=-0.25, send=0.6)

    rng = np.random.default_rng(hash(name) % 1000)
    for fn, where in cfg['extra']:
        buf = s.new_track()
        if where == 'sections':
            steps = [b * 16 for b in (8, 16, 32, 40)]
        elif where == 'bars':
            steps = [b * 16 + 8 for b in range(0, total, 4)]
        elif where == 'offbeats':
            steps = [b * 16 + k for b in range(8, total) for k in (6, 14) if b not in range(24, 32)]
        elif where == 'eighths':
            steps = [b * 16 + k for b in range(total) for k in range(0, 16, 2)]
        else:
            steps = sorted(rng.choice(total * 16, size=total // 2, replace=False))
        for st in steps:
            s.place(buf, fn(0.8), st)
        s.add(buf, gain=0.6, pan=float(rng.uniform(-0.5, 0.5)), send=0.4)
    path = f'{out_dir}/{name}.wav'
    s.render(path)
    return path


if __name__ == '__main__':
    names = sys.argv[2:] or list(THEMES)
    for nm in names:
        print('rendering', nm, flush=True)
        build(nm, sys.argv[1])
