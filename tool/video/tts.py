"""Narration for the videos: one WAV per line of video/narration_<lang>.arb.

    python tool/video/tts.py <lang>

Writes build/video/<lang>/audio/<key>.wav and durations.json (seconds per
key). Lines are cached in build/video/cache by text, language and voice, so
only changed lines are generated again. A statement whose last words go up
sounds unfinished, so each one is spoken with up to TRIES seeds until its
pitch falls at the end. The voice is a clone of
video/voices/<lang>.wav (video/voices.json); "say" rewrites words for the
voice only (Loomia read "Loumia" in French), never the subtitles.
"""

import hashlib
import json
import shutil
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-Base"
TRIES = 6
lang = sys.argv[1]
voice = json.loads(Path("video/voices.json").read_text())[lang]
lines = {
    key: text
    for key, text in json.loads(Path(f"video/narration_{lang}.arb").read_text()).items()
    if not key.startswith(("@", "text"))  # "text…": on screen, not spoken
}
ref = Path(voice["ref"]).read_bytes()
out = Path(f"build/video/{lang}/audio")
cache = Path("build/video/cache")
out.mkdir(parents=True, exist_ok=True)
cache.mkdir(parents=True, exist_ok=True)


def spoken(text):
    for word, sound in voice["say"].items():
        text = text.replace(word, sound)
    return text


def cached(text):
    digest = hashlib.sha256(
        json.dumps([MODEL, voice["language"], voice["refText"], text, "falls"]).encode() + ref
    ).hexdigest()
    return cache / f"{digest}.wav"


def pitch(wav, rate):
    """(time, Hz) of the voiced 40 ms windows, by autocorrelation."""
    n, hop = int(0.04 * rate), int(0.01 * rate)
    starts = range(0, len(wav) - n, hop)
    loud = np.percentile([np.sqrt(np.mean(wav[i:i + n] ** 2)) for i in starts], 60) / 2
    found = []
    for i in starts:
        w = wav[i:i + n] * np.hanning(n)
        if np.sqrt(np.mean(w ** 2)) < loud:
            continue
        c = np.correlate(w, w, "full")[n - 1:]
        lo, hi = rate // 400, rate // 75
        k = lo + int(np.argmax(c[lo:hi]))
        if c[k] / (c[0] + 1e-9) > 0.45:
            found.append((i / rate, rate / k))
    return np.array(found)


def falls(wav, rate):
    """The last 0.15 s lower than the half second before it."""
    f0 = pitch(wav, rate)
    if len(f0) < 10:
        return True
    end = f0[-1, 0]
    last = f0[f0[:, 0] > end - 0.15, 1]
    before = f0[(f0[:, 0] > end - 0.65) & (f0[:, 0] <= end - 0.15), 1]
    return len(before) == 0 or np.median(last) <= 0.97 * np.median(before)


missing = {key: text for key, text in lines.items() if not cached(spoken(text)).exists()}
if missing:
    import torch
    from huggingface_hub import snapshot_download
    from qwen_tts import Qwen3TTSModel

    device = "mps" if torch.backends.mps.is_available() else "cuda:0"
    model = Qwen3TTSModel.from_pretrained(
        snapshot_download(MODEL), device_map=device, dtype=torch.bfloat16
    )
    prompt = model.create_voice_clone_prompt(ref_audio=voice["ref"], ref_text=voice["refText"])
    for key, text in missing.items():
        for seed in range(TRIES):
            torch.manual_seed(seed)
            wavs, rate = model.generate_voice_clone(
                text=spoken(text), language=voice["language"], voice_clone_prompt=prompt
            )
            # A question may go up; the last try is kept anyway.
            if text.rstrip().endswith("?") or falls(wavs[0], rate):
                break
        sf.write(cached(spoken(text)), wavs[0], rate)
        print(f"{lang} {key}: generated (seed {seed})", flush=True)

durations = {}
for key, text in lines.items():
    shutil.copyfile(cached(spoken(text)), out / f"{key}.wav")
    durations[key] = sf.info(out / f"{key}.wav").duration
Path(f"build/video/{lang}/durations.json").write_text(json.dumps(durations, indent=2))
