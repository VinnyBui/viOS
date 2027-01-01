#!/usr/bin/env bash
# Feeds guard-git.sh sample commands inside throwaway repositories.
set -uo pipefail

hook="$(cd "$(dirname "$0")" && pwd)/guard-git.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
git init -q --bare -b main "$tmp/origin"
git clone -q "$tmp/origin" "$tmp/work" 2>/dev/null
cd "$tmp/work" || exit 1
git checkout -q -B main
mkdir sub && echo x > sub/x && git add . && git commit -qm start && git push -q origin main

failed=0
json() { sed -E 's/\\/\\\\/g; s/"/\\"/g; s/\t/\\t/g' <<<"$1" | sed -e ':a' -e 'N' -e '$!ba' -e 's/\n/\\n/g'; }
expect() {
  printf '{"cwd":"%s","tool_name":"Bash","tool_input":{"command":"%s","description":"d"}}' \
    "$(json "${3:-$PWD}")" "$(json "$2")" | bash "$hook" 2>/dev/null
  got=$?
  if [ "$got" != "$1" ]; then echo "FAIL: wanted $1, got $got: $2"; failed=1; fi
}
allow() { expect 0 "$@"; }
deny() { expect 2 "$@"; }

git checkout -q -b feature
allow 'git push origin HEAD:refs/heads/ship/x'
allow 'git fetch origin main && git push origin HEAD:refs/heads/ship/x 2>&1 | tail -3'
allow 'git push --force-with-lease origin HEAD:ship/main-header'
allow 'git push'
allow 'git rebase origin/main'
allow 'git commit -m "Block a push to main"'
allow 'git commit -m "Say why git push origin main is blocked"'
deny 'git push origin main'
deny 'git push origin main 2>&1 | tail -5'
deny 'git push origin main>/dev/null'
deny 'git push origin "HEAD:refs/heads/main"'
deny 'git push -f origin +HEAD:main'
deny 'git push --all'
deny 'git add . && git commit -m x && git push origin HEAD:main; echo done'
deny $'ls\ngit push origin main'
deny 'git -C C:\repos\new\viOS push origin main'
deny 'cd C:\repos\viOS; git push origin main'
deny 'bash -c "git push origin main"'
deny 'GIT_TRACE=1 timeout 60 git push origin main'
allow 'git checkout -b ship-prep main && git push -u origin HEAD'
allow 'git checkout main && git pull && git push origin HEAD:ship/x'
deny 'git checkout main && git merge feature && git push'
deny 'git switch main; git cherry-pick feature; git push origin HEAD 2>&1'
deny 'git switch -C main && git push origin @'
deny $'git push \\\n  origin main'

git checkout -q main
allow 'git push origin HEAD:ship/x'
allow 'git commit -m "Add push reminders"'
deny 'git push'
deny 'git push origin 2>&1'
deny 'git push origin HEAD 2>&1 | tail -5'
deny 'git push origin HEAD > out.txt'
deny "git -C \"$tmp/work\" push" /
deny "cd '$tmp/work' && git push" /

git checkout -q feature
fake="sb_secret_$(printf 'a%.0s' {1..24})"
jwt() { printf 'eyJhbGciOiJIUzI1NiJ9.%s.sig' "$(printf '{"role":"%s"}' "$1" | base64 | tr -d '=\n' | tr '+/' '-_')"; }
jwt anon > key; allow 'git add . && git commit -m x'
echo "$fake" > key
deny 'git add . && git commit -m x'
deny 'cd sub && git add -A && git commit -m x'
jwt service_role > key; deny 'git add . && git commit -m x'
git add key; deny 'git commit -m x'
git commit -qm key; deny 'git push origin HEAD:ship/x'
git rm -q key; git commit -qm gone; deny 'git push origin HEAD:ship/x'
git checkout -q main; echo "$fake" > key; git add key; git commit -qm key
git push -q origin main; git rm -q key
allow 'git commit -m "Take the key out"'

[ "$failed" = 0 ] && echo 'All passed'
exit "$failed"
