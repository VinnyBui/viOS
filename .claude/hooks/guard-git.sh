#!/usr/bin/env bash
# PreToolUse hook for Bash and PowerShell. Exit 2 blocks the command.
# - No push to main: changes go through /land.
# - No commit or push while the changes hold a secret Supabase key.
# Plain bash, sed and grep only: the owner's PC may not have jq.
# Test: bash .claude/hooks/guard-git-test.sh
set -uo pipefail

input=$(cat)
field() { sed -nE "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"((\\\\.|[^\"\\\\])*)\".*/\1/p" <<<"$input" | head -n1; }

# Undoes the JSON escapes. Double backslashes are parked first, so the "\r" in
# C:\repos isn't read as a line break.
unescape() { sed -E $'s/\\\\\\\\/\x01/g; s/\x01\\\\n/ /g; s/\\\\[nr]/\\\n/g; s/\\\\t/ /g; s/\\\\u0026/\\&/g; s/\\\\u003c/</g; s/\\\\u003e/>/g; s/\\\\"/"/g; s/\x01/\\\\/g'; }

# One command per line, without redirections: "2>&1" is not a branch name.
lines=$(field command | unescape |
  sed -E 's/[0-9*&]?>>?(&[0-9-]|[[:space:]]*[^[:space:];|&]+)/ /g; s/&&|\|\||[;|&()]/\n/g')

# git at the start of a command, so a message that mentions a push isn't one.
prefix="^[[:space:]]*(([A-Za-z_]+=[^[:space:]]*|command|time|env|exec|nohup|if|then|do|else|!|timeout[[:space:]]+[^[:space:]]+|(ba)?sh[[:space:]]+-l?c)[[:space:]]+)*[\"']?"
git="${prefix}([^[:space:]]*[/\\\\])?git(\.exe)?[\"']?([[:space:]]+-[cC][[:space:]]+(\"[^\"]*\"|'[^']*'|[^[:space:]]+)|[[:space:]]+--?[A-Za-z][^[:space:]]*)*[[:space:]]+"
pushes=$(grep -E "${git}push([[:space:]\"']|$)" <<<"$lines")
[ -n "$pushes" ] || grep -qE "${git}commit([[:space:]\"']|$)" <<<"$lines" || exit 0

# Look at the repository the command runs in.
path="(\"[^\"]*\"|'[^']*'|[^[:space:]\"']+)"
into() { [ -n "$1" ] && cd "$(tr -d "\"'" <<<"$1")" 2>/dev/null; }
into "$(field cwd | unescape)"
into "$(sed -nE "s/^[[:space:]]*(cd|Set-Location)[[:space:]]+$path.*/\2/p" <<<"$lines" | tail -n1)"
into "$(sed -nE "s/.*git(\.exe)?[[:space:]]+-C[[:space:]]+$path.*/\2/p" <<<"$lines" | head -n1)"
root=$(git rev-parse --show-toplevel 2>/dev/null) || root="$(dirname "$0")/../.."
cd "$root" || exit 0

block() { echo "Blocked: $1" >&2; exit 2; }
to_main='Nothing is pushed to main directly. Push one commit to a land/ branch instead (see the land skill).'

while IFS= read -r call; do
  [ -n "$call" ] || continue
  args=" $(sed -E "s/${git}push//" <<<"$call" | tr -d "\"'") "
  grep -qE '[[:space:]](\+?([^[:space:]]*:)?(refs/heads/)?main|--all|--branches|--mirror)[[:space:]]' <<<"$args" && block "$to_main"

  # With no branch named, or just HEAD, the push goes to the current branch,
  # or to the one the same command switches to first.
  names=0; last=
  for word in $args; do
    case $word in -*) ;; *) names=$((names + 1)); last=$word ;; esac
  done
  if [ "$names" -lt 2 ] || [ "$last" = HEAD ] || [ "$last" = @ ]; then
    [ "$(git branch --show-current)" = main ] && block "$to_main"
    grep -qE "${git}(switch|checkout)([[:space:]]+-[^[:space:]]+)*[[:space:]]+[\"']?main([[:space:]\"']|$)" <<<"$lines" && block "$to_main"
  fi
done <<<"$pushes"

# `git add` may run in the same command, so look past what is staged. Only
# added lines count, or the commit that takes a key out would be blocked too.
changes=$(
  { git diff HEAD; git log -p --format= origin/main..HEAD; } 2>/dev/null | grep '^+'
  git log --format=%B origin/main..HEAD 2>/dev/null
  git ls-files -z --others --exclude-standard | xargs -0 -r grep -IhE 'sb_secret_|eyJ' 2>/dev/null
)
key='These changes hold a secret Supabase key, in the files or in a commit not on main yet. Take it out of both; only the publishable key goes in the app. If it was ever pushed, it must be replaced.'
grep -qE 'sb_secret_[A-Za-z0-9_-]{16,}' <<<"$changes" && block "$key"
while IFS= read -r payload; do
  [ -n "$payload" ] || continue
  payload=$(tr '_-' '/+' <<<"$payload")
  while [ $((${#payload} % 4)) != 0 ]; do payload="$payload="; done
  base64 -d <<<"$payload" 2>/dev/null | tr -d '\0' | grep -q '"service_role"' && block "$key"
done < <(grep -oE 'eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.' <<<"$changes" | cut -d. -f2 | sort -u)
exit 0
