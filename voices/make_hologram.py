"""Turns Emma's recordings into the hologram, the fifth voice of the deck.

    python voices/make_hologram.py [--again]

Needed again whenever there is something new from Emma. make_voices.py runs it by itself after recording her.
Every file of hers becomes one of the hologram's, and those that are there stay as they are, unless it says --again.
Two of her, a hair apart, and a pale octave above, a little slower than she speaks. Needs ffmpeg and nothing else.
"""

from array import array
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

FOLDER = Path(__file__).resolve().parents[1] / "Sources/HackerZ/Resources/Voices"
RATE = 24_000
GAP = array("f", bytes(4 * (RATE // 5)))
# The same as in make_voices.py, so that nobody is louder than the others.
LOUDNESS, PEAK = 0.115, 0.92


def pitched(semitones, tempo=0.92):
    """Higher and slower."""
    ratio = 2 ** (semitones / 12)
    speed = tempo / ratio
    halves = "atempo=0.5," if speed < 0.5 else ""
    return f"asetrate={48_000 * ratio:.0f},aresample=48000,{halves}atempo={speed * 2 if halves else speed:.5f}"


CLEAN = "highpass=f=170,lowpass=f=9000,equalizer=f=3000:t=q:w=1.1:g=2.5"
EFFECT = (
    "[0:a]aresample=48000,apad=pad_dur=0.2,asplit=3[a][b][c];"
    f"[a]{pitched(1.2)},{CLEAN}[near];"
    f"[b]{pitched(1.36)},{CLEAN},adelay=14:all=1,volume=0.55[far];"
    f"[c]{pitched(13.2)},highpass=f=1500,volume=0.12[above];"
    "[near][far][above]amix=inputs=3:normalize=0,aecho=0.9:0.5:23|37|61:0.16|0.12|0.08,"
    f"acompressor=threshold=-20dB:ratio=2.5:attack=8:release=120:makeup=1.6,aresample={RATE}[out]"
)


def ffmpeg(*arguments, data=None):
    raw = ["-f", "f32le", "-ar", str(RATE), "-ac", "1"]
    return array("f", subprocess.run(["ffmpeg", "-v", "error", *arguments, *raw, "-"], input=data, stdout=subprocess.PIPE, check=True).stdout)


def hologram(clip):
    sound = ffmpeg("-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-filter_complex", EFFECT, "-map", "[out]", data=clip.tobytes())
    end = max(i for i, value in enumerate(sound) if abs(value) > 0.004)
    return sound[:end + RATE // 40]


def write(path, index):
    path.write_text(json.dumps(index, indent=0, ensure_ascii=False) + "\n")


def main(again):
    if again:
        for path in FOLDER.glob("hologram*"):
            path.unlink()
    for path in sorted(FOLDER.glob("emma*.json")):
        name = path.stem.replace("emma", "hologram")
        places, there = json.loads(path.read_text()), FOLDER / f"{name}.json"
        if there.exists():
            write(there, {phrase: place for phrase, place in json.loads(there.read_text()).items() if phrase in places})
        else:
            make(name, ffmpeg("-i", str(path.with_suffix(".m4a"))), places)


def make(name, emma, places):
    with ThreadPoolExecutor() as pool:
        clips = list(pool.map(lambda place: hologram(emma[place[0]:place[0] + place[1]]), places.values()))
    loud = [value * value for clip in clips for value in clip if abs(value) > 0.01]
    gain = min(LOUDNESS / (sum(loud) / len(loud)) ** 0.5, PEAK / max(max(map(abs, clip)) for clip in clips))

    index, everything = {}, array("f", GAP)
    for phrase, clip in zip(places, clips):
        index[phrase] = [len(everything), len(clip)]
        everything.extend(value * gain for value in clip)
        everything.extend(GAP)
    with tempfile.TemporaryDirectory() as scratch:
        path = Path(scratch) / "voice.wav"
        with wave.open(str(path), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes(array("h", (round(value * 32_767) for value in everything)).tobytes())
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", path, FOLDER / f"{name}.m4a"], check=True)
    write(FOLDER / f"{name}.json", index)
    print(f"{name}: {len(index)} phrases, {len(everything) / RATE / 60:.1f} minutes, {(FOLDER / f'{name}.m4a').stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main("--again" in sys.argv)
