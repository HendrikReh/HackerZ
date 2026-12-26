"""Turns a recording into the voice of the enemy's network: a calm device, close to the ear.

Used by make_voices.py. Two semitones lower, with hardly any melody left, dry and always equally loud.
Works on one phrase at 24 kHz. Needs ffmpeg and nothing else.
"""

from array import array
import math
from statistics import median
import subprocess

RATE = 24_000
HOP = RATE // 100
# How much of the melody stays. 1 changes nothing, 0 is a monotone.
MELODY = 0.35
LOWER = 2 ** (-2 / 12)
EFFECT = (
    f"aresample=48000,asetrate={48_000 * LOWER:.0f},aresample=48000,atempo={1.02 / LOWER:.5f},"
    # Close to the microphone: some warmth, clear consonants, no room.
    "highpass=f=75,equalizer=f=150:t=q:w=0.9:g=2,equalizer=f=450:t=q:w=1:g=-2.5,equalizer=f=3400:t=q:w=1:g=3.5,lowpass=f=10500,"
    f"acompressor=threshold=-24dB:ratio=4:attack=4:release=90:makeup=2,aresample={RATE}"
)


def pitches(sound):
    """The pitch every 10 ms, 0 where there is none. Searched at a quarter of the rate, then refined."""
    coarse = [sum(sound[i:i + 4]) / 4 for i in range(0, len(sound) - 3, 4)]
    rate = RATE // 4
    size = int(rate * 0.04)
    found = []
    for centre in range(0, len(sound), HOP):
        start = max(0, centre // 4 - size // 2)
        part = coarse[start:start + size]
        energy = sum(v * v for v in part)
        if len(part) < size * 0.8 or energy < 0.12:
            found.append(0)
            continue
        scores = [(sum(p * q for p, q in zip(part, part[lag:])) / (energy * (1 - lag / len(part))), lag) for lag in range(rate // 240, rate // 65)]
        top = max(scores)[0]
        if top < 0.55:
            found.append(0)
            continue
        # The shortest period that is nearly as good, or it lands an octave too low.
        lag = next(l for s, l in scores if s > top * 0.9 and s == max(t for t, m in scores if abs(m - l) <= 2))
        low = max(0, centre - size * 2)
        fine = sound[low:low + size * 4]
        found.append(RATE / max(range(max(1, lag * 4 - 5), lag * 4 + 6), key=lambda l: sum(p * q for p, q in zip(fine[::2], fine[l::2]))))
    # Without single jumps.
    around = [[v for v in found[max(0, i - 2):i + 3] if v] for i in range(len(found))]
    return [median(near) if value and len(near) > 1 else 0 for value, near in zip(found, around)]


def levelled(sound):
    """Flattens the melody and keeps everything else (TD-PSOLA): cut into single periods, put together at new distances."""
    pitch = pitches(sound)
    middle = median(p for p in pitch if p)
    silence = RATE // 200
    marks, at = [], 0
    while at < len(sound):
        here = pitch[min(len(pitch) - 1, at // HOP)]
        if not here:
            marks.append((at, 0))
            at += silence
            continue
        period = int(RATE / here)
        first, last = at, at + period
        if marks and marks[-1][1] and at - marks[-1][0] < 2 * period:
            first, last = marks[-1][0] + int(period * 0.8), marks[-1][0] + int(period * 1.2) + 1
        last = min(last, len(sound))
        if first >= last:
            break
        peak = max(range(first, last), key=lambda i: sound[i])
        marks.append((peak, period))
        at = peak + period

    out, weight = [0.0] * (len(sound) + RATE // 50), [0.0] * (len(sound) + RATE // 50)
    at, nearest = marks[0][0], 0
    while at < len(sound):
        while nearest + 1 < len(marks) and abs(marks[nearest + 1][0] - at) <= abs(marks[nearest][0] - at):
            nearest += 1
        peak, period = marks[nearest]
        half = period or silence
        for i in range(-half, half):
            if 0 <= peak + i < len(sound) and 0 <= at + i < len(out):
                window = 0.5 + 0.5 * math.cos(math.pi * i / half)
                out[at + i] += window * sound[peak + i]
                weight[at + i] += window
        at += max(1, round(RATE / (middle * (RATE / period / middle) ** MELODY))) if period else silence
    return array("f", (o / max(w, 0.35) for o, w in zip(out[:len(sound)], weight)))


def device(sound):
    """Takes and returns a list of samples between -1 and 1."""
    raw = ["-f", "f32le", "-ar", str(RATE), "-ac", "1"]
    # The effects need a moment to fade.
    flat = levelled(list(sound)) + array("f", bytes(4 * (RATE // 10)))
    done = subprocess.run(["ffmpeg", "-v", "error", *raw, "-i", "-", "-af", EFFECT, *raw, "-"], input=flat.tobytes(), stdout=subprocess.PIPE, check=True)
    return array("f", done.stdout)
