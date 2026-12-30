#!/usr/bin/env bash
# Has a separate Claude review one commit, and exits 0 only on a clear approve.
# It sees the issue, the diff and the repository, but not the commit message,
# so the author's reasoning can't sway it.
#
# Usage: scripts/land-review.sh <base sha> <commit sha> <reviewer.md>
# Needs: claude (signed in through CLAUDE_CODE_OAUTH_TOKEN), gh, jq. Run from
# the commit's checkout.
set -euo pipefail

base="$1"
sha="$2"
rules="$3"

prompt=$(mktemp)
issue=$(git show -s --format=%B "$sha" | sed -nE 's/^Fixes #([0-9]+).*/\1/p' | head -n1)
{
  sed '1,/^---$/d' "$rules"
  echo
  approved=$(git show -s --format=%B "$sha" | sed -n 's/^Owner-approved: //p')
  echo "What the owner approved, as recorded by the author: ${approved:-nothing}"
  if [ -n "$issue" ]; then
    echo; echo "# Issue"
    gh api "repos/${GITHUB_REPOSITORY}/issues/$issue" --jq '"\(.title)\n\n\(.body)"'
  else
    echo; echo "No issue. Subject: $(git show -s --format=%s "$sha")"
  fi
  echo; echo "# Diff"
  git diff "$base" "$sha"
} > "$prompt"

schema='{"type":"object","properties":{"verdict":{"type":"string","enum":["approve","block"]},"blockers":{"type":"array","items":{"type":"string"}},"notes":{"type":"array","items":{"type":"string"}}},"required":["verdict","blockers","notes"]}'

result=$(claude -p --model opus --restricted --strict-mcp-config --tools "Read,Grep,Glob" \
  --no-session-persistence --output-format json --json-schema "$schema" < "$prompt") || true
if ! answer=$(jq -ce 'select(.is_error != true) | .structured_output | objects' <<<"$result"); then
  reason=$(jq -r '.result // "no answer"' <<<"$result" 2>/dev/null | head -c 300 | tr '\n' ' ')
  echo "::error title=Review didn't run::${reason:-no answer}"
  exit 1
fi

{
  echo "## Review: $(jq -r .verdict <<<"$answer")"
  jq -r '(.blockers[] | "- **Blocker:** \(.)"), (.notes[] | "- Note: \(.)")' <<<"$answer"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
jq -r '(.blockers[] | "::error title=Reviewer::" + gsub("\n"; " ")), (.notes[] | "::notice title=Reviewer::" + gsub("\n"; " "))' <<<"$answer"

jq -e '.verdict == "approve" and (.blockers | length) == 0' <<<"$answer" >/dev/null
