"""Desert level: jungle core + spaghetti-western whistle and twangy guitar. A minor, 172 BPM."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from jungle_core import *

SECTIONS = [(8, 'intro'), (16, 'full'), (8, 'breakdown'), (16, 'full')]
PROG = ['A', 'A', 'F', 'F', 'G', 'G', 'E', 'E']
CHORDS = {'A': ('A', 'C', 'E'), 'F': ('F', 'A', 'C'), 'G': ('G', 'B', 'D'), 'E': ('E', 'G#', 'B')}
REST = [('.', 16)]

MEL_A = [[('E5', 6), ('A5', 6), ('B5', 4)], [('C6', 10), ('B5', 3), ('A5', 3)],
         [('A5', 8), ('F5', 4), ('E5', 4)], [('F5', 12), ('.', 4)],
         [('D5', 6), ('G5', 6), ('A5', 4)], [('B5', 10), ('A5', 3), ('G5', 3)],
         [('G#5', 8), ('E5', 4), ('F5', 4)], [('E5', 12), ('.', 4)]]
MEL_B = [[('A5', 4), ('C6', 4), ('E6', 8)], [('D6', 6), ('C6', 6), ('B5', 4)],
         [('C6', 8), ('A5', 8)], [('F5', 6), ('A5', 6), ('C6', 4)],
         [('B5', 8), ('D6', 8)], [('G5', 12), ('.', 4)],
         [('G#5', 4), ('B5', 4), ('D6', 4), ('F6', 4)], [('E6', 12), ('.', 4)]]


def guitar_bar(root, style):
    c = CHORDS[root]
    lo = f"{c[0]}3"
    if style == 'arp':  # galloping western arpeggio
        n = [lo, f"{c[1]}4", f"{c[2]}4", f"{c[0]}4"]
        return [n[0], '.', n[2], n[3], n[1], '.', n[2], n[3], n[0], '.', n[2], n[3], n[1], '.', n[3], n[2]]
    if style == 'stab':
        return [lo, '-', '.', '.', '.', '.', f"{c[2]}4", '.', '.', '.', lo, '.', '.', '.', '.', '.']
    return ['.'] * 16


def build(out_dir):
    s = Song(BPM, sum(n for n, _ in SECTIONS))
    plan = standard_plan(SECTIONS)
    break_track(s, plan)
    bassline(s, PROG, SECTIONS)
    risers(s, [8, 32])

    gtr, pad, mel, twang = [], [], [], []
    bar = 0
    for n, style in SECTIONS:
        for i in range(n):
            r = PROG[bar % 8]
            c = CHORDS[r]
            gtr += guitar_bar(r, 'arp' if style in ('intro', 'breakdown') else ('stab' if i < 8 else 'arp'))
            pad += [f"{c[0]}4", '-'] + ['-'] * 14
            bar += 1
    # melodies: whistle A in first full, guitar twang lead in breakdown, whistle B + A in last full
    mel = [REST] * 8 + MEL_A + MEL_A + [REST] * 8 + MEL_B + MEL_A
    twang = [REST] * 24 + MEL_A + [REST] * 16

    s.add(s.melody(inst_pluck, ' '.join(gtr), bright=0.65), gain=0.55, pan=-0.35, send=0.35)
    s.add(s.melody(inst_pad, ' '.join(pad)), gain=0.55, pan=0.25, send=0.6)
    s.add(s.melody(inst_whistle, bars_to_tokens(mel)), gain=0.95, pan=0.15, send=0.55)
    s.add(s.melody(inst_pluck, bars_to_tokens(twang), octave_shift=-1, bright=0.9), gain=0.9, pan=0.1, send=0.5)
    # whip cracks on section downbeats for flavour
    wb = s.new_track()
    for b in (8, 16, 32, 40):
        s.place(wb, whip(), b * 16)
    s.add(wb, gain=0.7, pan=0.5, send=0.5)
    path = f'{out_dir}/desert.wav'
    s.render(path)
    return path


if __name__ == '__main__':
    build(sys.argv[1])
