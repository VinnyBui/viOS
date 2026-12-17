#!/usr/bin/env bash
# Prints the "What's new" notes for a release: one entry per pull request
# merged since the previous GitHub Release. Obtainium shows these notes when
# someone updates the app.
#
# Each entry is the PR's "## What's new" section, or its title when it has none.
# PRs that only touch docs, agent files, dev tools, CI or build scripts are left out, since
# they change nothing in the app.
#
# Usage: scripts/release-notes.sh <owner/repo> <commit sha>
# Needs: gh (authenticated), jq.
set -euo pipefail

repo="$1"
sha="$2"

# Same paths the release workflow ignores, plus CI and build scripts.
not_in_app='(\.md$|^docs/|^\.claude/|^dev/|^\.github/|^scripts/)'

prev_tag=$(gh api "repos/$repo/releases/latest" --jq .tag_name 2>/dev/null || true)
if [ -n "$prev_tag" ]; then
  commits=$(gh api "repos/$repo/compare/$prev_tag...$sha" --jq '.commits[].sha')
else
  commits="$sha"
fi

prs=$(for c in $commits; do
  gh api "repos/$repo/commits/$c/pulls" --jq '.[] | select(.merged_at != null) | .number'
done | sort -n | uniq)

entries=""
for n in $prs; do
  files=$(gh api --paginate "repos/$repo/pulls/$n/files?per_page=100" --jq '.[].filename')
  if [ -n "$files" ] && ! grep -qvE "$not_in_app" <<<"$files"; then
    continue
  fi

  pr=$(gh api "repos/$repo/pulls/$n")
  title=$(jq -r .title <<<"$pr")
  # Text under a "What's new" heading, up to the next heading or rule.
  section=$(jq -r '.body // ""' <<<"$pr" | tr -d '\r' | awk '
    /^#+[[:space:]]*What.?s new/ { on = 1; next }
    on && (/^#/ || /^---/) { exit }
    on && !/^<!--/ { print }
  ' | sed '/^[[:space:]]*$/d')

  if [ -z "$section" ]; then
    entry="- $title"
  elif grep -qE '^[[:space:]]*[-*] ' <<<"$section"; then
    entry="$section"
  else
    entry="- $(tr '\n' ' ' <<<"$section" | sed 's/[[:space:]]*$//')"
  fi
  entries+="$entry"$'\n'
done

echo "## What's new"
echo
if [ -n "$entries" ]; then
  printf '%s' "$entries"
else
  echo "- Small fixes and improvements."
fi
