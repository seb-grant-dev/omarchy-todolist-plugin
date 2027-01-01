#!/usr/bin/env bash
# Runs TodoStore and GitSync in a headless Quickshell against throwaway data.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --global user.name Test; git config --global user.email test@example.invalid
git config --global init.defaultBranch main

mkdir -p "$tmp/shell/scripts"
cp "$here"/../{TodoStore.qml,GitSync.qml,Util.js} "$here/store-test/shell.qml" "$tmp/shell/"
cp "$here/git-sync.sh" "$tmp/shell/scripts/"

export DATA=$tmp/data OTHER=$tmp/other HELPER=$tmp/helper.sh
this=$(date +%Y-%m); prev=$(date -d "$(date +%Y-%m-01) -1 day" +%Y-%m); export PREV=$prev
git init -q --bare "$tmp/remote.git"; git clone -q "$tmp/remote.git" "$DATA" 2>/dev/null
mkdir "$DATA/archive"
echo '[{"id":"t1","text":"existing","project":"Todo plugin","dueDate":null}]' > "$DATA/someday.json"
# Dated just now but filed under last month, so the test works on any day.
echo "[{\"id\":\"prev1\",\"text\":\"done last month\",\"project\":\"Todo plugin\",\"completedAt\":\"$(date -Is)\"}]" > "$DATA/archive/$prev.json"
echo "[{\"id\":\"cur1\",\"text\":\"done this month\",\"completedAt\":\"$(date -Is)\"}]" > "$DATA/archive/$this.json"

cat > "$HELPER" <<'H'
case $1 in
  other) git clone -q "$DATA/../remote.git" "$OTHER" && cd "$OTHER" || exit 1
    python3 - <<'P'
import json
t = json.load(open("someday.json")); t.append({"id": "o1", "text": "from other machine", "dueDate": None})
json.dump(t, open("someday.json", "w"), indent=2)
P
    git commit -qam other && git push -q ;;
  break) echo '[{"broken' > "$DATA/today.json" ;;
  check) echo "archive-prev:$(grep -c prev1 "$DATA/archive/$PREV.json") someday-other:$(grep -c '"o1"' "$DATA/someday.json") today-broken:$(grep -c broken "$DATA/today.json")" ;;
esac
H
out=$(QT_QPA_PLATFORM=offscreen timeout 30 qs -n -p "$tmp/shell" 2>&1 </dev/null)
echo "$out" | sed 's/\x1b\[[0-9;]*m//g' | grep -E "ok  |FAIL|WARN|ERROR|test-store|\.qml" | grep -vE "locale|WAYLAND|WARNING|QT_QPA"
echo "$out" | grep -q "test-store: passed"
