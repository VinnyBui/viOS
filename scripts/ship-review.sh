#!/usr/bin/env bash
# Has two separate Claudes review one commit, and exits 0 only when both
# clearly approve. They run on the models pinned in their agent files. Each sees
# the issue, the diff and the repository, but not the commit message or the
# other's answer, so neither the author nor the other reviewer can sway it.
#
# Usage: scripts/ship-review.sh <base sha> <commit sha> [ignored]
# (ship.yml still passes a third argument from when there was one reviewer.)
# Needs: claude (signed in through CLAUDE_CODE_OAUTH_TOKEN), gh, jq. Run from
# the commit's checkout.
set -euo pipefail

base="$1"
sha="$2"
reviewers=(reviewer second-reviewer)

work=$(mktemp -d)
message=$(git show -s --format=%B "$sha")
issue=$(sed -nE 's/^Fixes #([0-9]+).*/\1/p' <<<"$message" | head -n1)
approved=$(sed -n 's/^Owner-approved: //p' <<<"$message")
{
  echo "What the owner approved, as recorded by the author: ${approved:-nothing}"
  if [ -n "$issue" ]; then
    echo; echo "# Issue"
    gh api "repos/${GITHUB_REPOSITORY}/issues/$issue" --jq '"\(.title)\n\n\(.body)"'
  else
    echo; echo "No issue. Subject: $(git show -s --format=%s "$sha")"
  fi
  echo; echo "# Diff"
  git diff "$base" "$sha"
} > "$work/change"

schema='{"type":"object","properties":{"verdict":{"type":"string","enum":["approve","block"]},"blockers":{"type":"array","items":{"type":"string"}},"notes":{"type":"array","items":{"type":"string"}}},"required":["verdict","blockers","notes"]}'

# Both read main's copy of their rules, so a change can't soften its own review.
for name in "${reviewers[@]}"; do
  git show "$base:.claude/agents/$name.md" > "$work/$name.md"
  model=$(sed -n 's/^model: //p' "$work/$name.md" | head -n1)
  { sed '1,/^---$/d' "$work/$name.md"; echo; cat "$work/change"; } > "$work/$name.prompt"
  claude -p --model "${model:?no model in $name.md}" --restricted --strict-mcp-config --tools "Read,Grep,Glob" \
    --no-session-persistence --output-format json --json-schema "$schema" \
    < "$work/$name.prompt" > "$work/$name.json" &
done
wait

failed=0
for name in "${reviewers[@]}"; do
  if ! answer=$(jq -ce 'select(.is_error != true) | .structured_output | objects' "$work/$name.json"); then
    reason=$(jq -r '.result // "no answer"' "$work/$name.json" 2>/dev/null | head -c 300 | tr '\n' ' ') || true
    echo "::error title=$name didn't run::${reason:-no answer}"
    failed=1
    continue
  fi
  {
    echo "## $name: $(jq -r .verdict <<<"$answer")"
    jq -r '(.blockers[] | "- **Blocker:** \(.)"), (.notes[] | "- Note: \(.)")' <<<"$answer"
  } | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
  jq -r --arg name "$name" '(.blockers[] | "::error title=\($name)::" + gsub("\n"; " ")), (.notes[] | "::notice title=\($name)::" + gsub("\n"; " "))' <<<"$answer"
  jq -e '.verdict == "approve" and (.blockers | length) == 0' <<<"$answer" >/dev/null || failed=1
done
exit $failed
