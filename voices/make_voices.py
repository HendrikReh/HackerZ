"""Generates everything the deck can say, in every voice, with the open speech model Kokoro.

    python voices/make_voices.py <folder>

Needed again only when phrases change: the texts in Phrasebook.swift, or names of nodes and ICE in Record 026.
The tests complain when a phrase is missing. The game then shows it without saying it.

<folder> holds config.json and kokoro-v1_0.pth, and in voices/ one .pt file for each voice below, all from
https://huggingface.co/hexgrad/Kokoro-82M (Apache 2.0). The model has the SHA-256
496dba118d1a58f5f3db2efc88dbdc216e0483fc89fe6e47ee1f2c53f18ad1e4.

It needs Python 3.12 with the packages kokoro and soundfile, and the language package en_core_web_sm for spaCy.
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

from kokoro import KModel, KPipeline

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "Sources/HackerZ/Resources/Voices"
VOICES = {"heart": "af_heart", "emma": "bf_emma", "michael": "am_michael", "george": "bm_george"}
RATE = 24_000
# Between two phrases, so that none of them can be heard in the next one.
GAP = np.zeros(RATE // 5, dtype=np.float32)
LOUDNESS, PEAK = 0.115, 0.92


def phrases():
    command = "source scripts/use-xcode.sh && swift run -q hackerz-sim --phrases"
    return subprocess.check_output(["bash", "-c", command], cwd=ROOT, text=True).strip().splitlines()


def trimmed(audio):
    """Without the silence around it."""
    loud = np.flatnonzero(np.abs(audio) > 0.012)
    margin = RATE // 40
    return audio[max(0, loud[0] - margin):loud[-1] + 2 * margin]


def main(folder):
    torch.manual_seed(26)
    texts = phrases()
    model = KModel(repo_id="hexgrad/Kokoro-82M", config=str(folder / "config.json"), model=str(folder / "kokoro-v1_0.pth")).eval()
    TARGET.mkdir(parents=True, exist_ok=True)
    for name, source in VOICES.items():
        # The first letter is the accent: a for American, b for British.
        speak = KPipeline(lang_code=source[0], repo_id="hexgrad/Kokoro-82M", model=model)
        voice = torch.load(folder / "voices" / f"{source}.pt", weights_only=True)
        clips = [trimmed(np.concatenate([part.audio.numpy() for part in speak(text.replace("%", " percent"), voice=voice, split_pattern=None)]))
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


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
