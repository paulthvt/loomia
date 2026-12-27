"""Puts the narration on the screen recording, and writes the subtitles.

    python tool/video/mux.py <lang> <video>

Reads build/video/<lang>/<video>/{screen.mp4,timeline.json}, the intro and
outro brand.py rendered, audio/ and the text of video/narration_<lang>.arb;
writes build/video/<lang>/<video>.mp4 and <video>.srt: the intro, the app and the outro, crossfaded. With
video/music.json, its track plays under the whole video, quieter while the
voice speaks; the file is downloaded to build/video/cache, never committed
(the public repo can't redistribute it).
Standard library only.
"""

import json
import shutil
import subprocess
import urllib.request
import sys
from pathlib import Path

lang, video = sys.argv[1], sys.argv[2]
d = Path(f"build/video/{lang}")
timeline = json.loads((d / video / "timeline.json").read_text())
durations = json.loads((d / "durations.json").read_text())
text = json.loads(Path(f"video/narration_{lang}.arb").read_text())
LEAD = 0.2  # seconds between a scene's first frame and its line
FADE = 0.4  # crossfade between intro, app and outro


def length(name):
    return float(subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
         str(d / name)], check=True, capture_output=True, text=True).stdout)


intro, screen, outro = f"intro_{video}.mp4", f"{video}/screen.mp4", "outro.mp4"
app = length(intro) - FADE  # when the app's first frame shows
timeline = {key: app + start for key, start in timeline.items()}
inputs = ["-i", str(d / intro), "-i", str(d / screen), "-i", str(d / outro)]
# xfade wants the same frame rate, format and time base on both sides.
filters = [f"[{i}:v]fps=30,format=yuv420p,setsar=1,settb=AVTB[s{i}]" for i in range(3)] + [
    f"[s0][s1]xfade=fade:duration={FADE}:offset={app}[v1]",
    f"[v1][s2]xfade=fade:duration={FADE}:offset={app + length(screen) - FADE}[v]",
]
for i, (key, start) in enumerate(timeline.items(), start=3):
    inputs += ["-i", str(d / "audio" / f"{key}.wav")]
    ms = int((start + LEAD) * 1000)
    filters.append(f"[{i}:a]adelay={ms}|{ms}[a{i}]")
mix = "".join(f"[a{i}]" for i in range(3, len(timeline) + 3))
filters.append(f"{mix}amix=inputs={len(timeline)}:normalize=0[voice]")
total = app + length(screen) - FADE + length(outro)
if Path("video/music.json").exists():
    music = json.loads(Path("video/music.json").read_text())
    track = Path("build/video/cache") / Path(music["url"]).name
    if not track.exists():
        track.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(music["url"]) as response, open(track, "wb") as out:
            shutil.copyfileobj(response, out)
    inputs += ["-i", str(track)]
    m = len(timeline) + 3
    filters += [
        # The voice ends before the picture: padded, or the ducking (as long
        # as its shortest input) would cut the music off before its fade.
        f"[voice]apad=whole_dur={total},asplit[speech][key]",
        f"[{m}:a]aloop=-1:size=2e9,atrim=0:{total},volume={music['volume']}[bed]",
        # Ducked under the voice, faded in and out with the picture.
        "[bed][key]sidechaincompress=threshold=0.03:ratio=8:attack=30:release=500[ducked]",
        f"[ducked]afade=t=in:d=1,afade=t=out:st={total - 2}:d=2[music]",
        "[speech][music]amix=inputs=2:normalize=0[a]",
    ]
else:
    filters.append("[voice]anull[a]")
subprocess.run(
    ["ffmpeg", "-loglevel", "error", "-y", *inputs,
     "-filter_complex", ";".join(filters),
     "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18",
     "-c:a", "aac", "-b:a", "192k", str(d / f"{video}.mp4")],
    check=True,
)


def stamp(seconds):
    ms = round(seconds * 1000)
    return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02},{ms % 1000:03}"


srt = [
    f"{n}\n{stamp(start + LEAD)} --> {stamp(start + LEAD + durations[key])}\n{text[key]}\n"
    for n, (key, start) in enumerate(timeline.items(), start=1)
]
(d / f"{video}.srt").write_text("\n".join(srt))
