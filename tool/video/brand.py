"""The branded intro and outro of a video, in one language, with EffectCraft.

    python tool/video/brand.py <lang>

Builds the project headless from engine commands (effectcraft-cli run), then
renders build/video/<lang>/intro_<video>.mp4, one per "text<Video>Title"
key of video/narration_<lang>.arb, and outro.mp4 ("textOutro"). Colours, font and mark are
the app's: heroGradient (lib/app/theme/app_colors.dart), Plus Jakarta Sans,
and the mark of tool/brand/icons.sh. Standard library only.
"""

import json
import subprocess
import sys
from pathlib import Path

lang = sys.argv[1]
copy = json.loads(Path(f"video/narration_{lang}.arb").read_text())
d = Path(f"build/video/{lang}")
d.mkdir(parents=True, exist_ok=True)
W, H, FPS = 880, 1912, 30  # the screen recording's size (test/video_test.dart)
MARGIN = 72
ROSEWOOD, APRICOT, WHITE = "#82424F", "#E39A68", "#FFFFFF"

# The mark in its own units (tool/brand/icons.sh): a ring and three dots,
# offset so the whole is centred.
UNIT = 4.2
OFFSET = (5.1847, 8.6905)
DOTS = [(-35.119, -16.376, 3.75), (-18.046, -35.418, 4.75), (7.076, -40.131, 5.75)]


def at(x, y):
    return [(x + OFFSET[0]) * UNIT, (y + OFFSET[1]) * UNIT]


def ease(start, end, a, b):
    return f"ease(time, {start}, {end}, {a}, {b})"


def comp(name, duration, lines):
    """A comp: the gradient, the mark growing in, then [lines] of text,
    each (layer, text, style, size, y, starts) rising in at [starts] s, in a
    box with margins so a long language wraps instead of touching the edges."""
    steps = [
        ("comp.new", {"name": name, "width": W, "height": H, "frameRate": FPS,
                      "duration": duration, "background": ROSEWOOD}),
        ("layer.newSolid", {"name": "Background", "color": ROSEWOOD}),
        ("effect.apply", {"effect": "Gradient Ramp", "layers": ["Background"]}),
        ("prop.set", {"layer": "Background", "path": "effects/#1/start", "value": [0, 0]}),
        ("prop.set", {"layer": "Background", "path": "effects/#1/startColor", "value": ROSEWOOD}),
        ("prop.set", {"layer": "Background", "path": "effects/#1/end", "value": [W, H]}),
        ("prop.set", {"layer": "Background", "path": "effects/#1/endColor", "value": APRICOT}),
        ("layer.newNull", {"name": "Mark"}),
        # Its origin, not the null's corner, is the centre of the mark.
        ("prop.set", {"layer": "Mark", "path": "transform/anchor", "value": [0, 0, 0]}),
        ("prop.set", {"layer": "Mark", "path": "transform/position", "value": [W / 2, 780, 0]}),
        ("prop.setExpression", {"layer": "Mark", "path": "transform/scale",
                                "expression": f"s = {ease(0, 0.8, 80, 100)}; [s, s, s]"}),
        ("prop.setExpression", {"layer": "Mark", "path": "transform/rotation",
                                "expression": ease(0, 0.9, -40, 0)}),
        ("layer.newShape", {"kind": "ellipse", "name": "Ring", "size": [44 * UNIT] * 2,
                            "fill": None, "stroke": WHITE, "strokeWidth": 13 * UNIT}),
    ]
    parts = [("Ring", at(0, 0))]
    for i, (x, y, r) in enumerate(DOTS, start=1):
        steps.append(("layer.newShape", {"kind": "ellipse", "name": f"Dot {i}",
                                         "size": [2 * r * UNIT] * 2, "fill": WHITE}))
        parts.append((f"Dot {i}", at(x, y)))
    for layer, (x, y) in parts:
        steps += [
            ("layer.setParent", {"layer": layer, "parent": "Mark"}),
            # Parenting keeps the look at the CTI, so it undoes the Mark's
            # 80 % and −40° there: back to the mark's own geometry.
            ("prop.set", {"layer": layer, "path": "transform/scale", "value": [100, 100, 100]}),
            ("prop.set", {"layer": layer, "path": "transform/rotation", "value": 0}),
            ("prop.set", {"layer": layer, "path": "transform/position", "value": [x, y, 0]}),
            ("prop.setExpression", {"layer": layer, "path": "transform/opacity",
                                    "expression": ease(0, 0.5, 0, 100)}),
        ]
    for layer, text, style, size, y, starts in lines:
        steps += [
            ("layer.newText", {"text": text, "name": layer, "font": "Plus Jakarta Sans",
                               "style": style, "size": size, "fill": WHITE,
                               "justify": "center", "box": [MARGIN, y - size, W - 2 * MARGIN, 3 * size]}),
            ("prop.setExpression", {"layer": layer, "path": "transform/opacity",
                                    "expression": ease(starts, starts + 0.5, 0, 100)}),
            ("prop.setExpression", {"layer": layer, "path": "transform/position",
                                    "expression": "[value[0], value[1] + "
                                    f"{ease(starts, starts + 0.5, 30, 0)}, value[2]]"}),
        ]
    return steps


videos = {
    key[len("text"):-len("Title")]: text
    for key, text in copy.items()
    if key.startswith("text") and key.endswith("Title")
}
steps = []
for name, title in videos.items():
    steps += comp(f"Intro {name}", 2.5, [
        ("Wordmark", "Loomia", "Bold", 120, 1120, 0.35),
        ("Title", title, "SemiBold", 52, 1220, 0.7),
    ])
steps += comp("Outro", 3.0, [
    ("Wordmark", "Loomia", "Bold", 120, 1120, 0.35),
    ("Tagline", copy["textOutro"], "SemiBold", 52, 1220, 0.7),
    # The commercial site (ios/fastlane/metadata/*/marketing_url.txt).
    ("Site", "getloomia.app", "Medium", 44, 1700, 1.1),
])
commands = d / "brand.json"
commands.write_text(json.dumps([{"command": c, "params": p} for c, p in steps]))
project = d / "brand.ecproj"
subprocess.run(["effectcraft-cli", "--empty", "run", "--commands", str(commands),
                "--save-as", str(project)], check=True, stdout=subprocess.DEVNULL)
outputs = {f"Intro {name}": f"intro_{name[0].lower()}{name[1:]}.mp4" for name in videos}
for comp_name, out in {**outputs, "Outro": "outro.mp4"}.items():
    subprocess.run(["effectcraft-cli", "--project", str(project), "render", "--comp", comp_name,
                    "--out", str(d / out), "--format", "h264",
                    "--audio", "off"], check=True, stdout=subprocess.DEVNULL)
