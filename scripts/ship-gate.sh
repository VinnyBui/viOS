#!/usr/bin/env bash
# Mechanical rules for a commit headed for main. The Ship workflow runs main's
# copy of this script, so a change can't loosen its own checks.
#
# Usage: scripts/ship-gate.sh <base sha> <commit sha>
# Prints app=, fix= and approved= lines for $GITHUB_OUTPUT. Exits 1 with the
# reasons on stderr when the commit may not ship.
set -euo pipefail

base="$1"
sha="$2"
owner='Vinh <73513296+VinnyBui@users.noreply.github.com>'
failed=0
no() { echo "::error title=Can't ship::$1" >&2; failed=1; }

if ! git merge-base --is-ancestor "$base" "$sha"; then
  no "main has moved. Rebase on origin/main and push again."
  exit 1
fi
[ "$(git rev-list --count "$base..$sha")" = 1 ] || no "Ship exactly one commit. Squash first."
[ "$(git rev-list --count --merges "$base..$sha")" = 0 ] || no "No merge commits."

for who in "$(git show -s --format='%an <%ae>' "$sha")" "$(git show -s --format='%cn <%ce>' "$sha")"; do
  [ "$who" = "$owner" ] || no "The commit must be authored and committed as the owner."
done

message=$(git show -s --format=%B "$sha")
if grep -qiE 'co-authored-by:.*(claude|anthropic)|generated with.*claude|claude\.ai/code' <<<"$message"; then
  no "Remove the AI attribution from the commit message."
fi

files=$(git -c core.quotepath=off diff --name-only --no-renames "$base" "$sha")
[ -n "$files" ] || no "The commit changes nothing."
# Git quotes odd names, which would slip past the path rules below.
if grep -q '^"' <<<"$files"; then no "Rename files with quotes, tabs or backslashes in their names."; fi

approved=false
if grep -qE '^Owner-approved: .{3,}' <<<"$message"; then approved=true; fi

if grep -qE '^\.github/' <<<"$files"; then
  no "Changes under .github/ need a pull request that the owner merges."
fi
protected=$(grep -E '^(supabase/|android/|scripts/|\.claude/|env/|pubspec\.|analysis_options\.yaml$|test/flutter_test_config\.dart$|(AGENTS|PRODUCT|DESIGN)\.md$)' <<<"$files" || true)
if [ -n "$protected" ] && [ "$approved" = false ]; then
  no "These need an 'Owner-approved:' line: $(tr '\n' ' ' <<<"$protected")"
fi

app=false
# Same list as release-notes.sh.
if grep -qE '^(lib|assets|android)/|^pubspec\.' <<<"$files"; then
  app=true
  grep -qE "^## What's new" <<<"$message" || no "App changes need a '## What's new' section in the commit message."
fi

if grep -iE '\b(close[sd]?|fix(e[sd])?|resolve[sd]?):? +#[0-9]+' <<<"$message" | grep -qvE '^Fixes #[0-9]+$'; then
  no "Close an issue with a line that is exactly 'Fixes #N'."
fi

fix=false
if grep -qE '^lib/' <<<"$files" && grep -qE '^Fixes #[0-9]+' <<<"$message"; then
  fix=true
  grep -qE '^test/.*_test\.dart$' <<<"$files" || no "A bug fix needs a test that fails without it."
fi

echo "app=$app"
echo "fix=$fix"
echo "approved=$approved"
exit $failed
