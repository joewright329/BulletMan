"""Map immersion sounds (audit 3 free fixes, 2026-12-21). Original, made from scratch in numpy.

Two kinds, both mono 22 kHz OGG:
  assets/audio/events/<name>_<n>.ogg   one-off sounds that scripts/art/sound_life.gd plays at
                                       random times and places around you (3 takes of each)
  assets/audio/spots/<name>.ogg        short seamless loops placed on water and machines

    python3 tools/music/immersion_sfx.py assets/audio
"""
import os
import subprocess
import sys
import wave
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ambience as A          # noqa: E402  (bird, gull, creak, thunder ... at 44.1 kHz)
from synth import lowpass, highpass, bandpass, inst_metal, inst_fm, hz, midi, coin  # noqa: E402

SR = A.SR


def tt(sec):
    return np.arange(int(sec * SR)) / SR


def norm(x, peak=0.7):
    return x / (np.abs(x).max() + 1e-9) * peak


def fade(x, a=0.005, b=0.05):
    n = len(x)
    e = np.ones(n)
    ia, ib = int(a * SR), int(b * SR)
    if ia:
        e[:ia] = np.linspace(0, 1, ia)
    if ib:
        e[-ib:] *= np.linspace(1, 0, ib)
    return x * e


# ------------------------------------------------------------------ one-off events
def wind_gust(r):
    d = r.uniform(2.5, 4.0)
    x = bandpass(r.normal(0, 1, int(d * SR)), 250, 1500) * np.sin(np.pi * tt(d) / d) ** 1.5
    w = bandpass(r.normal(0, 1, int(d * SR)), 1500, 4000) * np.sin(np.pi * tt(d) / d) ** 3 * 0.3
    return (x + w) * 0.5


def metal_groan(r):
    """Hull or tank flexing under pressure: a slow, low, rough glide."""
    d = r.uniform(1.8, 3.2)
    t = tt(d)
    f = r.uniform(45, 80) * (1 + 0.35 * np.sin(np.pi * t / d) + 0.05 * np.sin(2 * np.pi * 7 * t))
    ph = np.cumsum(f) / SR
    x = sum(np.sin(2 * np.pi * ph * k) / k for k in range(1, 7))
    x *= 1 + 0.4 * np.sign(np.sin(2 * np.pi * r.uniform(15, 30) * t))
    return lowpass(x, 1200) * np.sin(np.pi * t / d) ** 2 * 0.35


def sonar(r):
    d = 2.5
    t = tt(d)
    f = r.choice([1100.0, 1300.0, 1500.0])
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * 2.2) * np.minimum(t / 0.01, 1)
    echo = np.zeros_like(x)
    k = int(0.45 * SR)
    echo[k:] = x[:-k] * 0.35
    return (x + echo) * 0.3


def radio(r):
    """Radio chatter: a burst of static with a squelch beep, voice-like formant wobble."""
    d = r.uniform(1.2, 2.2)
    t = tt(d)
    static = bandpass(r.normal(0, 1, len(t)), 600, 3200)
    syll = (np.sin(2 * np.pi * r.uniform(3, 5) * t) > -0.2) * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * t))
    voice = bandpass(r.normal(0, 1, len(t)), 500, 1400) * syll
    beep = np.sin(2 * np.pi * 1800 * t) * (t > d - 0.12)
    return fade(static * 0.25 + voice * 0.6 + beep * 0.25, 0.01, 0.02) * 0.35


def airlock(r):
    d = 2.2
    t = tt(d)
    thump = lowpass(r.normal(0, 1, len(t)), 120) * np.exp(-t * 18) * 3
    hiss = highpass(r.normal(0, 1, len(t)), 2500) * np.exp(-((t - 0.9) / 0.6) ** 2)
    return (thump + hiss * 0.5) * 0.4


def ice_crack(r):
    d = r.uniform(0.8, 1.4)
    t = tt(d)
    clicks = (r.random(len(t)) < 0.002 * np.exp(-t * 3)) * r.uniform(-1, 1, len(t))
    crack = np.convolve(clicks, np.exp(-np.arange(400) / 60.0), mode="same")
    boom = lowpass(r.normal(0, 1, len(t)), 150) * np.exp(-t * 4) * 0.6
    ring = np.sin(2 * np.pi * r.uniform(2000, 3500) * t) * np.exp(-t * 9) * 0.15
    return norm(crack * 3 + boom + ring, 0.55)


def rockfall(r):
    d = r.uniform(1.5, 2.5)
    out = np.zeros(int(d * SR))
    for _ in range(int(r.integers(8, 20))):
        at = int(r.uniform(0, d * 0.8) * SR)
        k = int(r.uniform(0.04, 0.15) * SR)
        g = bandpass(r.normal(0, 1, k), r.uniform(150, 400), r.uniform(800, 2500)) * np.exp(-np.arange(k) / (0.025 * SR))
        out[at:at + k] += g[: len(out) - at] * r.uniform(0.3, 1.0)
    rumble = lowpass(r.normal(0, 1, len(out)), 100) * np.sin(np.pi * tt(d) / d) * 0.5
    return norm(out + rumble, 0.5)


def owl(r):
    out = []
    for k, d in enumerate([0.35, 0.12, 0.5]):
        t = tt(d)
        f = 380 * (1 - 0.08 * t / d) * (0.96 if k == 2 else 1.0)
        x = np.sin(2 * np.pi * np.cumsum(np.full(len(t), f)) / SR) * np.sin(np.pi * t / d) ** 1.5
        out += [x, np.zeros(int(0.12 * SR))]
    return lowpass(np.concatenate(out), 1500) * 0.25


def wolf(r):
    d = r.uniform(2.5, 3.5)
    t = tt(d)
    f = (r.uniform(380, 450) + 180 * np.sin(np.pi * np.minimum(t / (d * 0.4), 1) / 2)
         - 120 * np.maximum(t - d * 0.7, 0) / (d * 0.3)) * (1 + 0.01 * np.sin(2 * np.pi * 5.5 * t))
    ph = np.cumsum(f) / SR
    x = np.sin(2 * np.pi * ph) + 0.3 * np.sin(4 * np.pi * ph) + 0.1 * np.sin(6 * np.pi * ph)
    return lowpass(x, 2500) * np.sin(np.pi * t / d) ** 0.8 * 0.18


def siren(r):
    d = 3.5
    t = tt(d)
    f = 700 + 250 * np.sign(np.sin(2 * np.pi * 0.9 * t))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.3 * np.sin(4 * np.pi * np.cumsum(f) / SR)
    return bandpass(x, 400, 2500) * np.sin(np.pi * t / d) * 0.1


def car_horn(r):
    d = r.uniform(0.3, 0.7)
    t = tt(d)
    x = np.sign(np.sin(2 * np.pi * 400 * t)) + np.sign(np.sin(2 * np.pi * 500 * t))
    return fade(bandpass(x, 300, 2500), 0.01, 0.05) * 0.08


def ding(r):
    d = 1.6
    t = tt(d)
    f = r.choice([880.0, 1046.5, 1318.5])
    return (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 6)) * np.exp(-t * 2.5) * np.minimum(t / 0.003, 1) * 0.2


def frog(r):
    out = []
    for _ in range(int(r.integers(2, 5))):
        d = r.uniform(0.12, 0.2)
        t = tt(d)
        x = np.sin(2 * np.pi * r.uniform(180, 260) * t) * (np.sin(2 * np.pi * 45 * t) > 0) * np.sin(np.pi * t / d)
        out += [x, np.zeros(int(r.uniform(0.08, 0.2) * SR))]
    return bandpass(np.concatenate(out), 120, 1500) * 0.35


def wave_crash(r):
    d = r.uniform(2.5, 3.5)
    t = tt(d)
    env = np.minimum(t / 0.25, 1) * np.exp(-np.maximum(t - 0.25, 0) * 1.3)
    return lowpass(r.normal(0, 1, len(t)), 2500) * env * 0.4


def boat_horn(r):
    d = r.uniform(1.8, 2.6)
    t = tt(d)
    f = r.uniform(95, 120)
    x = sum(np.sin(2 * np.pi * f * k * t) / k for k in range(1, 12))
    return lowpass(x, 900) * np.minimum(t / 0.15, 1) * np.minimum((d - t) / 0.4, 1) * 0.2


def chips(r):
    d = 1.0
    out = np.zeros(int(d * SR))
    for _ in range(int(r.integers(6, 14))):
        at = int(r.uniform(0, 0.6) * SR)
        k = int(0.03 * SR)
        c = np.sin(2 * np.pi * r.uniform(2500, 4000) * np.arange(k) / SR) * np.exp(-np.arange(k) / (0.004 * SR))
        out[at:at + k] += c * r.uniform(0.3, 1.0)
    return out * 0.25


def bell(r):
    return inst_fm(r.uniform(1200, 1800), 1.5, 1.0, ratio=3.5, index=2.0, decay=3.0, gain=0.25)


def hammer(r):
    out = []
    for _ in range(int(r.integers(2, 5))):
        out += [inst_metal(r.uniform(300, 700), 0.35, 0.9), np.zeros(int(r.uniform(0.25, 0.5) * SR))]
    return np.concatenate(out) * 0.6


def wood_snap(r):
    d = 0.6
    t = tt(d)
    x = bandpass(r.normal(0, 1, len(t)), 400, 3000) * np.exp(-t * 25) + lowpass(r.normal(0, 1, len(t)), 200) * np.exp(-t * 8) * 0.4
    return x * 0.5


def servo(r):
    d = r.uniform(0.8, 1.5)
    t = tt(d)
    f = np.linspace(r.uniform(300, 500), r.uniform(600, 900), len(t))
    x = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.3 + bandpass(r.normal(0, 1, len(t)), 800, 3000) * 0.3
    return bandpass(x, 200, 3000) * np.sin(np.pi * t / d) ** 0.5 * 0.2


def pigeons(r):
    d = 1.2
    t = tt(d)
    x = bandpass(r.normal(0, 1, len(t)), 200, 1200) * (np.sin(2 * np.pi * 9 * t) > 0) * np.exp(-t * 2)
    return x * 0.4


def shutter(r):
    d = 1.4
    t = tt(d)
    x = bandpass(r.normal(0, 1, len(t)), 300, 2000) * (0.5 + 0.5 * (np.sin(2 * np.pi * 18 * t) > 0)) * np.sin(np.pi * t / d)
    end = inst_metal(220, 0.5, 0.8)
    x[-len(end):] += end * 0.8
    return x * 0.3


def slot_win(r):
    notes = ['C6', 'E6', 'G6', 'C7', 'G6', 'C7', 'E7']
    out = [inst_fm(hz(midi(n)), 0.1, 1.0, ratio=2.0, index=0.5, decay=12, gain=0.15, hold=True) for n in notes]
    return np.concatenate(out + [coin(0.6) for _ in range(3)])


def mosquito(r):
    d = r.uniform(1.0, 2.0)
    t = tt(d)
    f = 550 * (1 + 0.05 * np.sin(2 * np.pi * 3 * t))
    x = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR))
    return bandpass(x, 400, 3000) * np.sin(np.pi * t / d) ** 2 * 0.05


def flyby(r):
    """A distant jet or shuttle passing far overhead."""
    d = 5.0
    t = tt(d)
    x = lowpass(r.normal(0, 1, len(t)), 700) + 0.3 * bandpass(r.normal(0, 1, len(t)), 1500, 4000)
    return x * np.exp(-((t - 2.5) / 1.2) ** 2) * 0.3


EVENTS = {
    "bird": A.bird, "gull": A.gull, "drip": A.drip, "creak": A.creak, "thunder": A.thunder,
    "beep": A.beep, "clank": A.clank_ev, "hiss": A.hiss, "bubbles": A.bubble_ev, "whale": A.whale,
    "phone": A.phone, "printer": A.printer, "crowd": A.crowd_burst, "cart": A.cart,
    "wind_gust": wind_gust, "metal_groan": metal_groan, "sonar": sonar, "radio": radio,
    "airlock": airlock, "ice_crack": ice_crack, "rockfall": rockfall, "owl": owl, "wolf": wolf,
    "siren": siren, "car_horn": car_horn, "ding": ding, "frog": frog, "wave_crash": wave_crash,
    "boat_horn": boat_horn, "chips": chips, "bell": bell, "hammer": hammer, "wood_snap": wood_snap,
    "servo": servo, "pigeons": pigeons, "shutter": shutter, "slot_win": slot_win,
    "mosquito": mosquito, "flyby": flyby,
}


# ------------------------------------------------------------------ seamless loops
rng = np.random.default_rng(2112)


def shaped_noise(sec, lo, hi, tilt=0.0):
    n = int(SR * sec)
    spec = rng.normal(size=n // 2 + 1) + 1j * rng.normal(size=n // 2 + 1)
    f = np.fft.rfftfreq(n, 1 / SR)
    band = 1.0 / (1.0 + ((f - (lo + hi) / 2) / max((hi - lo) / 2, 1)) ** 4)
    band *= (np.maximum(f, 20) / 1000.0) ** tilt
    x = np.fft.irfft(spec * band, n)
    return x / (np.abs(x).max() + 1e-9)


def lp(sec, cycles):
    """0..1 envelope with a whole number of cycles over the loop (so it loops)."""
    t = np.arange(int(SR * sec)) / (SR * sec)
    return 0.5 + 0.5 * np.sin(2 * np.pi * cycles * t)


def tone(sec, f):
    """Sine whose frequency is rounded so a whole number of cycles fits the loop."""
    f = round(f * sec) / sec
    return np.sin(2 * np.pi * f * np.arange(int(SR * sec)) / SR)


def water_lap(sec=6.0):
    """Small waves lapping a shore or a pool edge."""
    x = shaped_noise(sec, 200, 1800) * (0.25 + 0.75 * lp(sec, 2) ** 3)
    x += shaped_noise(sec, 2000, 6000) * 0.25 * lp(sec, 2) ** 6
    return norm(x, 0.5)


def water_flow(sec=5.0):
    """A stream or channel: steady bubbling rush."""
    x = shaped_noise(sec, 300, 3000, -0.2) * (0.8 + 0.2 * lp(sec, 5))
    n = len(x)
    pl = np.zeros(n)
    for _ in range(int(sec * 14)):
        at = rng.integers(0, n - 800)
        k = np.arange(600)
        f0 = rng.uniform(500, 1200)
        pl[at:at + 600] += np.sin(2 * np.pi * (f0 + 1500 * k / SR) * k / SR) * np.exp(-k / 90.0)
    return norm(x + pl * 0.3, 0.5)


def generator(sec=4.0):
    """Diesel generator: a 25 Hz thud train with an exhaust rasp."""
    x = sum(tone(sec, 25 * k) / k for k in range(1, 10))
    x *= 0.6 + 0.4 * (tone(sec, 12.5) > 0)
    return norm(lowpass(x, 600) + shaped_noise(sec, 600, 2000) * 0.15, 0.55)


def server(sec=4.0):
    """Server racks: fan rush and a thin drive whine."""
    x = shaped_noise(sec, 800, 5000) * 0.6 + tone(sec, 3600) * 0.05 + tone(sec, 120) * 0.1
    return norm(x * (0.9 + 0.1 * lp(sec, 3)), 0.45)


def chiller(sec=4.0):
    """Big cooling unit: compressor hum and blower air."""
    x = tone(sec, 50) * 0.5 + tone(sec, 100) * 0.3 + tone(sec, 150) * 0.15 + shaped_noise(sec, 200, 1200) * 0.4
    return norm(x * (0.85 + 0.15 * lp(sec, 1)), 0.55)


def reactor(sec=6.0):
    """Sci-fi power core: a deep drone with a slow beat and a shimmer."""
    x = tone(sec, 55) + 0.7 * tone(sec, 55.5) + 0.3 * tone(sec, 110) + 0.1 * shaped_noise(sec, 2000, 6000)
    return norm(x * (0.7 + 0.3 * lp(sec, 3)), 0.5)


def pump(sec=4.0):
    """Water pump: a thump every 1.33 s over a churning hum."""
    n = int(SR * sec)
    x = shaped_noise(sec, 80, 500) * 0.4 + tone(sec, 60) * 0.2
    for k in range(3):
        at = int(k * n / 3)
        d = np.arange(int(0.3 * SR))
        x[at:at + d.size] += np.sin(2 * np.pi * 45 * d / SR) * np.exp(-d / (0.06 * SR)) * 1.2
    return norm(x, 0.55)


def radio_loop(sec=6.0):
    """A radio left on: static that swells, with faint chatter."""
    syll = (lp(sec, 9) > 0.35) * lp(sec, 30)
    x = shaped_noise(sec, 600, 3500) * (0.3 + 0.3 * lp(sec, 2)) + shaped_noise(sec, 500, 1400) * syll * 0.6
    return norm(x, 0.35)


def furnace(sec=5.0):
    """Furnace roar: low rumbling rush with crackle."""
    x = shaped_noise(sec, 40, 400, -0.5) * (0.8 + 0.2 * lp(sec, 2)) + shaped_noise(sec, 1500, 5000) * 0.1
    n = len(x)
    pops = (rng.random(n) < 0.002) * rng.uniform(-1, 1, n)
    x += np.convolve(pops, np.exp(-np.arange(150) / 20.0), mode="same") * 1.5
    return norm(x, 0.6)


def winch(sec=4.0):
    """Winch or conveyor: a ratchet tick over a motor whine."""
    n = int(SR * sec)
    x = tone(sec, 180) * 0.2 + tone(sec, 360) * 0.1 + shaped_noise(sec, 300, 1200) * 0.2
    for k in range(16):
        at = int(k * n / 16)
        d = np.arange(int(0.03 * SR))
        x[at:at + d.size] += bandpass(rng.normal(0, 1, d.size), 1500, 4000) * np.exp(-d / (0.005 * SR))
    return norm(x, 0.45)


def console(sec=6.0):
    """Control console: soft data chirps and a hum."""
    n = int(SR * sec)
    x = tone(sec, 120) * 0.08
    for at in [0.3, 0.45, 1.6, 2.9, 3.05, 3.2, 4.4, 5.3]:
        d = np.arange(int(0.07 * SR))
        f0 = rng.choice([1320.0, 1760.0, 2093.0, 2637.0])
        s = int(at * SR)
        x[s:s + d.size] += np.sin(2 * np.pi * f0 * d / SR) * np.minimum(d / 60.0, 1) * 0.25
    return norm(x, 0.35)


def bubbles(sec=5.0):
    """Air bubbling up through water."""
    n = int(SR * sec)
    x = shaped_noise(sec, 100, 600) * 0.2
    for _ in range(int(sec * 10)):
        at = rng.integers(0, n - 1500)
        d = np.arange(int(rng.uniform(0.02, 0.06) * SR))
        f0 = rng.uniform(300, 700)
        x[at:at + d.size] += np.sin(2 * np.pi * (f0 + 8000 * d / SR) * d / SR) * np.exp(-d / (0.01 * SR))
    return norm(x, 0.45)


def anemometer(sec=4.0):
    """Weather station cups spinning: a soft whoosh pulse and a bearing squeak."""
    x = shaped_noise(sec, 400, 2000) * (0.4 + 0.6 * lp(sec, 8) ** 2) + tone(sec, 2400) * 0.03 * lp(sec, 8)
    return norm(x, 0.35)


def neon(sec=4.0):
    """Neon tube buzz."""
    x = sum(tone(sec, 120 * k) / k ** 1.1 for k in range(1, 12))
    return norm(x * (0.9 + 0.1 * lp(sec, 4)), 0.3)


LOOPS = {"water_lap": water_lap, "water_flow": water_flow, "generator": generator, "server": server,
         "chiller": chiller, "reactor": reactor, "pump": pump, "radio": radio_loop, "furnace": furnace,
         "winch": winch, "console": console, "bubbles": bubbles, "anemometer": anemometer, "neon": neon}


def write(path, x, q=2):
    tmp = path + ".wav"
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-ar", "22050", "-ac", "1",
                    "-c:a", "libvorbis", "-q:a", str(q), path], check=True)
    os.remove(tmp)


if __name__ == "__main__":
    root = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
    os.makedirs(f"{root}/events", exist_ok=True)
    os.makedirs(f"{root}/spots", exist_ok=True)
    for name, fn in EVENTS.items():
        for k in range(3):
            r = np.random.default_rng(zlib.crc32(name.encode()) * 7 + k)
            x = np.asarray(fn(r), dtype=float)
            write(f"{root}/events/{name}_{k}.ogg", fade(norm(x, 0.8), 0.002, 0.03))
        print("event", name, flush=True)
    for name, fn in LOOPS.items():
        write(f"{root}/spots/{name}.ogg", fn(), q=3)
        print("loop", name, flush=True)
