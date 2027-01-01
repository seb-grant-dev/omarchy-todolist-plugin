#!/usr/bin/env bash
# Exercises git-sync.sh against throwaway repositories.
set -u
sync="$(cd "$(dirname "$0")" && pwd)/git-sync.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name Test; git config --global user.email test@example.invalid
git config --global init.defaultBranch main
fails=0
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$3', got '$2'"; fails=1; fi; }
run() { bash "$sync" "$1" "$2" >/dev/null 2>&1; echo $?; }

mkdir "$tmp/plain"
is "not a repo" "$(run fetch "$tmp/plain")" 3

git init -q "$tmp/solo"; echo one > "$tmp/solo/today.json"
is "no remote: fetch" "$(run fetch "$tmp/solo")" 2
is "no remote: integrate" "$(run integrate "$tmp/solo")" 0
is "no remote: committed" "$(git -C "$tmp/solo" rev-list --count HEAD)" 1

git init -q --bare "$tmp/remote.git"
git clone -q "$tmp/remote.git" "$tmp/a" 2>/dev/null; echo '[]' > "$tmp/a/today.json"
is "empty remote: fetch" "$(run fetch "$tmp/a")" 0
is "empty remote: integrate" "$(run integrate "$tmp/a")" 0
is "empty remote: push" "$(run push "$tmp/a")" 0

git clone -q "$tmp/remote.git" "$tmp/b"
echo from-b > "$tmp/b/someday.json"; run integrate "$tmp/b" >/dev/null; run push "$tmp/b" >/dev/null
echo from-a > "$tmp/a/thisweek.json"
is "merge: fetch leaves files alone" "$(run fetch "$tmp/a"; ls "$tmp/a" | tr '\n' ' ')" "0
thisweek.json today.json "
is "merge: integrate" "$(run integrate "$tmp/a")" 0
is "merge: other machine's file" "$(cat "$tmp/a/someday.json")" from-b
is "merge: own file" "$(cat "$tmp/a/thisweek.json")" from-a
is "merge: push" "$(run push "$tmp/a")" 0

echo mine > "$tmp/b/today.json"; run fetch "$tmp/b" >/dev/null
echo theirs > "$tmp/a/today.json"; run integrate "$tmp/a" >/dev/null; run push "$tmp/a" >/dev/null
run fetch "$tmp/b" >/dev/null
is "conflict: integrate fails" "$(run integrate "$tmp/b")" 1
is "conflict: local copy kept" "$(cat "$tmp/b/today.json")" mine
is "conflict: repo left clean" "$(git -C "$tmp/b" status --porcelain; git -C "$tmp/b" symbolic-ref --short HEAD)" main

git -C "$tmp/a" remote set-url origin "$tmp/gone.git"; echo offline > "$tmp/a/thisweek.json"
is "offline: fetch fails" "$([ "$(run fetch "$tmp/a")" -ne 0 ] && echo yes)" yes
is "offline: still commits" "$(run integrate "$tmp/a"; git -C "$tmp/a" status --porcelain)" 0
exit $fails
