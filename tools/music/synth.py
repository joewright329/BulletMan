"""Tiny numpy synth + step sequencer for BulletMan music. All sounds are generated
from scratch (oscillators, noise, Karplus-Strong), so the output is fully original."""
import numpy as np
from scipy.signal import lfilter, butter, sosfilt
import wave, subprocess

SR = 44100
NOTE_IDX = {'C': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6,
            'Gb': 6, 'G': 7, 'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11}


def midi(name):
    n, o = name[:-1], int(name[-1])
    return 12 * (o + 1) + NOTE_IDX[n]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def env_adsr(n, a=0.005, d=0.1, s=0.7, r=0.05):
    a, d, r = int(a * SR), int(d * SR), int(r * SR)
    e = np.full(n + r, s, dtype=float)
    a = max(a, 1)
    e[:a] = np.linspace(0, 1, a)[: len(e)]
    e[a:a + d] = np.linspace(1, s, len(e[a:a + d]))
    e[n:] = np.linspace(e[n - 1] if n > 0 else s, 0, r)
    return e


def osc(kind, f, n, phase=0.0, vib=0.0, vib_rate=5.5, duty=0.5):
    t = np.arange(n) / SR
    fm = f * (1 + vib * np.sin(2 * np.pi * vib_rate * t) * np.clip(t / 0.25, 0, 1))
    ph = phase + np.cumsum(fm) / SR
    ph = ph % 1.0
    if kind == 'sine':
        return np.sin(2 * np.pi * ph)
    if kind == 'saw':
        return 2 * ph - 1
    if kind == 'square':
        return np.where(ph < duty, 1.0, -1.0)
    if kind == 'tri':
        return 4 * np.abs(ph - 0.5) - 1
    raise ValueError(kind)


def lowpass(x, cutoff, order=2):
    sos = butter(order, min(cutoff, SR / 2 - 100) / (SR / 2), 'low', output='sos')
    return sosfilt(sos, x)


def highpass(x, cutoff, order=2):
    sos = butter(order, cutoff / (SR / 2), 'high', output='sos')
    return sosfilt(sos, x)


def bandpass(x, lo, hi, order=2):
    sos = butter(order, [lo / (SR / 2), hi / (SR / 2)], 'band', output='sos')
    return sosfilt(sos, x)


# ---------- instruments: each returns a mono array for one note ----------

def inst_pulse(f, dur, vel=1.0, duty=0.25, vib=0.004):
    n = int(dur * SR)
    e = env_adsr(n, 0.004, 0.08, 0.6, 0.06)
    x = osc('square', f, len(e), vib=vib, duty=duty)
    return lowpass(x, 6000) * e * vel * 0.35


def inst_saw_bass(f, dur, vel=1.0, cutoff=900):
    n = int(dur * SR)
    e = env_adsr(n, 0.003, 0.12, 0.5, 0.03)
    x = osc('saw', f, len(e)) + 0.5 * osc('square', f / 2, len(e))
    # filter envelope approximation: blend bright attack with darker body
    bright = lowpass(x, cutoff * 3)
    dark = lowpass(x, cutoff)
    fe = np.exp(-np.arange(len(e)) / (0.06 * SR))
    return (bright * fe + dark * (1 - fe)) * e * vel * 0.4


def inst_reese(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.01, 0.2, 0.8, 0.08)
    x = osc('saw', f * 0.995, len(e)) + osc('saw', f * 1.005, len(e)) + 0.6 * osc('sine', f / 2, len(e))
    return lowpass(x, 700, 4) * e * vel * 0.35


def inst_pad(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.4, 0.3, 0.8, 0.6)
    x = sum(osc('saw', f * d, len(e), phase=p) for d, p in ((0.993, 0.1), (1.0, 0.5), (1.007, 0.8)))
    return lowpass(x, 1800) * e * vel * 0.12


_PLUCK_CACHE = {}


def inst_pluck(f, dur, vel=1.0, bright=0.5):
    """Karplus-Strong plucked string (twangy guitar). Cached per note."""
    key = (round(f, 2), round(dur, 3), bright)
    if key not in _PLUCK_CACHE:
        _PLUCK_CACHE[key] = _pluck(f, dur, bright)
    return _PLUCK_CACHE[key] * vel


def _pluck(f, dur, bright):
    vel = 1.0
    n = int(max(dur, 0.6) * SR)
    p = int(SR / f)
    rng = np.random.default_rng(int(f * 100))
    buf = lowpass(rng.uniform(-1, 1, p), 2000 + 6000 * bright)
    out = np.zeros(n)
    out[:p] = buf
    decay = 0.996
    for i in range(p + 1, n):  # simple loop, fine for short notes
        out[i] = decay * 0.5 * (out[i - p] + out[i - p - 1])
    e = np.ones(n)
    rel = int(0.05 * SR)
    stop = int(dur * SR)
    if stop < n:
        e[stop:] = 0
        e[stop:stop + rel] = np.linspace(1, 0, len(e[stop:stop + rel]))
    return out * e * vel * 0.6


def inst_whistle(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.06, 0.1, 0.85, 0.12)
    x = osc('sine', f, len(e), vib=0.008, vib_rate=5.0)
    breath = bandpass(np.random.default_rng(1).normal(0, 1, len(e)), f * 0.9, f * 1.2) * 0.08
    return (x + breath) * e * vel * 0.3


def inst_bell(f, dur, vel=1.0):
    n = int(max(dur, 0.8) * SR)
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * f * 3.5 * t) * 2.0 * np.exp(-t * 6)
    x = np.sin(2 * np.pi * f * t + mod) * np.exp(-t * 3.5)
    return x * vel * 0.25


def inst_organ(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.02, 0.05, 0.9, 0.1)
    x = sum(a * osc('sine', f * h, len(e), vib=0.003) for h, a in ((0.5, 0.6), (1, 1), (2, 0.5), (3, 0.3), (4, 0.2)))
    return x * e * vel * 0.12


# ---------- drums ----------

def kick(vel=1.0, punch=1.0):
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    f = 45 + 120 * np.exp(-t * 35) * punch
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9)
    click = np.random.default_rng(2).normal(0, 1, n) * np.exp(-t * 400) * 0.3
    return np.tanh((x + click) * 1.6) * vel * 0.8


def snare(vel=1.0, tone=200):
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    noise = bandpass(np.random.default_rng(3).normal(0, 1, n), 1200, 9000) * np.exp(-t * 18)
    body = np.sin(2 * np.pi * tone * t) * np.exp(-t * 30)
    return (noise * 0.7 + body * 0.6) * vel * 0.6


def hat(vel=1.0, open_=False):
    n = int((0.3 if open_ else 0.06) * SR)
    t = np.arange(n) / SR
    x = highpass(np.random.default_rng(4).normal(0, 1, n), 7000)
    return x * np.exp(-t * (10 if open_ else 70)) * vel * 0.25


def shaker(vel=1.0):
    n = int(0.08 * SR)
    t = np.arange(n) / SR
    x = bandpass(np.random.default_rng(5).normal(0, 1, n), 4000, 12000)
    e = np.minimum(t / 0.015, 1) * np.exp(-t * 40)
    return x * e * vel * 0.2


def tom(vel=1.0, f0=110):
    n = int(0.4 * SR)
    t = np.arange(n) / SR
    f = f0 + f0 * 0.6 * np.exp(-t * 20)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 8) * vel * 0.6


def clap(vel=1.0):
    n = int(0.2 * SR)
    t = np.arange(n) / SR
    noise = bandpass(np.random.default_rng(6).normal(0, 1, n), 900, 5000)
    e = np.zeros(n)
    for o in (0, 0.01, 0.02):
        i = int(o * SR)
        e[i:] += np.exp(-(t[: n - i]) * 60)
    e += np.exp(-t * 12) * 0.4
    return noise * e * vel * 0.4


# ---------- sequencing ----------

class Song:
    def __init__(self, bpm, bars, steps_per_bar=16, tail=0.0):
        self.bpm, self.bars, self.spb = bpm, bars, steps_per_bar
        self.step = 60.0 / bpm / (steps_per_bar / 4)
        self.length = int(bars * steps_per_bar * self.step * SR)
        self.tracks = []  # (stereo array, reverb send)
        self.tail = tail

    def new_track(self):
        return np.zeros(self.length + int(4 * SR))

    def place(self, buf, sound, step_index):
        i = int(round(step_index * self.step * SR))
        end = min(len(buf), i + len(sound))
        if i < len(buf):
            buf[i:end] += sound[: end - i]

    def melody(self, inst, pattern, octave_shift=0, vel=1.0, start_bar=0, **kw):
        """pattern: whitespace tokens, one per step. NOTE = new note, '-' = hold, '.' = rest."""
        buf = self.new_track()
        toks = pattern.split()
        i = 0
        while i < len(toks):
            tk = toks[i]
            if tk not in ('-', '.'):
                j = i + 1
                while j < len(toks) and toks[j] == '-':
                    j += 1
                v = vel
                if tk.endswith('!'):
                    tk, v = tk[:-1], vel * 1.25
                f = hz(midi(tk) + 12 * octave_shift)
                self.place(buf, inst(f, (j - i) * self.step * 0.95, v, **kw), start_bar * self.spb + i)
                i = j
            else:
                i += 1
        return buf

    def drums(self, mapping, start_bar=0, repeat=1, bar_len=None):
        """mapping: {char: sound_fn}; patterns dict char-> string of 'x','X','.'"""
        buf = self.new_track()
        for sound, pat in mapping:
            pat = pat.replace(' ', '')
            L = len(pat)
            for r in range(repeat):
                for k, ch in enumerate(pat):
                    if ch in 'xX':
                        self.place(buf, sound(1.0 if ch == 'X' else 0.6), start_bar * self.spb + r * L + k)
        return buf

    def add(self, mono, gain=1.0, pan=0.0, send=0.2):
        l = mono * gain * np.sqrt(0.5 * (1 - pan))
        r = mono * gain * np.sqrt(0.5 * (1 + pan))
        self.tracks.append((np.stack([l, r], 1), send))

    def render(self, path, loop=True, master=0.9):
        mix = sum(t for t, _ in self.tracks)
        wet_in = sum(t * s for t, s in self.tracks)
        mix = mix + reverb(wet_in)
        if loop:  # fold the tail (reverb + overhang) back into the start for a seamless loop
            body = mix[: self.length].copy()
            tail = mix[self.length:]
            body[: len(tail)] += tail[: len(body)]
            mix = body
        else:
            mix = mix[: self.length + int(self.tail * SR)]
        mix = np.tanh(mix / np.max(np.abs(mix)) * 1.3) * master
        write_wav(path, mix)
        return mix


def reverb(x):
    """Small Schroeder reverb on stereo input."""
    out = np.zeros_like(x)
    for ch in range(2):
        s = x[:, ch]
        acc = np.zeros_like(s)
        for d, g in ((1557, 0.80), (1617, 0.79), (1491, 0.78), (1422, 0.77)):
            d += ch * 23
            a = np.zeros(d + 1); a[0] = 1; a[d] = -g
            acc += lfilter([1], a, s)
        for d, g in ((225, 0.5), (556, 0.5)):
            b = np.zeros(d + 1); b[0] = -g; b[d] = 1
            a = np.zeros(d + 1); a[0] = 1; a[d] = -g
            acc = lfilter(b, a, acc)
        out[:, ch] = lowpass(acc, 5000) * 0.18
    return out


def write_wav(path, stereo):
    data = (np.clip(stereo, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(data.tobytes())


def encode(wav, out, fmt):
    args = {'mp3': ['-codec:a', 'libmp3lame', '-q:a', '2'], 'ogg': ['-codec:a', 'libvorbis', '-q:a', '5']}[fmt]
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', wav, *args, out], check=True)


def sub(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.005, 0.1, 0.9, 0.05)
    return np.tanh(osc('sine', f, len(e)) * 1.4) * e * vel * 0.45


def riser(dur, vel=1.0):
    n = int(dur * SR)
    t = np.linspace(0, 1, n)
    x = np.random.default_rng(9).normal(0, 1, n)
    x = highpass(x, 600) * t ** 2
    return x * vel * 0.15


def whip(vel=1.0):
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    x = highpass(np.random.default_rng(10).normal(0, 1, n), 3000) * np.exp(-t * 35)
    return x * vel * 0.5


def ride(vel=1.0):
    n = int(0.5 * SR)
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * f * t) for f in (3150, 4270, 5340, 6810))
    x = x / 4 + highpass(np.random.default_rng(11).normal(0, 1, n), 6000) * 0.4
    return x * np.exp(-t * 7) * vel * 0.12


def bars_to_tokens(bars):
    """bars: list of lists of (note_or_'.', steps). Returns token string."""
    toks = []
    for bar in bars:
        for note, steps in bar:
            toks += [note] + (['-'] if note != '.' else ['.']) * (steps - 1)
    return ' '.join(toks)


# ---------- more instruments for level themes ----------
NAMES12 = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']


def name_of(m):
    return f"{NAMES12[m % 12]}{m // 12 - 1}"


def inst_fm(f, dur, vel=1.0, ratio=1.0, index=1.5, decay=4.0, idecay=6.0, hold=False, gain=0.3):
    n = int(max(dur, 0.3) * SR) if not hold else int(dur * SR)
    n = max(n, int(0.05 * SR))
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * f * ratio * t) * index * np.exp(-t * idecay)
    amp = np.exp(-t * decay)
    if hold:
        amp = env_adsr(n, 0.01, 0.2, 0.6, 0.0)[:n]
    rel = np.ones(n)
    stop = int(dur * SR)
    if stop < n:
        rel[stop:] = np.linspace(1, 0, n - stop)
    a = np.minimum(t / 0.002, 1)
    return np.sin(2 * np.pi * f * t + mod) * amp * rel * a * vel * gain


def inst_marimba(f, dur, vel=1.0):
    return inst_fm(f, dur, vel, ratio=4.0, index=1.2, decay=7.0, idecay=20.0, gain=0.45)


def inst_steeldrum(f, dur, vel=1.0):
    return inst_fm(f, dur, vel, ratio=2.0, index=1.8, decay=3.5, idecay=5.0, gain=0.35)


def inst_rhodes(f, dur, vel=1.0):
    a = inst_fm(f, dur, vel, ratio=1.0, index=1.0, decay=1.8, idecay=4.0, gain=0.3)
    b = inst_fm(f, dur, vel, ratio=14.0, index=0.4, decay=12.0, idecay=30.0, gain=0.06)
    m = min(len(a), len(b)); return a[:m] + b[:m]


def inst_glass(f, dur, vel=1.0):
    return inst_fm(f, dur, vel, ratio=5.04, index=1.4, decay=2.2, idecay=3.0, gain=0.22)


def inst_metal(f, dur, vel=1.0):
    return inst_fm(f, dur, vel, ratio=1.414, index=6.0, decay=6.0, idecay=4.0, gain=0.3)


def inst_theremin(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.12, 0.1, 0.9, 0.2)
    return osc('sine', f, len(e), vib=0.025, vib_rate=6.5) * e * vel * 0.32


def inst_erhu(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.07, 0.1, 0.85, 0.1)
    x = osc('saw', f, len(e), vib=0.012, vib_rate=6.0)
    return bandpass(x, 300, 3500) * e * vel * 0.3


def inst_flute(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.05, 0.1, 0.8, 0.1)
    x = osc('tri', f, len(e), vib=0.007, vib_rate=5.0)
    breath = bandpass(np.random.default_rng(7).normal(0, 1, len(e)), f, f * 3) * 0.12
    return (lowpass(x, 3000) + breath) * e * vel * 0.32


def inst_brass(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.025, 0.15, 0.7, 0.08)
    x = osc('saw', f * 0.997, len(e)) + osc('saw', f * 1.003, len(e))
    fe = 1 - np.exp(-np.arange(len(e)) / (0.04 * SR))
    return (lowpass(x, 900) * (1 - fe) * 0.6 + lowpass(x, 2600) * fe) * e * vel * 0.22


def inst_chip(f, dur, vel=1.0):
    x = inst_pulse(f, dur, vel, duty=0.125, vib=0.0)
    return np.round(x * 12) / 12


def inst_supersaw(f, dur, vel=1.0):
    n = int(dur * SR)
    e = env_adsr(n, 0.01, 0.15, 0.75, 0.1)
    x = sum(osc('saw', f * d, len(e), phase=p) for d, p in ((0.99, 0.1), (0.996, 0.7), (1.0, 0.3), (1.004, 0.9), (1.01, 0.5)))
    return lowpass(x, 4500) * e * vel * 0.1


def gong(vel=1.0):
    n = int(2.5 * SR)
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * f * t + 2 * np.sin(2 * np.pi * f * 1.37 * t) * np.exp(-t * 1.5)) for f in (98, 151, 233))
    return x / 3 * np.exp(-t * 1.4) * np.minimum(t / 0.02, 1) * vel * 0.5


def bubble(vel=1.0):
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    f = 400 + 1600 * (t / t[-1]) ** 2
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 25) * vel * 0.3


def clank(vel=1.0):
    return inst_metal(hz(midi('F4')), 0.6, vel)


def coin(vel=1.0):
    a = inst_fm(hz(midi('B6')), 0.08, vel, ratio=2.0, index=0.5, decay=10, gain=0.25, hold=True)
    b = inst_fm(hz(midi('E7')), 0.35, vel, ratio=2.0, index=0.5, decay=8, gain=0.25)
    out = np.zeros(len(a) + len(b)); out[:len(a)] += a; out[len(a):] += b
    return out


def chime(vel=1.0):
    return inst_glass(hz(midi('E7')), 1.0, vel * 0.7)
