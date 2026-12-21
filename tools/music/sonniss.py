"""Recorded sounds from the free Sonniss #GameAudioGDC 2026 bundle (quality plan steps 11 and 12).

What it makes (into assets/audio/sonniss/, which git ignores):
  amb_<map>.ogg          a recorded ambience bed per map, a seamless 60 s loop, levelled
                         to the synthesised beds (Audio plays it instead of the synth one)
  impact_<surface>_<n>.wav  2-4 takes per bullet-hit surface: a recorded hit (metal, wood,
                         stone, flesh, snow; glass keeps
                         our own: the bundle has no glass hit) under our own bullet crack, all levelled
                         to the same loudness, so no surface is quieter than another
The licence lets us put these sounds in the game but NOT hand the files out, and the repo is
public. So only an encrypted copy, tools/music/sonniss.pack, is in git; the build unlocks it
with the SONNISS_KEY secret (GitHub: Settings > Secrets and variables > Actions). Without the
key the game simply keeps its synthesised sounds.

    python3 tools/music/sonniss.py build SRC     # SRC = folder with the bundle's WAVs (any depth)
    SONNISS_KEY=... python3 tools/music/sonniss.py pack      # assets/audio/sonniss -> sonniss.pack
    SONNISS_KEY=... python3 tools/music/sonniss.py unpack    # sonniss.pack -> assets/audio/sonniss

Needs ffmpeg, openssl and numpy. Licence: https://sonniss.com/gdc-bundle-license/
"""
import io, os, subprocess, sys, tarfile
try:
    import numpy as np   # only "build" needs it; "unpack" runs on a bare build machine
except ImportError:
    np = None

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sonniss")
PACK = os.path.join(ROOT, "tools", "music", "sonniss.pack")
SFX = os.path.join(ROOT, "assets", "audio", "sfx")
SR = 44100

# map id: (part of the bundle's file name, seconds to skip, extra ffmpeg filter)
AMBIENCE = {
    "desert": ("WINDInt_Loop Weather Wind Whipping Constricted Flow", 0, "highpass=f=60"),
    "beach": ("WATRWave_Medium Waves at Pebble Beach", 20, ""),
    "antarctica": ("WINDTonl_Wind Strong Gusts Hurricane Vents Rattle", 10, ""),
    "casino": ("CRWDWalla_Pub Walla Atmos, Restaurant", 15, "lowpass=f=6000"),
    "data_centre": ("MACHAppl_Deep Fridge Hum", 10, ""),
    "haunted_house": ("RAINInt_Heavy Rain on Window", 2, ""),
    "mine": ("AMBRoom_Factory Loop Heavy Machinery Tonal Roomtone Dark Wind Vent", 0, ""),
    "office": ("AMBTown_City Courtyard Calm Street Distant Traffic", 20, "lowpass=f=2500"),  # through the windows
    "rainforest": ("AMBTrop_Loop Ambience Jungle Night Humid Birds", 0, ""),
    "space": ("Roomtone Space Ship Interior Muted", 5, ""),
    "steel_mill": ("AMBInd_Factory Hall Busy Alarm Machines Voices", 5, ""),
    "underwater": ("Dark Industrial Ambience", 0, "lowpass=f=1400"),  # heard through the hull
    "wet_market": ("AMBUrbn_City Nightlife Ext Street In Reutersplatz", 15, ""),
}
AMB_LEN = 60.0
AMB_FOLD = 3.0
AMB_LUFS = -17.0      # where the synthesised beds sit (-13 to -18)

# surface: list of (part of file name, how many hits to take from it)
IMPACTS = {
    "metal": [("METLImpt_Metal Old File Impact Tap", 2), ("DSGNImpt_Metal Hit Thud Thump Low Ring", 2),
              ("GOREMisc_Concrete_MetalPipe", 1)],
    "stone": [("OBJLug_CaseDown_Concrete", 2), ("GOREMisc_Concrete_MetalPipe", 1), ("ice, block of ice crushed", 1)],
    "wood": [("GAMEBoard_Event Board Reset Organic Multiple Pieces Wood", 2), ("WOODImpt_Hit Blood Spill Splat Wood", 2)],
    "flesh": [("GORESplt_Gore Designed Transient Heavy Impact Smash", 2), ("FGHTImpt_Combat Punch Impact Light Hit", 2)],
    "snow": [("ice, surface cracking, fissure", 2), ("ice, block of ice crushed", 2)],
}
IMP_LEN = 0.45
IMP_RMS = -14.0       # loudest 50 ms of every take, dBFS (the synthesised ones ranged -12 to -22)
MAX_TAKES = 4


def find(src, part):
    hits = []
    for d, _, files in os.walk(src):
        for f in files:
            if part.lower() in f.lower() and f.lower().endswith(".wav"):
                hits.append(os.path.join(d, f))
    if not hits:
        print("  missing (skipped):", part)
        return None
    return sorted(hits)[0]


def decode(path, ch, start=0.0, dur=None, af=""):
    cmd = ["ffmpeg", "-v", "error", "-ss", str(start)]
    if dur:
        cmd += ["-t", str(dur)]
    cmd += ["-i", path, "-ac", str(ch), "-ar", str(SR)]
    if af:
        cmd += ["-af", af]
    cmd += ["-f", "f32le", "-"]
    x = np.frombuffer(subprocess.run(cmd, capture_output=True, check=True).stdout, dtype=np.float32)
    return x.reshape(-1, ch).copy()


def write(path, x, ch, fmt):
    args = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-"]
    args += (["-c:a", "libvorbis", "-q:a", "5"] if fmt == "ogg" else ["-c:a", "pcm_s16le"])
    subprocess.run(args + [path], input=np.ascontiguousarray(x, dtype=np.float32).tobytes(), check=True)


def lufs(x):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]),
                        "-i", "-", "-af", "ebur128", "-f", "null", "-"], input=x.astype(np.float32).tobytes(),
                       capture_output=True)
    for line in p.stderr.decode().splitlines()[::-1]:
        if line.strip().startswith("I:"):
            return float(line.split()[1])
    return -70.0


def ambience(src, m):
    part, skip, af = AMBIENCE[m]
    path = find(src, part)
    if path is None:
        return
    x = decode(path, 2, skip, AMB_LEN + AMB_FOLD + 1, af)
    total = int((AMB_LEN + AMB_FOLD) * SR)
    if len(x) < total:  # short loop file: repeat it
        x = np.tile(x, (int(np.ceil(total / len(x))), 1))
    x = x[:total]
    # seamless: fade the extra tail over the start
    n, f = int(AMB_LEN * SR), int(AMB_FOLD * SR)
    ramp = np.linspace(0, 1, f)[:, None]
    loop = x[:n].copy()
    loop[:f] = x[:f] * ramp + x[n:n + f] * (1 - ramp)
    for _ in range(3):   # level, softly rounding off any loud bang (a car horn, a shout) above 0.7
        loop *= 10 ** ((AMB_LUFS - lufs(loop)) / 20)
        hot = np.abs(loop) > 0.7
        loop[hot] = np.sign(loop[hot]) * (0.7 + 0.25 * np.tanh((np.abs(loop[hot]) - 0.7) / 0.25))
    write(os.path.join(OUT, "amb_%s.ogg" % m), loop, 2, "ogg")


def onsets(x, count):
    """Start points of the loudest separate hits in a mono clip."""
    w = 441
    env = np.sqrt(np.convolve(x ** 2, np.ones(w) / w, "same"))
    picks = []
    order = np.argsort(env)[::-1]
    for i in order:
        if len(picks) >= count or env[i] < env[order[0]] * 0.25:
            break
        if all(abs(i - p) > int(0.3 * SR) for p in picks):
            picks.append(int(i))
    # step back from the peak to the start of the hit
    out = []
    for p in sorted(picks):
        s = p
        while s > 0 and env[s] > env[p] * 0.1 and p - s < int(0.05 * SR):
            s -= 1
        out.append(s)
    return out


def rms50(x):
    w = int(0.05 * SR)
    c = np.cumsum(np.concatenate([[0.0], x.astype(np.float64) ** 2]))
    return 20 * np.log10(np.sqrt(((c[w:] - c[:-w]) / w).max()) + 1e-9) if len(x) > w else -99


def impacts(src, surface):
    takes = []
    for part, count in IMPACTS[surface]:
        path = find(src, part)
        if path is None:
            continue
        x = decode(path, 1)[:, 0]
        for s in onsets(x, count):
            t = x[s:s + int(IMP_LEN * SR)].copy()
            fade = int(0.12 * SR)
            t[-fade:] *= np.linspace(1, 0, fade) ** 2
            t[:32] *= np.linspace(0, 1, 32)
            takes.append(t)
    # our bullet crack on top, so a hit still reads as a bullet (the recordings are props and tools)
    crack_name = {"snow": "impact_sand", "flesh": "impact_flesh"}.get(surface, "impact_" + surface)
    crack = decode(os.path.join(SFX, crack_name + ".wav"), 1)[:, 0]
    for i, t in enumerate(takes[:MAX_TAKES]):
        mix = t.copy()
        c = crack[:len(mix)] * (0.35 if surface == "flesh" else 0.5)
        mix[:len(c)] += c
        mix *= 10 ** ((IMP_RMS - rms50(mix)) / 20)
        peak = np.abs(mix).max()
        if peak > 0.89:
            mix *= 0.89 / peak
        write(os.path.join(OUT, "impact_%s_%d.wav" % (surface, i)), mix[:, None], 1, "wav")


def key():
    k = os.environ.get("SONNISS_KEY", "")
    if not k:
        raise SystemExit("SONNISS_KEY is not set")
    return k


def pack():
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as tar:
        for f in sorted(os.listdir(OUT)):
            if f.endswith((".ogg", ".wav")):
                tar.add(os.path.join(OUT, f), arcname=f)
    subprocess.run(["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-salt", "-pass", "env:SONNISS_KEY",
                    "-out", PACK], input=buf.getvalue(), check=True, env=dict(os.environ, SONNISS_KEY=key()))
    print("packed", PACK, os.path.getsize(PACK) // 1024, "KB")


def unpack():
    if not os.path.exists(PACK):
        print("no sonniss.pack: keeping the synthesised sounds")
        return
    if not os.environ.get("SONNISS_KEY"):
        print("SONNISS_KEY not set: keeping the synthesised sounds")
        return
    r = subprocess.run(["openssl", "enc", "-d", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-pass", "env:SONNISS_KEY",
                        "-in", PACK], capture_output=True)
    if r.returncode != 0:
        print("SONNISS_KEY does not unlock sonniss.pack (wrong key?): keeping the synthesised sounds")
        return
    data = r.stdout
    os.makedirs(OUT, exist_ok=True)
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        for m in tar.getmembers():
            if m.isfile() and "/" not in m.name and m.name.endswith((".ogg", ".wav")):
                with open(os.path.join(OUT, m.name), "wb") as f:
                    f.write(tar.extractfile(m).read())
    print("unpacked", len(os.listdir(OUT)), "files into", OUT)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "build":
        os.makedirs(OUT, exist_ok=True)
        src = sys.argv[2]
        for m in AMBIENCE:
            ambience(src, m)
            print("ambience", m)
        for s in IMPACTS:
            impacts(src, s)
            print("impacts", s)
    elif cmd == "pack":
        pack()
    elif cmd == "unpack":
        unpack()
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
