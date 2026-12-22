#!/usr/bin/env bash
# Runs tool/combine_notes.sh against stub gh and dart (#687): which releases
# it combines, and when it keeps the notes. `bash tool/combine_notes_test.sh`.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
failed=0

mkdir "$dir/bin"
# Releases v1 to v5, oldest first. LATEST: the latest release (ERR: the API
# fails), MARKER: the tag's release-notes-since.txt, NOTES_AT: when its
# release-notes.json was uploaded, NOTES: what release_notes.dart writes.
cat > "$dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  'release view')
    if [ "$3" = --json ]; then # the latest release
      case "$LATEST" in
        '') echo 'release not found' >&2; exit 1 ;;
        ERR) echo 'HTTP 502' >&2; exit 1 ;;
        *) echo "$LATEST" ;;
      esac
    elif [ "$5" = assets ]; then
      jq -n --arg m "$MARKER" --arg at "$NOTES_AT" '
        [{name: "loomia-web.zip", createdAt: "2026-12-05T10:00:00Z"},
         {name: "release-notes.json", createdAt: $at}]
        + (if $m != "" then [{name: "release-notes-since.txt"}] else [] end)'
    else echo "body of $3"; fi ;;
  'release download')
    if [ "$5" = release-notes-since.txt ]; then echo "$MARKER"
    else echo '{"en-US": "attached"}' > "$7"; fi ;;
  'release list')
    echo '[{"tagName":"v3","createdAt":"2026-12-03"},{"tagName":"v1","createdAt":"2026-12-01"},
      {"tagName":"v5","createdAt":"2026-12-05"},{"tagName":"v2","createdAt":"2026-12-02"},
      {"tagName":"v4","createdAt":"2026-12-04"}]' ;;
  'release upload') echo "upload $3 since $(cat release-notes-since.txt)" >> log ;;
esac
EOF
cat > "$dir/bin/dart" <<'EOF'
#!/usr/bin/env bash
grep -o 'v[0-9]' "$3" | tr '\n' ' ' >> log
echo >> log
[ -z "$NOTES" ] || echo "$NOTES" > "$4"
EOF
chmod +x "$dir/bin/gh" "$dir/bin/dart"

expect() { # expect <code> <log> <summary> <why> -- <args>
  local code=0 want=$1 log=$2 shown=$3 why=$4
  shift 5
  rm -f "$dir/log" "$dir/summary" && touch "$dir/log" "$dir/summary"
  (cd "$dir" && PATH="$dir/bin:$PATH" GITHUB_STEP_SUMMARY="$dir/summary" \
    bash "$here/combine_notes.sh" "$@") > /dev/null 2>&1 || code=$?
  local got
  got=$(cat "$dir/log")
  if [ "$code" != "$want" ] || [ "$got" != "$log" ] \
    || { [ -n "$shown" ] && ! grep -q -- "$shown" "$dir/summary"; }; then
    echo "FAIL: $why (exit $code, wanted $want)"
    echo "  log: $got" | head -3
    echo "  summary: $(head -c 200 "$dir/summary")"
    failed=1
  fi
}
export LATEST='' MARKER='' NOTES_AT='2026-12-05T10:01:00Z' NOTES='{"en-US": "combined"}'

expect 0 'v2 v3 v4 v5 
upload v5 since v1' combined 'alpha from v1: every release after it' -- v5 v1
expect 0 '' attached 'one release, its own notes' -- v5 v4
expect 0 '' attached 'since is the tag (a dry run without notes_since)' -- v5 v5
expect 5 '' '' 'since after the tag' -- v3 v5
expect 5 '' '' 'since not a release' -- v5 v9
expect 0 '' attached 'production before any final release' -- v5
LATEST=ERR expect 1 '' '' 'production when the API fails' -- v5

LATEST=v4 MARKER=v1 expect 0 'v5 
upload v5 since v4' combined 'production after alpha combined the tag since v1' -- v5
LATEST=v2 expect 0 'v3 v4 v5 
upload v5 since v2' combined 'production from the latest release' -- v5
LATEST=v2 NOTES_AT='2026-12-06T09:00:00Z' expect 0 '' attached \
  'production keeps notes replaced by hand' -- v5
NOTES_AT='2026-12-06T09:00:00Z' expect 0 'v3 v4 v5 
upload v5 since v2' combined 'an explicit since combines notes replaced by hand' -- v5 v2
MARKER=v1 expect 0 '' attached 'already combined since v1: hand edits kept' -- v5 v1
MARKER=v1 NOTES='' expect 1 'v5 ' '' 'nothing user-facing: the run stops' -- v5 v4

[ "$failed" = 0 ] && echo "combine_notes: all cases pass"
exit "$failed"
