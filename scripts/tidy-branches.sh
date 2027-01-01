#!/usr/bin/env bash
# Deletes branches on GitHub whose work is all on main. The Ship workflow runs
# it after each change ships.
#
# A branch goes only when merging it into main would change nothing. That holds
# for squashed commits too. A conflict, or any difference, keeps the branch.
#
# Usage: scripts/tidy-branches.sh [--dry-run]
set -euo pipefail

dry=${1:-}
git fetch -q --prune origin '+refs/heads/*:refs/remotes/origin/*'
main=$(git rev-parse 'origin/main^{tree}')

while read -r sha ref; do
  branch=${ref#refs/remotes/origin/}
  case "$branch" in main|HEAD|ship/*) continue ;; esac
  if ! merged=$(git merge-tree --write-tree origin/main "$sha" 2>/dev/null) || [ "$merged" != "$main" ]; then
    echo "Kept $branch: it has work that isn't on main."
    continue
  fi
  if [ "$dry" = --dry-run ]; then echo "Would delete $branch"; continue; fi
  # The lease keeps the branch if someone pushed to it since the fetch.
  if git push -q --force-with-lease="refs/heads/$branch:$sha" origin ":refs/heads/$branch"; then
    echo "Deleted $branch ($sha)"
  else
    echo "::warning title=Branch not deleted::$branch"
  fi
done < <(git for-each-ref --format='%(objectname) %(refname)' refs/remotes/origin)
