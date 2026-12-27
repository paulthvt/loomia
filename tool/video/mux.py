"""Puts the narration on the screen recording, and writes the subtitles.

    python tool/video/mux.py <lang>

Reads build/video/<lang>/{intro,screen,outro}.mp4, timeline.json, audio/ and
the text of video/narration_<lang>.arb; writes build/video/<lang>/today.mp4
and today.srt: the intro, the app and the outro, crossfaded.
Standard library only.
"""

import json
import subprocess
import sys
from pathlib import Path

lang = sys.argv[1]
d = Path(f"build/video/{lang}")
timeline = json.loads((d / "timeline.json").read_text())
durations = json.loads((d / "durations.json").read_text())
text = json.loads(Path(f"video/narration_{lang}.arb").read_text())
LEAD = 0.2  # seconds between a scene's first frame and its line
FADE = 0.4  # crossfade between intro, app and outro


def length(name):
    return float(subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
         str(d / name)], check=True, capture_output=True, text=True).stdout)


app = length("intro.mp4") - FADE  # when the app's first frame shows
timeline = {key: app + start for key, start in timeline.items()}
inputs = ["-i", str(d / "intro.mp4"), "-i", str(d / "screen.mp4"), "-i", str(d / "outro.mp4")]
# xfade wants the same frame rate, format and time base on both sides.
filters = [f"[{i}:v]fps=30,format=yuv420p,setsar=1,settb=AVTB[s{i}]" for i in range(3)] + [
    f"[s0][s1]xfade=fade:duration={FADE}:offset={app}[v1]",
    f"[v1][s2]xfade=fade:duration={FADE}:offset={app + length('screen.mp4') - FADE}[v]",
]
for i, (key, start) in enumerate(timeline.items(), start=3):
    inputs += ["-i", str(d / "audio" / f"{key}.wav")]
    ms = int((start + LEAD) * 1000)
    filters.append(f"[{i}:a]adelay={ms}|{ms}[a{i}]")
mix = "".join(f"[a{i}]" for i in range(3, len(timeline) + 3))
filters.append(f"{mix}amix=inputs={len(timeline)}:normalize=0[a]")
subprocess.run(
    ["ffmpeg", "-loglevel", "error", "-y", *inputs,
     "-filter_complex", ";".join(filters),
     "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18",
     "-c:a", "aac", "-b:a", "192k", str(d / "today.mp4")],
    check=True,
)


def stamp(seconds):
    ms = round(seconds * 1000)
    return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02},{ms % 1000:03}"


srt = [
    f"{n}\n{stamp(start + LEAD)} --> {stamp(start + LEAD + durations[key])}\n{text[key]}\n"
    for n, (key, start) in enumerate(timeline.items(), start=1)
]
(d / "today.srt").write_text("\n".join(srt))
