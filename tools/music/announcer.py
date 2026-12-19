"""BulletMan announcer: a punchy female arena voice. Original wording.
Speech comes from Kokoro (Apache 2.0, free to use in games), then gets compressed,
brightened and given a stadium echo.

Needs: pip install kokoro-onnx soundfile; ffmpeg; the two model files from
https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0
(kokoro-v1.0.onnx, voices-v1.0.bin) in the folder named by KOKORO_DIR (default /tmp/kok).
python3 tools/music/announcer.py assets/audio/announcer [voice] [line ...]"""
import os, subprocess, sys, tempfile
import soundfile as sf

KOKORO_DIR = os.environ.get('KOKORO_DIR', '/tmp/kok')
VOICE = 'af_bella'  # Joe's pick, Dec 2026
_k = None

# file name -> what the announcer says
LINES = {
    # multi-kills and sprees (Net medal names)
    'double_kill': 'Double kill!', 'triple_kill': 'Triple kill!', 'quad_kill': 'Quad kill!',
    'mega_kill': 'Mega kill!', 'ultra_kill': 'Ultra kill!',
    'on_fire': 'On fire!', 'unstoppable': 'Unstoppable!', 'untouchable': 'Untouchable!', 'bulletman': 'Bullet. Man!',
    # other medals
    'headshot': 'Headshot!', 'sniper_headshot': 'Sniper headshot!', 'bonk': 'Bonk!', 'backstab': 'Backstab!',
    'chop_chop': 'Chop chop!', 'smackdown': 'Smackdown!', 'bullseye': 'Bullseye!', 'frag': 'Frag out!',
    'stuck': 'Stuck!', 'mined': 'Mined!', 'rocket_science': 'Rocket science!', 'sheriffs_justice': "Sheriff's justice!",
    'toasted': 'Toasted!', 'pinned': 'Pinned!', 'mowed_down': 'Mowed down!', 'zapped': 'Zapped!', 'boing': 'Boing!',
    'reeled_in': 'Reeled in!', 'long_shot': 'Long shot!', 'shish_kebab': 'Shish kebab!', 'two_for_one': 'Two for one!',
    'hot_potato': 'Hot potato!', 'from_the_grave': 'From the grave!', 'close_call': 'Close call!',
    'revenge': 'Revenge!', 'spree_stopper': 'Spree stopper!',
    # match flow
    'free_for_all': 'Free for all!', 'team_deathmatch': 'Team deathmatch!', 'capture_the_flag': 'Capture the flag!',
    'king_of_the_hill': 'King of the hill!', 'team_king_of_the_hill': 'Team king of the hill!',
    'oddball': 'Oddball!', 'team_oddball': 'Team oddball!',
    'three': 'Three!', 'two': 'Two!', 'one': 'One!', 'go': 'Lock and load!',
    'one_minute': 'One minute left!', 'thirty_seconds': 'Thirty seconds!',
    'game_over': 'Game over!', 'victory': 'Victory!', 'defeat': 'Defeat!', 'draw': "It's a draw!",
    # capture the flag
    'flag_ours_taken': 'Our flag is gone!', 'flag_theirs_taken': 'We have their flag!',
    'flag_dropped': 'Flag down!', 'flag_returned': 'Flag back home!',
    'red_scores': 'Red team scores!', 'blue_scores': 'Blue team scores!',
    # king of the hill and oddball
    'hill_moved': 'Hill on the move!', 'ball_taken': 'Ball taken!', 'ball_dropped': 'Ball down!', 'ball_reset': 'Ball reset!',
    # gun game
    'gun_game': 'Gun game!', 'level_up': 'Next weapon!', 'final_weapon': 'Final weapon!',
    'knocked_back': 'Knocked back!', 'humiliation': 'Humiliation!',
    'pan_warning': 'Someone has the golden frying pan!',
}

FX = ('highpass=f=100,equalizer=f=3000:t=q:w=1.2:g=4,'
      'acompressor=threshold=-20dB:ratio=5:attack=3:release=80:makeup=5,'
      'aecho=0.8:0.5:80|160:0.22|0.1,'
      'apad=pad_dur=0.3,loudnorm=I=-12:TP=-1.0:LRA=7,aresample=44100')


def render(text, out, voice=VOICE):
    global _k
    if _k is None:
        from kokoro_onnx import Kokoro
        _k = Kokoro(f'{KOKORO_DIR}/kokoro-v1.0.onnx', f'{KOKORO_DIR}/voices-v1.0.bin')
    lang = 'en-gb' if voice.startswith('b') else 'en-us'
    samples, sr = _k.create(text, voice=voice, speed=1.0, lang=lang)
    with tempfile.NamedTemporaryFile(suffix='.wav') as raw:
        sf.write(raw.name, samples, sr)
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', raw.name, '-af', FX, '-ac', '1', out], check=True)


if __name__ == '__main__':
    out = sys.argv[1]
    voice = sys.argv[2] if len(sys.argv) > 2 else VOICE
    only = sys.argv[3:]
    os.makedirs(out, exist_ok=True)
    for k, text in LINES.items():
        if not only or k in only:
            render(text, f'{out}/{k}.wav', voice)
    print(len(LINES), 'lines')
