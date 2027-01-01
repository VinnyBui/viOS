#!/usr/bin/env bash
# Prints the "What's new" notes for a release: one entry per commit shipped (or
# pull request merged) since the previous GitHub Release. Obtainium shows these
# notes when someone updates the app.
#
# Each entry is the "## What's new" section, or the title when there is none.
# Changes outside the app itself (docs, tests, agent files, CI) are left out.
#
# Usage: scripts/release-notes.sh <owner/repo> <commit sha>
# Needs: gh (authenticated), jq.
set -euo pipefail

repo="$1"
sha="$2"

# Same list as ship-gate.sh.
in_app='^(lib|assets|android)/|^pubspec\.'

prev_tag=$(gh api "repos/$repo/releases/latest" --jq .tag_name 2>/dev/null || true)
if [ -n "$prev_tag" ]; then
  commits=$(gh api "repos/$repo/compare/$prev_tag...$sha" --jq '.commits[].sha')
else
  commits="$sha"
fi

entries=""

# add_entry <title> <body> <changed files>
add_entry() {
  local title="$1" body="$2" files="$3" section entry
  if [ -n "$files" ] && ! grep -qE "$in_app" <<<"$files"; then
    return
  fi

  # Text under a "What's new" heading, up to the next heading, rule or trailer.
  section=$(tr -d '\r' <<<"$body" | awk '
    /^#+[[:space:]]*What.?s new/ { on = 1; next }
    on && (/^#/ || /^---/ || /^(Fixes #|Owner-approved:)/) { exit }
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
}

seen=" "
for c in $commits; do
  prs=$(gh api "repos/$repo/commits/$c/pulls" --jq '.[] | select(.merged_at != null) | .number')
  if [ -z "$prs" ]; then
    commit=$(gh api "repos/$repo/commits/$c")
    message=$(jq -r .commit.message <<<"$commit")
    add_entry "$(head -n1 <<<"$message")" "$message" "$(jq -r '.files[].filename' <<<"$commit")"
    continue
  fi
  for n in $prs; do
    [[ "$seen" == *" $n "* ]] && continue
    seen+="$n "
    pr=$(gh api "repos/$repo/pulls/$n")
    add_entry "$(jq -r .title <<<"$pr")" "$(jq -r '.body // ""' <<<"$pr")" \
      "$(gh api --paginate "repos/$repo/pulls/$n/files?per_page=100" --jq '.[].filename')"
  done
done

echo "## What's new"
echo
if [ -n "$entries" ]; then
  printf '%s' "$entries"
else
  echo "- Small fixes and improvements."
fi
