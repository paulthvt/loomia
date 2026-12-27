#!/usr/bin/env bash
# The tutorial videos (#692), one MP4 and SRT per language:
#
#   tool/video/build.sh          # every language in video/
#   tool/video/build.sh fr       # one
#
# Output in build/video/<lang>/. Needs uv, ffmpeg, effectcraft-cli and Flutter; the voice
# model (~4 GB) downloads on the first run. FLUTTER overrides the flutter
# binary (FLUTTER=.fvm/flutter_sdk/bin/flutter).
set -euo pipefail
cd "$(dirname "$0")/../.."

venv="$HOME/.cache/loomia-video/venv"
if [ ! -x "$venv/bin/python" ]; then
  uv venv -q -p 3.12 "$venv"
  uv pip install -q -p "$venv/bin/python" -r tool/video/requirements.txt
fi

langs=("$@")
if [ ${#langs[@]} -eq 0 ]; then
  for f in video/narration_*.arb; do langs+=("$(basename "$f" .arb | cut -d_ -f2)"); done
fi

for lang in "${langs[@]}"; do
  "$venv/bin/python" -I tool/video/tts.py "$lang"
  "${FLUTTER:-flutter}" test test/video_test.dart --dart-define=VIDEO="$lang"
  python3 -I tool/video/brand.py "$lang"
  python3 -I tool/video/mux.py "$lang"
  echo "build/video/$lang/today.mp4"
done
