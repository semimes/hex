#!/usr/bin/env python3
"""Builds HEXShared/FullKeyboard/KeySounds/key-<pack>-<role>.wav: the key sounds Hex ships
(Settings › Labs › Key sounds), made here from decaying tones and noise, with no recordings.

  python3 scripts/build-key-sounds.py [OUT]

Each pack has three sounds, as Apple's keyboard does: letter, delete and modifier (space, shift,
return and the rest). They are 44.1 kHz mono 16-bit WAVs with a plain 44-byte header, which is all
`KeySoundWAV` reads, and start within a millisecond, so a key sounds as it goes down. The same
script always writes the same bytes.
"""
import math
import pathlib
import random
import sys
import wave

RATE = 44100
DRIVE = 1.8         # soft clipping, so a short thump is as loud as a ringing tone
FADE = 0.008        # the end fades out, so no sound stops with a click of its own
OUT = pathlib.Path(__file__).resolve().parent.parent / 'HEXShared/FullKeyboard/KeySounds'


class Sound:
    def __init__(self, seconds, seed):
        self.samples = [0.0] * int(seconds * RATE)
        self.random = random.Random(seed)

    def tone(self, hertz, level, decay, at=0.0, glide=1.0):
        """A tone that falls to 1/e in `decay` seconds, its pitch ending at `hertz` * `glide`."""
        phase = 0.0
        start = int(at * RATE)
        for i in range(start, len(self.samples)):
            t = (i - start) / RATE
            settled = 1 - math.exp(-t / decay)
            phase += 2 * math.pi * hertz * (1 + (glide - 1) * settled) / RATE
            attack = min(1.0, t / 0.0004)
            self.samples[i] += level * attack * math.exp(-t / decay) * math.sin(phase)
        return self

    def noise(self, level, decay, low, high, at=0.0):
        """A burst of noise between `low` and `high` hertz."""
        smooth_high = 1 - math.exp(-2 * math.pi * high / RATE)
        smooth_low = 1 - math.exp(-2 * math.pi * low / RATE)
        under_high = under_low = 0.0
        start = int(at * RATE)
        for i in range(start, len(self.samples)):
            t = (i - start) / RATE
            under_high += smooth_high * (self.random.uniform(-1, 1) - under_high)
            under_low += smooth_low * (under_high - under_low)
            self.samples[i] += level * math.exp(-t / decay) * (under_high - under_low)
        return self

    def write(self, path, level):
        fade = int(FADE * RATE)
        count = len(self.samples)
        faded = [s * min(1.0, (count - 1 - i) / fade) for i, s in enumerate(self.samples)]
        peak = max(abs(s) for s in faded)
        pressed = [level * math.tanh(DRIVE * s / peak) / math.tanh(DRIVE) for s in faded]
        data = b''.join(round(s * 32767).to_bytes(2, 'little', signed=True) for s in pressed)
        with wave.open(str(path), 'wb') as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes(data)


def thock(pitch, seed):
    """A lubed switch bottoming out on a dense plate: low, short and soft on top."""
    return (Sound(0.09, seed)
            .noise(1.6, 0.0022, 300, 3200)
            .tone(310 * pitch, 0.9, 0.016)
            .tone(545 * pitch, 0.8, 0.012)
            .tone(905 * pitch, 0.45, 0.007)
            .tone(1480 * pitch, 0.18, 0.004))


def clicky(pitch, seed, gap=0.011):
    """A click jacket snapping, then the key landing."""
    return (Sound(0.08, seed)
            .noise(1.5, 0.0009, 2500, 12000)
            .tone(3650 * pitch, 0.6, 0.0022)
            .tone(5300 * pitch, 0.35, 0.0016)
            .noise(1.2, 0.0018, 500, 5000, at=gap)
            .tone(820 * pitch, 0.5, 0.008, at=gap)
            .tone(1730 * pitch, 0.3, 0.005, at=gap))


def typewriter(pitch, seed):
    """A type bar on paper over a platen, with the machine's body ringing under it."""
    return (Sound(0.12, seed)
            .noise(2.0, 0.0028, 700, 9000)
            .tone(415 * pitch, 0.55, 0.014)
            .tone(1240 * pitch, 0.35, 0.011)
            .tone(2310 * pitch, 0.3, 0.017)
            .tone(3870 * pitch, 0.18, 0.012)
            .tone(5650 * pitch, 0.08, 0.008))


def bubble(pitch, seed, glide=1.9):
    """A drop of water: one tone sliding up as the bubble closes."""
    return (Sound(0.09, seed)
            .tone(620 * pitch, 1.0, 0.017, glide=glide)
            .tone(1240 * pitch, 0.12, 0.009, glide=glide))


# Each pack's peak, set so the four sound about as loud as each other on a phone's speaker.
PACKS = {
    'thock': (0.95, thock(1, 1), thock(1.16, 2), thock(0.8, 3)),
    'clicky': (0.7, clicky(1, 4), clicky(1.1, 5, gap=0.007), clicky(0.78, 6, gap=0.014)),
    'typewriter': (0.75, typewriter(1, 7), typewriter(1.2, 8), typewriter(0.72, 9)),
    'bubble': (0.35, bubble(1, 10), bubble(1.5, 11, glide=0.55), bubble(0.74, 12)),
}


def main():
    out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    out.mkdir(parents=True, exist_ok=True)
    for pack, (level, *sounds) in PACKS.items():
        for role, sound in zip(('letter', 'delete', 'modifier'), sounds):
            sound.write(out / f'key-{pack}-{role}.wav', level)


if __name__ == '__main__':
    main()
