"""Generates the small placeholder SFX and music loop in assets/audio/.

Pure stdlib so it runs anywhere: python3 tool/generate_audio.py
Replace the files with your own sounds any time; names must stay the same.
"""
import math, os, struct, wave, random

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')


def tone(freqs, dur, vol=0.5, shape='sine', decay=6.0, slide=0.0):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-decay * t) * min(1.0, i / (RATE * 0.005))
        s = 0.0
        for f in freqs:
            f = f * (1 + slide * t / dur)
            ph = 2 * math.pi * f * t
            if shape == 'sine':
                s += math.sin(ph)
            elif shape == 'square':
                s += 0.5 if math.sin(ph) >= 0 else -0.5
            elif shape == 'tri':
                s += 2 / math.pi * math.asin(math.sin(ph))
        out.append(vol * env * s / len(freqs))
    return out


def silence(dur):
    return [0.0] * int(RATE * dur)


def write(name, samples):
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name), 'w') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(
            struct.pack('<h', int(max(-1, min(1, s)) * 32767)) for s in samples))


write('sfx_tap.wav', tone([880], 0.06, 0.35, decay=40))
write('sfx_move.wav', tone([520], 0.08, 0.3, 'tri', decay=30, slide=0.3))
write('sfx_merge.wav', tone([660, 990], 0.18, 0.5, decay=14, slide=0.5))
write('sfx_spawn.wav', tone([1200], 0.05, 0.2, decay=50))
write('sfx_invalid.wav', tone([180, 190], 0.18, 0.45, 'square', decay=12))
write('sfx_hint.wav', tone([784], 0.1, 0.35, decay=18) + tone([1046], 0.14, 0.35, decay=14))
write('sfx_undo.wav', tone([700], 0.12, 0.35, 'tri', decay=18, slide=-0.4))
write('sfx_win.wav', sum((tone([f], 0.14, 0.45, decay=8) for f in [523, 659, 784, 1046]), []))
write('sfx_lose.wav', sum((tone([f], 0.2, 0.4, 'tri', decay=6) for f in [392, 330, 262]), []))

# 8-bar gentle loop (~9.6 s): bass + pentatonic melody.
random.seed(4)
notes = [523, 587, 659, 784, 880]
bars = []
for bar in range(8):
    root = [131, 165, 147, 196][bar % 4]
    bass = tone([root], 1.2, 0.18, 'tri', decay=1.5)
    mel = []
    for _ in range(4):
        mel += tone([random.choice(notes)], 0.3, 0.12, 'sine', decay=5)
    bars += [a + b for a, b in zip(bass, mel)]
write('music_loop.wav', bars)
print('wrote audio to', os.path.abspath(OUT))
