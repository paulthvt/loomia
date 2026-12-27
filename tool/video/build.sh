#!/usr/bin/env bash
# The tutorial videos (#692, #695), one MP4 and SRT per video and language:
#
#   tool/video/build.sh          # every language in video/
#   tool/video/build.sh fr       # one
#
# Output in build/video/<lang>/. Needs uv, ffmpeg, effectcraft-cli and Flutter; the voice
# model (~4 GB) downloads on the first run. FLUTTER overrides the flutter
# binary (FLUTTER=.fvm/flutter_sdk/bin/flutter).
set -euo pipefail
cd "$(dirname "$0")/../.."

# EffectCraft is alpha: its commands can change between releases. The one
# tool/video/brand.py was written against; after an upgrade, check the intro
# and outro still look right, then move the pin.
effectcraft=0.27.0
if [ "$(effectcraft-cli --version 2>/dev/null)" != "effectcraft-cli $effectcraft" ]; then
  echo "tool/video/build.sh needs effectcraft-cli $effectcraft, found: $(effectcraft-cli --version 2>&1 | head -1)" >&2
  exit 1
fi

venv="$HOME/.cache/loomia-video/venv"
if [ ! -x "$venv/bin/python" ]; then
  uv venv -q -p 3.12 "$venv"
  uv pip install -q -p "$venv/bin/python" -r tool/video/requirements.txt
fi

langs=("$@")
if [ ${#langs[@]} -eq 0 ]; then
  for f in video/narration_*.arb; do langs+=("$(basename "$f" .arb | cut -d_ -f2)"); done
fi

# The generated localizations aren't committed and flutter test doesn't make
# them: stale ones show strings Weblate has since translated in English.
"${FLUTTER:-flutter}" gen-l10n

for lang in "${langs[@]}"; do
  # Only this run's videos: a renamed or removed tutorial leaves nothing
  # behind. Spoken lines and music stay in build/video/cache.
  rm -rf "build/video/$lang"
  "$venv/bin/python" -I tool/video/tts.py "$lang"
  "${FLUTTER:-flutter}" test test/video_test.dart --dart-define=VIDEO="$lang"
  python3 -I tool/video/brand.py "$lang"
  for timeline in build/video/"$lang"/*/timeline.json; do
    video=$(basename "$(dirname "$timeline")")
    python3 -I tool/video/mux.py "$lang" "$video"
    echo "build/video/$lang/$video.mp4"
  done
done
