import sys
import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import *

OUT = sys.argv[1]


def bass_bounce(roots, oct_lo=2):
    toks = []
    for r in roots:
        lo, hi = f"{r}{oct_lo}", f"{r}{oct_lo + 1}"
        toks += [lo, '.', hi, '.'] * 4
    return ' '.join(toks)


def arp(chords, octave=5, steps=16):
    toks = []
    for ch in chords:
        notes = [f"{n}{octave}" for n in ch] + [f"{ch[0]}{octave + 1}"]
        seq = notes + notes[-2:0:-1]
        toks += [seq[i % len(seq)] for i in range(steps)]
    return ' '.join(toks)


# ---------------- A: Retro arcade action (E minor, 140 BPM) ----------------
def sample_a():
    s = Song(140, 16)
    roots = ['E', 'C', 'D', 'B'] * 4
    chords = [('E', 'G', 'B'), ('C', 'E', 'G'), ('D', 'F#', 'A'), ('B', 'D#', 'F#')] * 4
    s.add(s.melody(inst_saw_bass, bass_bounce(roots), cutoff=700), gain=1.0, send=0.05)
    s.add(s.melody(inst_pulse, arp(chords), duty=0.125), gain=0.35, pan=-0.4, send=0.3)
    lead1 = """E5 - - - B4 - E5 - G5 - - - F#5 - E5 -
               G5 - - - E5 - - - C5 - D5 - E5 - - -
               F#5 - - - D5 - A5 - - - G5 - F#5 - D5 -
               D#5 - - - - - B4 - D#5 - F#5 - B5 - - -"""
    lead2 = """B5 - - - G5 - E5 - B5 - - - A5 - G5 -
               E5 - G5 - C6 - - - B5 - G5 - E5 - - -
               A5 - - - F#5 - D5 - A5 - B5 - A5 - F#5 -
               B5 - - - - - - - D#5 - F#5 - A5 - B5 -"""
    lead = ' '.join(['.'] * 64) + ' ' + lead1 + ' ' + lead2 + ' ' + lead1
    s.add(s.melody(inst_pulse, lead, duty=0.25, vib=0.006), gain=0.8, pan=0.15, send=0.35)
    s.add(s.melody(inst_pulse, lead, octave_shift=-1, duty=0.5), gain=0.25, pan=-0.15, send=0.3)
    s.add(s.melody(inst_pad, ' '.join(sum([[f"{c[0]}4"] + ['-'] * 15 for c in chords], []))), gain=0.6, send=0.5)
    s.add(s.melody(inst_pad, ' '.join(sum([[f"{c[1]}4"] + ['-'] * 15 for c in chords], []))), gain=0.5, send=0.5)
    drums = [(kick, 'X...x.....X.x...'), (snare, '....X.......X..x'), (hat, 'x.x.x.x.x.x.x.x.')]
    s.add(s.drums(drums, repeat=16), gain=0.9, send=0.12)
    s.add(s.drums([(lambda v: hat(v, True), '..............x.')], repeat=16), gain=0.6, pan=0.3)
    s.add(s.drums([(snare, '....x...x.x.xxxx')], start_bar=3), gain=0.7)  # intro fill
    s.render(f'{OUT}/A_retro_arcade.wav')


# ---------------- B: Desert western (A minor, 96 BPM, triplet gallop) ----------------
def sample_b():
    s = Song(96, 12, steps_per_bar=12)
    prog = [('A', 'E', 'A', 'C'), ('G', 'D', 'G', 'B'), ('F', 'C', 'F', 'A'), ('E', 'B', 'E', 'G#')] * 3
    gtr = []
    for r, f5, o, t in prog:
        gtr += [f"{r}3", f"{f5}3", f"{o}4", f"{t}4", f"{o}4", f"{f5}3"] * 2
    s.add(s.melody(inst_pluck, ' '.join(gtr), bright=0.6), gain=0.9, pan=-0.3, send=0.35)
    low = []
    for r, *_ in prog:
        low += [f"{r}2", '-', '-', '-', '-', '-', f"{r}2", '-', '-', '-', '-', '-']
    s.add(s.melody(inst_pluck, ' '.join(low), bright=0.2), gain=0.8, send=0.2)
    w1 = """E5 - - - - - - - - A5 - -  G5 - - - - - D5 - - - - -
            F5 - - - - - E5 - - D5 - -  E5 - - - - - - - - - - ."""
    w2 = """A5 - - - - - C6 - - B5 - -  B5 - - - - - G5 - - - - -
            A5 - - - - - G#5 - - F5 - -  E5 - - - - - - - - . . ."""
    whistle = ' '.join(['.'] * 48) + ' ' + w1 + ' ' + w2
    s.add(s.melody(inst_whistle, whistle), gain=1.0, pan=0.2, send=0.55)
    s.add(s.drums([(lambda v: tom(v, 70), 'X.xX.xX.xX.x'), (shaker, 'xxxxxxxxxxxx')], repeat=12), gain=0.8, send=0.15)
    s.add(s.drums([(lambda v: snare(v * 0.7, 180), '...X.....X..')], start_bar=4, repeat=8), gain=0.6, send=0.3)
    s.render(f'{OUT}/B_desert_western.wav')


# ---------------- C: Dark electronic (D minor, 170 BPM) ----------------
def sample_c():
    s = Song(170, 20)
    roots = ['D', 'Bb', 'G', 'A'] * 5
    chords = [('D', 'F', 'A'), ('Bb', 'D', 'F'), ('G', 'Bb', 'D'), ('A', 'C#', 'E')] * 5
    bass = []
    for i, r in enumerate(roots):
        bar = [f"{r}2", '-', '-', '-', '-', '-', '.', '.', f"{r}2", '-', '.', f"{r}3", '-', '.', '.', '.']
        bass += bar if i >= 4 else ['.'] * 16
    s.add(s.melody(inst_reese, ' '.join(bass)), gain=1.1, send=0.05)
    pad = []
    for c in chords:
        pad += [f"{c[0]}4"] + ['-'] * 15
    s.add(s.melody(inst_pad, ' '.join(pad)), gain=0.9, pan=-0.2, send=0.6)
    s.add(s.melody(inst_pad, ' '.join(sum([[f"{c[2]}4"] + ['-'] * 15 for c in chords], []))), gain=0.7, pan=0.2, send=0.6)
    a = []
    for c in chords:
        n = [f"{c[0]}5", f"{c[2]}5", f"{c[1]}6", f"{c[2]}5"]
        a += [n[0], '.', n[1], '.', n[2], '.', n[3], n[1], '.', n[0], '.', n[2], '.', '.', n[3], '.']
    s.add(s.melody(inst_bell, ' '.join(a)), gain=0.5, pan=0.35, send=0.5)
    hook = """D6 - - . C6 - A5 - - - - . F5 - G5 -
              F5 - - . D5 - - - - - - . . . . .
              D6 - - . C6 - A5 - - - - . Bb5 - A5 -
              G5 - - . E5 - - - C#6 - - - . . . ."""
    lead = ' '.join(['.'] * (8 * 16)) + ' ' + hook + ' ' + hook
    s.add(s.melody(inst_pulse, lead, duty=0.3, vib=0.008), gain=0.6, pan=0.1, send=0.5)
    s.add(s.melody(inst_saw_bass, lead, octave_shift=-1, cutoff=2500), gain=0.25, pan=-0.1, send=0.4)
    brk = [(kick, 'X.........X.....'), (snare, '....X.......X...'), (lambda v: snare(v * 0.35), '.......x.x....x.'),
           (hat, 'x.xxx.x.x.xxx.xx')]
    s.add(s.drums(brk, start_bar=4, repeat=16), gain=0.9, send=0.1)
    s.add(s.drums([(hat, 'x.x.x.x.x.x.x.x.')], repeat=4), gain=0.5, pan=0.2, send=0.3)
    s.render(f'{OUT}/C_dark_electronic.wav')


which = sys.argv[2] if len(sys.argv) > 2 else 'abc'
for k in which:
    {'a': sample_a, 'b': sample_b, 'c': sample_c}[k]()
