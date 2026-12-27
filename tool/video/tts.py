"""Narration for the videos: one WAV per line of video/narration_<lang>.arb.

    python tool/video/tts.py <lang>

Writes build/video/<lang>/audio/<key>.wav and durations.json (seconds per
key). Lines are cached in build/video/cache by text, language and voice, so
only changed lines are generated again. The voice is a clone of
video/voices/<lang>.wav (video/voices.json); "say" rewrites words for the
voice only (Loomia read "Loumia" in French), never the subtitles.
"""

import hashlib
import json
import shutil
import sys
from pathlib import Path

import soundfile as sf

MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-Base"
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
        json.dumps([MODEL, voice["language"], voice["refText"], text]).encode() + ref
    ).hexdigest()
    return cache / f"{digest}.wav"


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
        torch.manual_seed(0)
        wavs, rate = model.generate_voice_clone(
            text=spoken(text), language=voice["language"], voice_clone_prompt=prompt
        )
        sf.write(cached(spoken(text)), wavs[0], rate)
        print(f"{lang} {key}: generated", flush=True)

durations = {}
for key, text in lines.items():
    shutil.copyfile(cached(spoken(text)), out / f"{key}.wav")
    durations[key] = sf.info(out / f"{key}.wav").duration
Path(f"build/video/{lang}/durations.json").write_text(json.dumps(durations, indent=2))
