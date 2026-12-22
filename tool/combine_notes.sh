#!/usr/bin/env bash
# The store notes of a tag, rewritten from every release after since, the tag
# testers on the target track have: promote.yaml's notes job (#687). Run from
# the repository root, gh pointed at the repository (GH_TOKEN, GH_REPO).
#
#   GEMINI_API_KEY=... bash tool/combine_notes.sh <tag> [since]
#
# since defaults to the latest release, the one production users have. The
# notes replace the tag's release-notes.json; release-notes-since.txt next to
# it records since. Kept as they are: notes already combined since the same
# tag (delete release-notes-since.txt to redo them), and, without an explicit
# since, notes replaced by hand (README.md → Release notes). Whatever the
# promotion will ship goes to the job summary.
set -euo pipefail

tag=$1
since=${2:-}
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}

# The tag's assets; also fails the run when gh can't reach the release.
assets=$(gh release view "$tag" --json assets -q .assets)
has() { jq -e --arg name "$1" 'any(.name == $name)' <<< "$assets" > /dev/null; }

show() {
  {
    echo "### Store notes of $tag"
    jq -r 'to_entries[] | "#### \(.key)\n\n\(.value)\n"' release-notes.json
  } >> "$summary"
}

keep() { # keep <why>: the attached notes ship, shown, and nothing else runs
  echo "$1"
  if has release-notes.json; then
    gh release download "$tag" -p release-notes.json -O release-notes.json --clobber
    show
  else
    echo "### $tag has no store notes" >> "$summary"
  fi
  exit 0
}

marker=''
if has release-notes-since.txt; then
  marker=$(gh release download "$tag" -p release-notes-since.txt -O -)
fi

if [ -z "$since" ]; then
  # ponytail: "by hand" = uploaded over 10 minutes after the web build, which
  # release.yaml attaches in the same call. A hand edit right after the build
  # looks like the job's own.
  if [ -z "$marker" ] && jq -e '
      (map(select(.name == "release-notes.json"))[0].createdAt) as $notes
      | (map(select(.name == "loomia-web.zip"))[0].createdAt) as $build
      | $notes != null and $build != null
        and ($notes | fromdate) - ($build | fromdate) > 600' <<< "$assets" > /dev/null; then
    keep "$tag's notes were replaced by hand, keeping them: give notes_since to combine anyway."
  fi
  if ! since=$(gh release view --json tagName -q .tagName 2>&1); then
    [[ $since == *'release not found'* ]] || { echo "$since" >&2; exit 1; }
    keep "No release in production yet, keeping $tag's notes."
  fi
fi
[ "$since" != "$tag" ] || keep "Keeping $tag's notes."
[ "$marker" != "$since" ] || keep "$tag's notes already cover every release since $since, keeping them."

# ponytail: the 200 latest releases, since must be among them.
tags=$(gh release list --limit 200 --exclude-drafts --json tagName,createdAt \
  | jq -r --arg since "$since" --arg tag "$tag" '
      (sort_by(.createdAt) | map(.tagName)) as $all
      | ($all | index($since)) as $from | ($all | index($tag)) as $to
      | if $from == null or $to == null or $from >= $to
        then error("\($since) is not a release before \($tag)")
        else $all[$from + 1:$to + 1][] end')

# One release with its own notes: nothing to combine. Notes combined for
# another track (a marker) are rewritten, even for one release.
if [ -z "$marker" ] && [ "$(wc -l <<< "$tags")" -eq 1 ]; then
  keep "$tag is the only release since $since, its notes already cover it."
fi

for t in $tags; do
  gh release view "$t" --json body -q .body
  echo
done > release-body.md
rm -f release-notes.json
dart run tool/release_notes.dart release-body.md release-notes.json

# The attached notes would tell these users about changes they already have,
# and TestFlight refuses a build without notes: the person promoting decides.
if [ ! -f release-notes.json ]; then
  echo "::error::Nothing a user would notice since $since. Promote with notes_since=$tag to ship the attached notes anyway."
  exit 1
fi
echo "$since" > release-notes-since.txt
gh release upload "$tag" release-notes.json release-notes-since.txt --clobber
show
