"""BulletMan music v2 ("refresh", Dec 2026): every map's loop remixed for the upgraded,
gritty maps. Same rule as v1: a 172 BPM jungle / drum & bass core, with each map's own
melody and instruments on top (the v1 tunes are kept so each map keeps its identity).

What's new over v1: 64-bar arrangement (intro, drop, breakdown, build, second drop with a
counter-melody, outro), chopped breaks with ghost notes and a tops layer, a moving reese
bass, kick sidechain pumping on bass and pads, darker cinematic pads, and a sound-design
layer per map (military snares in the desert, sonar under water, station alarms in space...).

python3 tools/music/tracks/remix.py /tmp/out [map ...]   (writes <map>.wav)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from themes import *          # Harmony, TUNES, THEMES, tune_tokens, accomp_bar, NAMES12 ...
from jungle_core import *     # hard kit, BREAKS
import ambience as AMB        # one-shot event sounds (tools/music/ambience.py) reused as sound design

# intro, drop 1, breakdown, build, drop 2, outro
SECTIONS2 = [(8, 'intro'), (16, 'full'), (8, 'breakdown'), (4, 'build'), (20, 'full2'), (8, 'outro')]
TOTAL = sum(n for n, _ in SECTIONS2)

# Extra break patterns for v2 (original, synthesised kit). x = ghost, X = accent.
BREAKS2 = {
    'chop1': [(hard_kick, 'X.X.......X..x..'), (hard_snare, '....X.......X...'),
              (ghost, '.x.x...x.x.x..x.'), (hard_hat, 'x.xxx.x.x.xxx.xx')],
    'chop2': [(hard_kick, 'X..X......XX....'), (hard_snare, '....X..X.x..X..x'),
              (ghost, '.x....x.x...x.x.'), (hard_hat, 'xxx.x.xxx.x.x.xx')],
    'chop3': [(hard_kick, 'X.........X.X...'), (hard_snare, '....X.x.....X.x.'),
              (ghost, '..x..x.x.xx....x'), (hard_hat, 'x.x.xxx.x.x.xxx.')],
    'fill2': [(hard_kick, 'X.X.......X.....'), (hard_snare, '....X.xXX.xXXxXX'), (hard_hat, 'x.x.x.x.........')],
    'half': [(hard_kick, 'X.....X.........'), (hard_snare, '........X.......'), (hard_hat, 'x.x.x.x.x.x.x.x.')],
    'tops': [(hard_hat, 'x.x.x.x.x.x.x.x.'), (lambda v: hat(v, True), '..............x.')],
    'roll': [(hard_snare, 'x.x.x.x.xxxxXXXX')],
    'kickonly': [(hard_kick, 'X.........X.....'), (hard_hat, 'x.x.x.x.x.x.x.x.')],
}


def plan2():
    plan, bar = [], 0
    for n, style in SECTIONS2:
        for i in range(n):
            if style in ('full', 'full2'):
                if i % 8 == 7:
                    name = 'fill2'
                else:
                    name = ['chop1', 'chop2', 'chop1', 'chop3'][i % 4] if style == 'full2' else ['chop1', 'chop1', 'chop2', 'chop1'][i % 4]
            elif style == 'intro':
                name = 'tops' if i < 4 else ('kickonly' if i < n - 1 else 'fill2')
            elif style == 'breakdown':
                name = None if i < 4 else 'half'
            elif style == 'build':
                name = 'half' if i < n - 1 else 'roll'
            elif style == 'outro':
                name = 'chop1' if i < n - 2 else ('kickonly' if i < n - 1 else 'fill2')
            plan.append((bar, name))
            bar += 1
    return plan


class Song2(Song):
    """Song with kick sidechain ducking and a firmer master bus."""

    def __init__(self, *a, **k):
        super().__init__(*a, **k)
        self.duck_tracks = []   # (stereo, send, amount)
        self.kick_env = np.zeros(self.length + int(4 * SR))

    def add_duck(self, mono, gain=1.0, pan=0.0, send=0.2, duck=0.5):
        l = mono * gain * np.sqrt(0.5 * (1 - pan))
        r = mono * gain * np.sqrt(0.5 * (1 + pan))
        self.duck_tracks.append((np.stack([l, r], 1), send, duck))

    def mark_kick(self, step_index):
        i = int(round(step_index * self.step * SR))
        n = int(0.22 * SR)
        end = min(len(self.kick_env), i + n)
        env = np.exp(-np.arange(end - i) / (0.07 * SR))
        self.kick_env[i:end] = np.maximum(self.kick_env[i:end], env)

    def render(self, path, loop=True, master=0.92):
        for st, send, duck in self.duck_tracks:
            g = (1 - duck * self.kick_env[:len(st)])[:, None]
            self.tracks.append((st * g, send))
        mix = sum(t for t, _ in self.tracks)
        mix = mix + reverb(sum(t * s for t, s in self.tracks)) * 1.2
        body = mix[: self.length].copy()
        tail = mix[self.length:]
        body[: len(tail)] += tail[: len(body)]
        # gentle glue: soft-knee saturation, then normalise (loudness is set at encode)
        body = body / np.max(np.abs(body))
        body = np.tanh(body * 1.6) / np.tanh(1.6) * master
        write_wav(path, body)
        return body


def drums2(s, plan):
    buf = s.new_track()
    for bar, name in plan:
        if name is None:
            continue
        for sound, pat in BREAKS2[name]:
            for k, ch in enumerate(pat):
                if ch in 'xX':
                    s.place(buf, sound(1.0 if ch == 'X' else 0.6), bar * 16 + k)
                    if sound is hard_kick:
                        s.mark_kick(bar * 16 + k)
    buf = np.tanh(buf * 1.9) / 1.9 * 1.35
    s.add(buf, gain=1.3, send=0.0)   # Joe: dry drums, no reverb on the snare
    # tops: shaker 16ths and a ride on the drops, swung slightly
    tb = s.new_track()
    for bar, name in plan:
        if name in ('chop1', 'chop2', 'chop3'):
            for k in range(16):
                s.place(tb, shaker(0.9 if k % 4 == 2 else 0.45), bar * 16 + k + (0.12 if k % 2 else 0))
            for k in (2, 6, 10, 14):
                s.place(tb, ride(0.6), bar * 16 + k)
    s.add(tb, gain=0.75, pan=0.3, send=0.1)


def reese2(f, dur, vel=1.0):
    """Reese with a moving filter: blends dark and bright versions with a slow wobble."""
    n = int(dur * SR)
    e = env_adsr(n, 0.01, 0.2, 0.85, 0.06)
    x = osc('saw', f * 0.993, len(e)) + osc('saw', f * 1.007, len(e)) + 0.4 * osc('square', f * 0.5, len(e))
    dark, bright = lowpass(x, 380, 4), lowpass(x, 1400, 4)
    w = 0.5 + 0.5 * np.sin(2 * np.pi * 1.4 * np.arange(len(e)) / SR - np.pi / 2)
    return np.tanh((dark * (1 - w) + bright * w) * 1.5) * e * vel * 0.3


def bass2(s, h, prog):
    subs, reeses = [], []
    bar = 0
    for n, style in SECTIONS2:
        for i in range(n):
            r = name_of(h.note(prog[bar % len(prog)], 0, 1))
            r2 = name_of(h.note(prog[bar % len(prog)], 0, 2))
            if style in ('full', 'full2', 'outro'):
                subs += [r] + ['-'] * 9 + ['.', '.', r, '-', '-', '.']
                reeses += [r2] + ['-'] * 7 + ['.', '.', r2, '-', '-', '-', '.', '.'] if style != 'full2' or i % 2 == 0 \
                    else [r2, '-', '-', '.', r2, '-', '.', '.', r2, '-', '-', '-', '-', '-', '.', '.']
            elif style in ('breakdown', 'build'):
                subs += [r] + ['-'] * 15
                reeses += ['.'] * 16
            elif style == 'intro' and i >= 4:
                subs += [r] + ['-'] * 15
                reeses += ['.'] * 16
            else:
                subs += ['.'] * 16
                reeses += ['.'] * 16
            bar += 1
    s.add_duck(s.melody(sub, ' '.join(subs)), gain=1.05, send=0.0, duck=0.55)
    s.add_duck(s.melody(reese2, ' '.join(reeses)), gain=0.9, send=0.03, duck=0.5)


def dark_pad(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.8, 0.4, 0.85, 1.0)
    x = sum(osc('saw', f * d, len(e), phase=p) for d, p in ((0.991, 0.1), (1.0, 0.5), (1.009, 0.8)))
    x += 0.5 * osc('sine', f * 0.5, len(e))
    return lowpass(x, 1100) * e * vel * 0.11


# Per-map sound-design layer: (event function, count or positions)
def _sfx_events(name):
    E = AMB
    return {
        'desert':        [(lambda r: snare(0.5, 220) * 0.6, 'snare_roll'), (E.hiss, 6), (lambda r: whip(0.8), 'sections')],
        'underwater':    [(lambda r: inst_glass(hz(midi('E6')), 1.2, 0.8), 'sonar'), (E.bubble_ev, 20), (E.whale, 3)],
        'space':         [(lambda r: E.beep(r) * 3, 24), (lambda r: inst_pulse(hz(midi('A5')), 0.12, 0.6) , 'alarm')],
        'rainforest':    [(E.bird, 20), (lambda r: tom(0.8, 140), 'offbeats'), (E.drip, 10)],
        'antarctica':    [(lambda r: chime(0.8), 'bars'), (lambda r: E.wind(r, 0.4)[: int(3 * SR)] * 0.4, 4)],
        'steel_mill':    [(lambda r: clank(0.9), 'offbeats'), (E.hiss, 10)],
        'data_centre':   [(lambda r: E.beep(r) * 3, 40), (lambda r: inst_chip(hz(midi('C6')), 0.05, 0.6), 'glitch')],
        'mine':          [(lambda r: clank(0.7), 'bars'), (E.drip, 20), (E.cart, 2)],
        'wet_market':    [(lambda r: gong(0.8), 'sections'), (E.crowd_burst, 6), (E.sizzle, 4)],
        'haunted_house': [(E.thunder, 3), (E.creak, 8), (lambda r: chime(0.6), 'bars')],
        'office':        [(E.phone, 2), (E.printer, 3), (lambda r: inst_rhodes(hz(midi('G5')), 0.3, 0.5), 'bars')],
        'beach':         [(E.gull, 6), (lambda r: shaker(0.8), 'eighths')],
        'casino':        [(lambda r: coin(1.0), 30), (E.slot, 16), (lambda r: whip(0.8), 'sections')],
        'menu':          [(lambda r: whip(0.8), 'sections'), (lambda r: riser(1.4) * 0.6, 'drops')],
    }.get(name, [])


def sound_design(s, name):
    rng = np.random.default_rng(abs(hash('sd' + name)) % (2 ** 32))
    total = TOTAL
    starts = {}
    b = 0
    for n, st in SECTIONS2:
        starts.setdefault(st, b)
        b += n
    for fn, where in _sfx_events(name):
        buf = s.new_track()
        if isinstance(where, int):
            steps = sorted(rng.choice(total * 16, size=where, replace=False))
        elif where == 'sections':
            steps = [starts['full'] * 16, starts['full2'] * 16, starts['breakdown'] * 16]
        elif where == 'drops':
            steps = [(starts['full'] - 1) * 16, (starts['full2'] - 1) * 16]
        elif where == 'bars':
            steps = [bb * 16 + 8 for bb in range(0, total, 4)]
        elif where == 'offbeats':
            steps = [bb * 16 + k for bb in range(starts['full'], total) for k in (6, 14)
                     if not starts['breakdown'] <= bb < starts['full2']]
        elif where == 'eighths':
            steps = [bb * 16 + k for bb in range(total) for k in range(0, 16, 2)]
        elif where == 'snare_roll':   # military snare roll leading into each drop
            steps = [(starts[x] - 1) * 16 + k for x in ('full', 'full2') for k in range(0, 16)]
        elif where == 'sonar':
            steps = [bb * 16 for bb in range(0, total, 4)]
        elif where == 'alarm':
            steps = [(starts['build']) * 16 + k for k in range(0, 64, 4)]
        elif where == 'glitch':
            steps = [bb * 16 + k for bb in range(starts['full2'], starts['outro'], 4) for k in (12, 13, 14, 15)]
        else:
            steps = []
        for st in steps:
            x = fn(rng)
            s.place(buf, np.asarray(x, dtype=float), st)
        s.add(buf, gain=0.55, pan=float(rng.uniform(-0.5, 0.5)), send=0.4)


def build2(name, out_dir):
    if name == 'desert':
        cfg = DESERT_CFG
    else:
        cfg = THEMES[name]
    h = Harmony(cfg['key'], cfg['scale'])
    h.key_pc = NAMES12.index(cfg['key'])
    prog = cfg['prog']
    s = Song2(BPM, TOTAL)
    plan = plan2()
    drums2(s, plan)
    bass2(s, h, prog)
    risers(s, [8, 36], length_bars=2, gain=1.0)

    o = cfg['oct']
    REST = ['.'] * 16
    if 'tune_a' in cfg:     # desert keeps its hand-written absolute melodies
        tune_a, tune_b = cfg['tune_a'], cfg['tune_b']
        tune_low = cfg['tune_low']
        counter = cfg['counter']
    else:
        tune = TUNES[cfg['tune']]
        tune_a = tune_tokens(h, tune, prog, o + 1)
        tune_b = tune_tokens(h, tune, prog, o + 1, shift=2)[:64] + tune_a[64:]
        tune_low = tune_tokens(h, tune, prog, o)
        counter = tune_tokens(h, tune, prog, o + 1, shift=-2)
    starts, b = {}, 0
    for n, st in SECTIONS2:
        starts.setdefault(st, b)
        b += n
    # lead: A A in drop 1, B A A' in drop 2 (last 4 bars hand off to outro), fragments in outro
    lead = REST * starts['full'] + tune_a + tune_a + REST * 12 + tune_b + tune_a + tune_a[:64] + tune_a[:64]
    lead = (lead + REST * TOTAL)[:TOTAL * 16]
    plucky = (inst_glass, inst_marimba, inst_steeldrum, inst_rhodes, inst_metal)
    lg = 1.9 if cfg['lead'] in plucky or cfg['lead'].__name__ == '<lambda>' else 1.3
    s.add(s.melody(cfg['lead'], ' '.join(lead)), gain=lg, pan=0.1, send=0.45)
    if cfg.get('double'):
        s.add(s.melody(cfg['double'], ' '.join(lead)), gain=0.35, pan=-0.12, send=0.45)
    # breakdown: the tune on the breakdown instrument, low and intimate
    bd = (REST * starts['breakdown'] + tune_low + REST * TOTAL)[:TOTAL * 16]
    s.add(s.melody(cfg['bd'], ' '.join(bd)), gain=1.8 if cfg['bd'] in plucky else 1.2, pan=-0.1, send=0.6)
    # drop 2: counter-melody a third below
    cm = (REST * (starts['full2'] + 8) + counter + REST * TOTAL)[:TOTAL * 16]
    s.add(s.melody(cfg['lead2'], ' '.join(cm)), gain=0.5, pan=-0.3, send=0.5)
    # accompaniment through intro, drops and outro
    toks, bb = [], 0
    for n, st in SECTIONS2:
        for i in range(n):
            c = prog[bb % len(prog)]
            toks += accomp_bar(h, c, cfg['style'], o) if st != 'build' else ['.'] * 16
            bb += 1
    s.add_duck(s.melody(cfg['accomp'], ' '.join(toks)), gain=0.45, pan=-0.3, send=0.35, duck=0.3)
    if cfg.get('accomp2'):
        t2, bb = [], 0
        for n, st in SECTIONS2:
            for i in range(n):
                t2 += accomp_bar(h, prog[bb % len(prog)], 'stab', o) if st in ('full', 'full2') else ['.'] * 16
                bb += 1
        s.add(s.melody(cfg['accomp2'], ' '.join(t2)), gain=0.5, pan=0.3, send=0.3)
    # dark cinematic pads, ducked by the kick
    pad_inst = cfg.get('pad', dark_pad)
    for rel, g, pan in ((0, 0.55, 0.25), (2, 0.45, -0.25), (4, 0.35, 0.0)):
        p = []
        for bb in range(TOTAL):
            p += [name_of(h.note(prog[bb % len(prog)], rel, o))] + ['-'] * 15
        s.add_duck(s.melody(pad_inst, ' '.join(p)), gain=g, pan=pan, send=0.6, duck=0.45)
    sound_design(s, name)
    path = f'{out_dir}/{name}.wav'
    s.render(path)
    return path


# Desert: its own key, chords and hand-written tunes from desert.py, in this framework.
import desert as D
DESERT_CFG = dict(key='A', scale='minor', prog=[0, 0, 5, 5, 6, 6, '4M', '4M'], oct=4,
                  lead=inst_whistle, lead2=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.9),
                  accomp=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.65), style='gallop',
                  bd=lambda f, d, v=1.0: inst_pluck(f, d, v, bright=0.9))


def _desert_tokens(bars, shift_oct=0):
    toks = bars_to_tokens(bars).split()
    if shift_oct:
        toks = [name_of(midi(t) + 12 * shift_oct) if t not in ('.', '-') else t for t in toks]
    return toks


DESERT_CFG['tune_a'] = _desert_tokens(D.MEL_A)
DESERT_CFG['tune_b'] = _desert_tokens(D.MEL_B)
DESERT_CFG['tune_low'] = _desert_tokens(D.MEL_A, -1)
DESERT_CFG['counter'] = _desert_tokens(D.MEL_A, -1)

ALL = ['menu', 'desert', 'underwater', 'space', 'rainforest', 'antarctica', 'steel_mill', 'data_centre',
       'mine', 'wet_market', 'haunted_house', 'office', 'beach', 'casino']

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for nm in sys.argv[2:] or ALL:
        print('remix', nm, flush=True)
        build2(nm, out)
