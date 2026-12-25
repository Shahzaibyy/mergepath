"""Generates every voice line in docs/voice/voice_lines.csv with Kokoro TTS.

Kokoro (Apache-2.0) runs locally; no account, no server. Setup, once:

    uv venv --python 3.12 ~/.cache/kokoro/venv
    VIRTUAL_ENV=~/.cache/kokoro/venv uv pip install kokoro-onnx soundfile
    # model files from github.com/thewh1teagle/kokoro-onnx releases
    # (model-files-v1.0): kokoro-v1.0.onnx, voices-v1.0.bin -> ~/.cache/kokoro

Run from the repo root:

    ~/.cache/kokoro/venv/bin/python -I tool/voice/make_voices.py [voice|vo_prefix ...]

Writes assets/voice/<file>.ogg: silence trimmed, -16 LUFS, 44.1 kHz mono.
Replace any file later with a recorded take of the same name.
"""
import csv
import os
import re
import subprocess
import sys
import tempfile

import soundfile as sf
from kokoro_onnx import Kokoro

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
CACHE = os.path.expanduser('~/.cache/kokoro')
OUT = os.path.join(ROOT, 'assets', 'voice')

# Character -> (Kokoro voice, speed). See docs/voice/voice_lines.csv.
CAST = {
    # The two male voices the user picked in Outsmart Arrows: the punchy
    # one for in-play callouts, the deeper one for big moments.
    'KING': ('bm_george', 1.0),
    'SHOW': ('am_fenrir', 0.95),
}


def speakable(text):
    """All-caps words read as acronyms; make them normal words."""
    return re.sub(r'\b[A-Z]{2,}\b', lambda m: m.group(0).capitalize(), text)


def main():
    # Arguments are voices (HYPE) or file names / prefixes (vo_bonk_boom).
    only = {v.upper() for v in sys.argv[1:] if not v.startswith('vo_')}
    files = [v for v in sys.argv[1:] if v.startswith('vo_')]
    os.makedirs(OUT, exist_ok=True)
    tts = Kokoro(os.path.join(CACHE, 'kokoro-v1.0.onnx'),
                 os.path.join(CACHE, 'voices-v1.0.bin'))
    with open(os.path.join(ROOT, 'docs', 'voice', 'voice_lines.csv')) as fh:
        rows = list(csv.DictReader(fh))
    done = 0
    for row in rows:
        voice = row['voice']
        if (only or files) and voice not in only and not any(
                row['file'].startswith(f) for f in files):
            continue
        kv, speed = CAST[voice]
        samples, rate = tts.create(speakable(row['line']), voice=kv,
                                   speed=speed, lang='en-us')
        out = os.path.join(OUT, row['file'])
        with tempfile.TemporaryDirectory() as tmp:
            wav = os.path.join(tmp, 'raw.wav')
            sf.write(wav, samples, rate)
            subprocess.run([
                'ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-af',
                'silenceremove=start_periods=1:start_threshold=-45dB,'
                'areverse,silenceremove=start_periods=1:start_threshold=-45dB,'
                'areverse,apad=pad_dur=0.06,loudnorm=I=-16:TP=-1.5:LRA=11',
                '-ar', '44100', '-ac', '1', '-c:a', 'libvorbis', '-q:a', '5', out,
            ], check=True)
        done += 1
        print(f'{done:3d} {row["file"]:34s} {row["line"]}', flush=True)
    print(f'Wrote {done} files to {OUT}')


if __name__ == '__main__':
    main()

