"""Generates everything the deck, Marrow and the enemy can say with the open speech model Kokoro.

    python voices/make_voices.py <folder> [name ...]

Needed again only when texts change. For heart, emma, michael and george, who speak for the deck, these are the
texts in Phrasebook.swift and the names of nodes and ICE in every contract. For marrow, who speaks in the tutorial,
they are in Lesson.swift and Course.swift. For house, the enemy's network, in House.swift. It is michael after a visit
to device.py. Without a name it does them all. The hologram is made from emma.
The tests complain when a phrase is missing. The game then shows it without saying it.

<folder> holds config.json and kokoro-v1_0.pth, and in voices/ one .pt file for each voice below, all from
https://huggingface.co/hexgrad/Kokoro-82M (Apache 2.0). The model has the SHA-256
496dba118d1a58f5f3db2efc88dbdc216e0483fc89fe6e47ee1f2c53f18ad1e4.

It needs Python 3.12 with the packages kokoro and soundfile, the language package en_core_web_sm for spaCy, and ffmpeg.
None of this is part of the game. Only the finished recordings are.
"""

import json
from pathlib import Path
import subprocess
import sys
import tempfile

import numpy as np
import soundfile
import torch

# Newer versions of PyTorch dropped this. A package that is not used here still asks for it.
if not hasattr(torch.jit, "script"):
    torch.jit.script = lambda function=None, *args, **kwargs: function

from device import device
from kokoro import KModel, KPipeline

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "Sources/HackerZ/Resources/Voices"
# Which voice of Kokoro it is, and what hackerz-sim calls the texts.
VOICES = {"heart": ("af_heart", "--phrases"), "emma": ("bf_emma", "--phrases"), "michael": ("am_michael", "--phrases"),
          "george": ("bm_george", "--phrases"), "marrow": ("bm_george", "--lessons"),
          "house": ("am_michael", "--house")}
RATE = 24_000
# Between two phrases, so that none of them can be heard in the next one.
GAP = np.zeros(RATE // 5, dtype=np.float32)
LOUDNESS, PEAK = 0.115, 0.92


def phrases(kind):
    command = f"source scripts/use-xcode.sh && swift run -q hackerz-sim {kind}"
    return subprocess.check_output(["bash", "-c", command], cwd=ROOT, text=True).strip().splitlines()


# Said wrong otherwise. This is how Kokoro takes sounds instead of letters.
SOUNDS = {"What you read out here": "What you [read](/ɹˈiːd/) out here"}


def spoken(text):
    """Without markup, and with the right sounds."""
    text = text.replace("*", "").replace("%", " percent")
    for written, sounds in SOUNDS.items():
        text = text.replace(written, sounds)
    return text


def trimmed(audio):
    """Without the silence around it."""
    loud = np.flatnonzero(np.abs(audio) > 0.012)
    margin = RATE // 40
    return audio[max(0, loud[0] - margin):loud[-1] + 2 * margin]


def unhurried(speak, voice, text):
    """The house. Left alone, Kokoro rushes through short sentences, so each one is spoken slowly and by itself."""
    sentences = [trimmed(part.audio.numpy()) for part in speak(spoken(text), voice=voice, speed=0.87, split_pattern=r"(?<=[.?]) ")]
    joined = sentences[0]
    for sentence in sentences[1:]:
        joined = np.concatenate([joined, np.zeros(int(RATE * 0.33), dtype=np.float32), sentence])
    return trimmed(np.array(device(joined.tolist()), dtype=np.float32))


def main(folder, names):
    torch.manual_seed(26)
    model = KModel(repo_id="hexgrad/Kokoro-82M", config=str(folder / "config.json"), model=str(folder / "kokoro-v1_0.pth")).eval()
    TARGET.mkdir(parents=True, exist_ok=True)
    for name in names or VOICES:
        source, kind = VOICES[name]
        texts = phrases(kind)
        # The first letter is the accent: a for American, b for British.
        speak = KPipeline(lang_code=source[0], repo_id="hexgrad/Kokoro-82M", model=model)
        voice = torch.load(folder / "voices" / f"{source}.pt", weights_only=True)
        if name == "house":
            clips = [unhurried(speak, voice, text) for text in texts]
        else:
            clips = [trimmed(np.concatenate([part.audio.numpy() for part in speak(spoken(text), voice=voice, split_pattern=None)]))
                     for text in texts]
        everything = np.concatenate(clips)
        loudness = float(np.sqrt((everything[np.abs(everything) > 0.01] ** 2).mean()))
        gain = min(LOUDNESS / loudness, PEAK / float(np.abs(everything).max()))

        index, pieces, position = {}, [GAP], len(GAP)
        for text, clip in zip(texts, clips):
            index[text] = [position, len(clip)]
            pieces += [clip * gain, GAP]
            position += len(clip) + len(GAP)
        with tempfile.TemporaryDirectory() as scratch:
            wav = Path(scratch) / "voice.wav"
            soundfile.write(wav, np.concatenate(pieces), RATE)
            subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", wav, TARGET / f"{name}.m4a"], check=True)
        (TARGET / f"{name}.json").write_text(json.dumps(index, indent=0, ensure_ascii=False) + "\n")
        print(f"{name}: {len(texts)} phrases, {position / RATE / 60:.1f} minutes, {(TARGET / f'{name}.m4a').stat().st_size / 1e6:.1f} MB", flush=True)
        if name == "emma":
            subprocess.run([sys.executable, ROOT / "voices/make_hologram.py"], check=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), sys.argv[2:])
